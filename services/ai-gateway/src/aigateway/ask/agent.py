"""答疑 Agent：学生主动提问，不针对某一道题（docs/tech/ask-agent.md）。

一回合：程序先做程序该做的（内容审核、学生带来的式子算出结果并保护、小题判对错），再把"怎么回应"交给
Agent 的一次调用（turn.py），Agent 不可用时降级。交付保证——输入幂等、失败回滚、提交前核验、预算——
由通用 AgentRunner 负责。答疑不写学情、不进错题本，所以没有讲题那样的结果（outcome）。
"""

from __future__ import annotations

import asyncio
import logging
import math
import re
from collections.abc import AsyncIterator, Callable
from contextlib import aclosing
from dataclasses import dataclass, replace
from typing import Any

from pydantic import ValidationError

from ..education.guards import (
    AnswerLeakGuard,
    GuardContext,
    KeywordModeration,
    ProtectedAnswer,
    numbers_in,
)
from ..education.policy import student_content
from ..harness import Harness
from ..harness.agent import AgentDefinition, BudgetLimits, Emit, Finish, Reserve, RunContext
from ..harness.guards import filter_text
from ..harness.models.base import Tier
from ..ops.learning_identity import task_owner
from ..protocol.ask import AskContext, StartAskRequest
from ..protocol.base import AwaitingKind, FeedbackTone, Grade, ProblemType, TutorCommand, TutorPhase
from ..protocol.blocks import block_text
from ..protocol.problem import Problem, ProblemOption
from ..protocol.tutor import (
    STUDENT_INPUT,
    AwaitingInput,
    BlockCompleted,
    ChoiceInput,
    CommandInput,
    ConversationMessage,
    HintRequestInput,
    InputChoice,
    NumberInput,
    StudentInput,
    TextInput,
    TurnCompleted,
    TurnStarted,
    TutorEvent,
)
from ..tutor.answers import parse_student_number
from ..tutor.authoring import checkpoint
from ..tutor.ledger import Verdict, judge
from ..tutor.script import ScriptMistake, ScriptStep, feedback_block, text_of
from . import protect
from .catalog import Catalog
from .reply import AskReply, text_block
from .turn import (
    MAX_CHECKS,
    NEXT_ASK,
    NO_ASK,
    AskDiagnosis,
    AskFocus,
    AskObservation,
    AskStream,
    CheckAsk,
    ClarifyAsk,
    Fallback,
    HandoffAsk,
    HandoffProblem,
    NextStepOffer,
    PlannedAsk,
    handoff_blocks,
)

log = logging.getLogger(__name__)

ASK_AGENT = AgentDefinition(
    "ask",
    "1",
    skills=("ask.turn",),
    # 每轮最多两次调用（一次决定 + 一次重新决定），20 轮 = 40 次，留一点余量
    budget=BudgetLimits(model_calls=48, tool_calls=0, output_tokens=48 * 1800),
    # 一轮最坏：第一次决定 12 秒内没过底线 + 重新决定最多 20 秒 + 讲解和卡片
    run_seconds=90,
)

MAX_TURNS = 20  # 一个会话最多几次学生输入（第一个问题也算）
MAX_PROTECTED = 8  # 学生带来的式子，最多保护几个
MAX_DIAGNOSIS = 16
MAX_DECISION_RECORDS = 32
MAX_CONVERSATION = 12
MAX_STUDENT_TEXT = 4000
RETRY_WITHIN_S = 12.0  # 被底线拒掉的提议，这么久以内才让 Agent 重新决定一次（同带练）
PROTECT_TIMEOUT_S = 2.0
MIN_STEM = 4

OFFLINE_REPLY = "AI 答疑现在用不了，稍后再试试。"
BLOCKED_REPLY = "我们把注意力放回学习上吧。有什么数学上想不通的，可以接着问。"
FALLBACK_REPLY = "我这次没想好怎么讲，换个说法再问一次吧。"
CLOSING_REPLY = "这个问题我们先聊到这。可以换个说法重新问，或者先去练一练。"
CLOSED_REPLY = "这个问题先聊到这。点「问新问题」，可以接着问。"


@dataclass
class AskDeps:
    """答疑 Agent 依赖的服务。同一个对象被所有任务共享。"""

    harness: Harness
    catalog: Catalog
    moderation: KeywordModeration
    # 题库里每章有几道题：练不了的章不给「练这个」的卡片；None 表示不知道，不拦
    kp_counts: Callable[[], dict[str, int]] | None = None
    # 转讲题时顺手预热这道题的备课（ai-protocol.md 4.9）
    prepare: Callable[[Problem, Grade], object] | None = None

    def blocked(self, text: str) -> bool:
        return self.moderation.check(text, GuardContext()).action == "block"


@dataclass
class AskTurn:
    """一次运行的临时状态，运行结束就丢掉。"""

    run: RunContext | None = None
    input: StudentInput | None = None  # None 表示开场（第一个问题）
    # 提交时写进对话记录、计入输入次数的输入；said 是记进对话的样子（选项写成"B. 内容"）
    record: StudentInput | None = None
    said: str = ""

    @property
    def cancelled(self) -> bool:
        return self.run is not None and self.run.cancelled

    @classmethod
    def of(cls, run: RunContext) -> AskTurn:
        if "sessionId" in run.payload:  # StartAskRequest：开场
            return cls(run)
        return cls(run, input=STUDENT_INPUT.validate_python(run.payload))


class AskAgent:
    definition = ASK_AGENT

    def __init__(
        self, deps: AskDeps, *, owner: str, task_id: str, question: str, context: AskContext
    ) -> None:
        self.deps = deps
        self.owner = owner
        self.id = task_id
        self.question = question
        self.context = context
        self.protected: list[ProtectedAnswer] = []
        selection = context.selection
        self.student_text = question + (
            "\n" + selection.text + "\n" + selection.context_text if selection else ""
        )  # 仅客户端公开的材料；不含未展示的标准答案
        # 已经显示给学生看的：历史续聊带来的原题和之前的对话（两边说的都算）。它们不是学生这一轮打的字，
        # 所以不并进 student_text（那里的数还决定"带走的题"，打字之后还会被截）；防泄露守卫把其中的数当作公开的
        self.background_text = "\n".join(
            [context.material, *(m.content for m in context.conversation)]
        )
        self.focus_kp: str | None = None
        self.focus_skill: str | None = None
        self.diagnosis: list[dict] = []
        # 出过的追问（q1……）和小题（c1……）：问了什么、他怎么答的、判定
        self.asks: dict[str, dict] = {}
        self.pending: str | None = None  # 正在等他回答的那一问
        self.conversation: list[ConversationMessage] = list(context.conversation)
        self.decisions: list[dict] = []
        self.turns = 0
        self.checks_used = 0
        self.fallbacks = 0  # 连续降级了几轮
        self.closed = False
        self.turn_counter = 0
        self.block_counter = 0

    @property
    def public_text(self) -> str:
        """防泄露守卫认作"题里本来就有的数"的文字：学生说过的话和已经显示给他看的，去掉选择题的选项。
        选项不算：答案一定在选项里，放过就等于没有这道防线（ask-agent.md 第 5 节）。"""
        return protect.without_options(self.student_text + "\n" + self.background_text)

    # ------------------------------------------------------------ 创建与检查点

    @classmethod
    def create(cls, deps: AskDeps, request: StartAskRequest) -> AskAgent:
        return cls(
            deps,
            owner=task_owner(),
            task_id=request.session_id,
            question=request.question,
            context=request.context,
        )

    @classmethod
    def from_checkpoint(cls, deps: AskDeps, owner: str, task_id: str, data: dict) -> AskAgent:
        agent = cls(
            deps,
            owner=owner,
            task_id=task_id,
            question=data["question"],
            context=AskContext.model_validate(data["context"]),
        )
        agent.restore(data)
        return agent

    def snapshot(self) -> dict:
        return {
            "question": self.question,
            "context": self.context.to_wire(),
            "protected": [{"label": p.label, "values": list(p.values)} for p in self.protected],
            "student_text": self.student_text,
            "focus": {"kp": self.focus_kp, "skill": self.focus_skill},
            "diagnosis": self.diagnosis,
            "asks": self.asks,
            "pending": self.pending,
            "conversation": [m.to_wire() for m in self.conversation],
            "decisions": self.decisions,
            "turns": self.turns,
            "checks_used": self.checks_used,
            "fallbacks": self.fallbacks,
            "closed": self.closed,
            "turn_counter": self.turn_counter,
            "block_counter": self.block_counter,
        }

    def restore(self, checkpoint: dict) -> None:
        self.question = checkpoint["question"]
        self.context = AskContext.model_validate(checkpoint["context"])
        self.protected = [
            ProtectedAnswer(p["label"], tuple(p["values"])) for p in checkpoint["protected"]
        ]
        self.student_text = checkpoint["student_text"]
        self.focus_kp = checkpoint["focus"]["kp"]
        self.focus_skill = checkpoint["focus"]["skill"]
        self.diagnosis = list(checkpoint["diagnosis"])
        self.asks = dict(checkpoint["asks"])
        self.pending = checkpoint["pending"]
        self.conversation = [
            ConversationMessage.model_validate(m) for m in checkpoint["conversation"]
        ]
        self.decisions = list(checkpoint["decisions"])
        self.turns = checkpoint["turns"]
        self.checks_used = checkpoint["checks_used"]
        self.fallbacks = checkpoint["fallbacks"]
        self.closed = checkpoint["closed"]
        self.turn_counter = checkpoint["turn_counter"]
        self.block_counter = checkpoint["block_counter"]

    def verify(self, result: dict, checkpoint: dict, completed: bool) -> bool:
        """提交前核对：会话收没收住，结果和检查点一致；答疑的回合从不带进度和结果。"""
        turn = TurnCompleted.model_validate(result)
        closed = bool(checkpoint["closed"])
        return (
            completed == closed
            and (turn.phase == TutorPhase.completed) == closed
            and turn.outcome is None
            and turn.progress is None
        )

    # ------------------------------------------------------------ 状态的视图

    @property
    def phase(self) -> TutorPhase:
        return TutorPhase.completed if self.closed else TutorPhase.strategy

    @property
    def awaiting(self) -> AwaitingInput:
        if self.closed:
            return AwaitingInput(kind=AwaitingKind.none)
        record = self.asks.get(self.pending) if self.pending else None
        if record is None:
            return AwaitingInput(kind=AwaitingKind.text)
        if record["kind"] == "clarify":
            return AwaitingInput(
                kind=AwaitingKind.choice,
                choices=[
                    InputChoice(key=chr(97 + i), text=c) for i, c in enumerate(record["choices"])
                ],
            )
        return ScriptStep.from_json(record["step"]).awaiting

    @property
    def turns_left(self) -> int:
        return max(0, MAX_TURNS - self.turns)

    def pending_check(self) -> ScriptStep | None:
        record = self.asks.get(self.pending) if self.pending else None
        if record is None or record["kind"] != "check":
            return None
        return ScriptStep.from_json(record["step"])

    def next_turn_id(self) -> str:
        self.turn_counter += 1
        return f"{self.id}-t{self.turn_counter}"

    def next_block_id(self, turn_id: str) -> str:
        block_id = f"{turn_id}-b{self.block_counter}"
        self.block_counter += 1
        return block_id

    def protected_answers(self, ask: PlannedAsk) -> list[ProtectedAnswer]:
        """讲解里不能出现的：学生带来的式子的结果、正在等的小题（没被换掉的话）和这一轮新出的小题的答案。"""
        out = list(self.protected)
        steps = [ask.step] if ask.kind == "check" else []
        if ask.kind == "none" and (pending := self.pending_check()) is not None:
            steps.append(pending)
        for step in steps:
            values = step.accept.protected_values() if step is not None else ()
            if values:
                out.append(ProtectedAnswer(f"check:{step.id}", values))
        return out

    # ------------------------------------------------------------ Agent 的提议：程序底线

    def set_focus(self, value: Any) -> None:
        if value is None:
            return  # 不确定时不改已经定下的焦点
        try:
            focus = AskFocus.model_validate(value)
        except ValidationError:
            return
        kp, skill = self.deps.catalog.resolve(focus.kp, focus.skill)
        if kp is not None:
            self.focus_kp, self.focus_skill = kp, skill

    def focus_kp_of(self, value: Any) -> str | None:
        """这一次决定里写的焦点章节（只看，不改状态）。"""
        if value is None:
            return None
        try:
            focus = AskFocus.model_validate(value)
        except ValidationError:
            return None
        kp, _ = self.deps.catalog.resolve(focus.kp, focus.skill)
        return kp

    def note_diagnosis(self, value: Any) -> None:
        if value is None:
            return
        try:
            update = AskDiagnosis.model_validate(value)
        except ValidationError:
            return
        note = {"kind": update.kind, "status": update.status, "note": update.note[:120]}
        if self.diagnosis and {k: self.diagnosis[-1].get(k) for k in note} == note:
            return
        self.diagnosis = [*self.diagnosis, {**note, "turn": self.turns + 1}][-MAX_DIAGNOSIS:]

    def plan_ask(self, move: str, raw: Any, focus: Any = None) -> PlannedAsk:
        """下一问过底线。转讲题必须说到做到（move 和 ask 一致）；追问、小题的内容要合格；
        带走的题不出自学生的原话就改成"拍下来"。没过底线抛 Fallback（告诉 Agent 原因）。
        `focus` 是这一次决定里写的焦点：没过底线的那次不改 Agent 的状态，卡片要用的章节单独传进来。"""
        if raw is None:
            if move == "handoff":
                raise Fallback(
                    "handoff without an ask",
                    "move=handoff 时 ask 要写 handoff（题没打全，problem 写 null）。",
                )
            return NO_ASK
        try:
            ask = NEXT_ASK.validate_python(raw)
        except ValidationError as error:
            problem = error.errors(include_url=False)[:1]
            raise Fallback(f"invalid ask: {problem}", f"ask 的格式不对：{problem}。") from error
        if (move == "handoff") != isinstance(ask, HandoffAsk):
            raise Fallback(
                "move and ask disagree on handoff",
                "转讲题时 move 写 handoff、ask 写 handoff，两个要一致；不转讲题就都不写 handoff。",
            )
        match ask:
            case ClarifyAsk():
                return self._plan_clarify(ask)
            case CheckAsk():
                return self._plan_check(ask)
            case HandoffAsk():
                problem = self._handoff_problem(ask.problem, self.focus_kp_of(focus))
                return PlannedAsk("handoff", blocks=handoff_blocks(problem), problem=problem)
        return NO_ASK

    def _plan_clarify(self, ask: ClarifyAsk) -> PlannedAsk:
        question = ask.question.strip()
        choices = [c.strip() for c in ask.choices if c.strip()]
        if (
            not question
            or len(question) > 200
            or not 3 <= len(choices) <= 4
            or any(len(c) > 40 for c in choices)
            or len(set(choices)) != len(choices)
        ):
            raise Fallback(
                "invalid clarify", "追问要有一个问题和 3～4 个互不相同的选项，每个选项 40 字以内。"
            )
        if not all(self._clean(t) for t in (question, *choices)):
            raise Fallback(
                "clarify failed guards",
                "追问的问题或选项里写出了他带来的那道题的结果（或不该出现的内容）。",
            )
        return PlannedAsk("clarify", question=question, choices=tuple(choices))

    def _plan_check(self, ask: CheckAsk) -> PlannedAsk:
        if self.checks_used >= MAX_CHECKS:
            raise Fallback(
                "check budget exhausted",
                f"小题已经出满了（最多 {MAX_CHECKS} 道）：这一轮不能再出小题，ask 写 null，或者收尾。",
            )
        step = checkpoint(f"c{self.checks_used + 1}", ask.step)
        values = step.accept.protected_values()
        if any(_same(v, p) for v in values for answer in self.protected for p in answer.values):
            raise Fallback(
                "check repeats the student's problem",
                "小题的答案就是他带来的那道题的结果，等于替他做了作业：换一组你自己的数。",
            )
        if not self._clean(step.question):
            raise Fallback(
                "check failed guards",
                "小题的文字里写出了他带来的那道题的结果（或不该出现的内容）。",
            )
        return PlannedAsk("check", step=step)

    def _handoff_problem(
        self, raw: HandoffProblem | None, focus_kp: str | None = None
    ) -> Problem | None:
        """转讲题带走的题：只用学生自己打出来的。题干太短、选项数不对、有他没写过的数、过不了审核，就请他拍下来。"""
        if raw is None:
            return None
        stem = raw.stem.strip()
        options = [o.strip() for o in raw.options if o.strip()]
        if len(stem) < MIN_STEM or len(stem) > 1000 or len(options) == 1 or len(options) > 6:
            return None
        if not numbers_in(" ".join([stem, *options])) <= numbers_in(self.student_text):
            return None
        if any(self.deps.blocked(t) for t in (stem, *options)):
            return None
        kind = ProblemType.choice if options else ProblemType(raw.type)
        if kind == ProblemType.choice and not options:
            kind = ProblemType.solve
        return Problem(
            id=f"ask-{self.id}-{self.turns + 1}",
            grade=self.context.grade,
            type=kind,
            stem=stem,
            options=[ProblemOption(key=chr(97 + i), text=o) for i, o in enumerate(options)],
            knowledge_point_ids=[focus_kp] if focus_kp else [],
        )

    def _clean(self, text: str) -> bool:
        """追问、小题的文字：过内容审核，不写出学生带来的式子的结果。"""
        if self.deps.blocked(text):
            return False
        guard = AnswerLeakGuard().check(
            text, GuardContext(protected=list(self.protected), public_text=self.public_text)
        )
        return guard.action == "allow"

    def offer(self, raw: Any) -> dict | None:
        """「下一步」卡片：练这一章（题库里要有题），或者去错题本（他这一章真有错题）。不合格就不发。"""
        if raw is None:
            return None
        try:
            offer = NextStepOffer.model_validate(raw)
        except ValidationError:
            return None
        kp, skill = self.deps.catalog.resolve(offer.kp, offer.skill)
        if kp is None:
            return None
        if offer.action == "practice_kp":
            counts = self.deps.kp_counts() if self.deps.kp_counts else None
            if counts is not None and counts.get(kp, 0) <= 0:
                return None
            block = {"type": "next_step", "action": "practice_kp", "knowledgePointId": kp}
            return {**block, "skillId": skill} if skill else block
        if not any(m.knowledge_point_id == kp for m in self.context.mistakes):
            return None
        return {"type": "next_step", "action": "open_mistakes", "knowledgePointId": kp}

    # ------------------------------------------------------------ 下发和记录

    def pose(self, reply: AskReply, ask: PlannedAsk) -> list[TutorEvent]:
        """讲解说完，摆出这一问：记下来，作为正在等他回答的那一问。没有新的一问时，正在等的小题接着等。"""
        if ask.kind == "clarify":
            ask_id = f"q{sum(1 for r in self.asks.values() if r['kind'] == 'clarify') + 1}"
            self.asks[ask_id] = {
                "kind": "clarify",
                "question": ask.question,
                "choices": list(ask.choices),
            }
            self.pending = ask_id
            return reply.block({"type": "question", "markdown": ask.question})
        if ask.kind == "check" and ask.step is not None:
            self.asks[ask.step.id] = {"kind": "check", "step": ask.step.to_json()}
            self.pending = ask.step.id
            self.checks_used += 1
            return reply.blocks_of(ask.step.ask)
        return []

    def hand_off(self, ask: PlannedAsk) -> None:
        """转讲题：不再等这里的问题；带走的题顺手预热备课（尽力而为）。"""
        self.pending = None
        if ask.problem is not None and self.deps.prepare is not None:
            try:
                self.deps.prepare(ask.problem, self.context.grade)
            except Exception:
                log.warning("prepare for handed-off problem failed", exc_info=True)

    def apply_reading(
        self, reply: AskReply, turn: AskTurn, step: ScriptStep, verdict: Verdict
    ) -> list[TutorEvent]:
        """Agent 读出他这句话是在答小题：只记这道小题，发反馈块（语气由判定决定）。"""
        self._answered(step, turn.said, verdict)
        return reply.blocks_of(self._verdict_blocks(step, verdict, None))

    @staticmethod
    def shown(events: list[TutorEvent]) -> str:
        return "".join(
            t for e in events if isinstance(e, BlockCompleted) and (t := block_text(e.block))
        )

    def _answered(self, step: ScriptStep, answer: str, verdict: Verdict) -> None:
        record = self.asks.get(step.id)
        if record is not None:
            record["answer"] = answer[:200]
            record["verdict"] = verdict
        if self.pending == step.id:
            self.pending = None

    def _verdict_blocks(
        self, step: ScriptStep, verdict: Verdict, mistake: ScriptMistake | None
    ) -> list[dict]:
        """小题判定之后立刻给的反馈块：语气按判定（客户端据此放对 / 错的声音），文字用小题自带的。"""
        if verdict == "correct":
            text, tone = text_of(step.on_correct) or "对了！", FeedbackTone.positive
        else:
            text = mistake.feedback if mistake else "还差一点，再想想。"
            tone = FeedbackTone.corrective
        checked = filter_text(
            text,
            (KeywordModeration(), AnswerLeakGuard()),
            GuardContext(protected=list(self.protected), public_text=self.public_text),
        )
        return [
            feedback_block(
                checked or ("对了！" if verdict == "correct" else "还差一点，再想想。"), tone
            )
        ]

    def record_decision(self, source: str, reason: str, proposal: dict | None) -> None:
        self.decisions = [
            *self.decisions,
            {"source": source, "reason": reason[:400], "proposal": proposal},
        ][-MAX_DECISION_RECORDS:]

    def remember(self, said: str, blocks: list[Any]) -> None:
        if said:
            self.conversation.append(ConversationMessage(role="student", content=said[:1200]))
        text = "\n".join(t for b in blocks if (t := block_text(b))).strip()
        if text:
            self.conversation.append(ConversationMessage(role="tutor", content=text[:1200]))
        self.conversation = self.conversation[-MAX_CONVERSATION:]

    def finish_turn(
        self, turn: AskTurn, reply: AskReply, *, close: bool = False
    ) -> list[TutorEvent]:
        """turn_completed 之前让这一轮生效：对话记录、输入次数；用完 20 轮就收住。"""
        if turn.cancelled:
            return []
        self.remember(turn.said if turn.record is not None else "", reply.blocks)
        if turn.record is not None:
            self.turns += 1
        if close or self.turns >= MAX_TURNS:
            self.closed = True
            self.pending = None
        return reply.complete()

    # ------------------------------------------------------------ 回合

    async def execute(self, run: RunContext):
        before = self.snapshot()
        turn = AskTurn.of(run)
        async with aclosing(self._turn(turn)) as source:
            async for event in source:
                payload = {"event": event.event, **event.to_wire()}
                if isinstance(event, TurnStarted):
                    # 被打断的回复用过的轮次号、块号不再复用
                    for name in ("turn_counter", "block_counter"):
                        before[name] = max(before[name], getattr(self, name))
                    yield Reserve(before)
                if isinstance(event, TurnCompleted):
                    yield Finish(payload, self.snapshot(), self.closed)
                else:
                    yield Emit(payload, durable=isinstance(event, TurnStarted | BlockCompleted))

    async def _turn(self, turn: AskTurn) -> AsyncIterator[TutorEvent]:
        if turn.input is None:
            async for event in self._open(turn):
                yield event
            return
        answer = turn.input
        turn.record = answer
        if self.closed:
            reply = AskReply(self, "正在思考…")
            for event in [*reply.block(text_block(CLOSED_REPLY)), *self.finish_turn(turn, reply)]:
                yield event
            return
        said = turn.said = _input_text(answer)
        if isinstance(answer, TextInput | NumberInput):
            if self.deps.blocked(said):
                reply = AskReply(self, "正在思考…")
                for event in [
                    *reply.block(text_block(BLOCKED_REPLY)),
                    *self.finish_turn(turn, reply),
                ]:
                    yield event
                return
            await self._protect(said)
            self.student_text = (self.student_text + "\n" + said)[-MAX_STUDENT_TEXT:]
        observation, prelude = self._observe(turn, answer, said)
        reply = AskReply(self, "正在看你的回答…")
        async with aclosing(self._decide(turn, reply, observation, prelude)) as events:
            async for event in events:
                yield event

    async def _open(self, turn: AskTurn) -> AsyncIterator[TutorEvent]:
        turn.record = TextInput(text=self.question)
        turn.said = self.question
        reply = AskReply(self, "正在理解你的问题…")
        if not self.deps.harness.available(Tier.light):
            for event in [
                *reply.block(text_block(OFFLINE_REPLY)),
                *self.finish_turn(turn, reply, close=True),
            ]:
                yield event
            return
        await self._protect(self.question)
        if self.context.selection is not None:
            await self._protect(self.context.selection.text)
            await self._protect(self.context.selection.context_text)
        # 历史续聊把原题放在 material、之前的对话里：问题里没有式子也一样要保护它的结果
        if self.context.material:
            await self._protect(self.context.material)
        earlier = "\n".join(m.content for m in self.context.conversation if m.role == "student")
        if earlier:
            await self._protect(earlier)
        observation = AskObservation(
            "start", "学生发来了他的问题（见上面“学生的第一个问题”）。", read=True
        )
        async with aclosing(self._decide(turn, reply, observation, [])) as events:
            async for event in events:
                yield event

    def _observe(
        self, turn: AskTurn, answer: StudentInput, said: str
    ) -> tuple[AskObservation, list[dict]]:
        """这一轮发生了什么：小题由程序判（立刻给反馈），追问的选项不判对错，别的话交给 Agent 读。"""
        record = self.asks.get(self.pending) if self.pending else None
        if isinstance(answer, CommandInput) and answer.command in (
            TutorCommand.dont_understand,
            TutorCommand.rephrase,
        ):
            label = (
                "「我不懂」" if answer.command == TutorCommand.dont_understand else "「换个说法」"
            )
            return AskObservation("command", f"学生点了{label}：换一种讲法，或者退一步讲前置。"), []
        if record is not None and record["kind"] == "clarify":
            ask_id = self.pending
            self.pending = None
            if isinstance(answer, ChoiceInput):
                index = ord(answer.key.lower()[:1] or "?") - 97
                if 0 <= index < len(record["choices"]):
                    record["answer"] = turn.said = (
                        f"{answer.key.upper()}. {record['choices'][index]}"
                    )
                    return (
                        AskObservation(
                            "chose",
                            f"学生回答了追问 {ask_id}："
                            + student_content("他选的", record["answer"]),
                        ),
                        [],
                    )
            record["answer"] = said[:200]
            return (
                AskObservation(
                    "said",
                    f"学生没点追问 {ask_id} 的选项，自己写了：" + student_content("学生的话", said),
                    read=True,
                ),
                [],
            )
        if record is not None:
            step = ScriptStep.from_json(record["step"])
            if isinstance(answer, ChoiceInput):
                chosen = next(
                    (c.text for c in step.awaiting.choices if c.key == answer.key.lower()), ""
                )
                said = turn.said = f"{answer.key.upper()}. {chosen}" if chosen else said
            verdict = judge(step, answer)
            if verdict is not None:
                mistake = step.mistake_for(answer) if verdict == "incorrect" else None
                self._answered(step, said, verdict)
                prelude = self._verdict_blocks(step, verdict, mistake)
                return (
                    AskObservation(
                        "answered",
                        f"学生答了小题 {step.id}："
                        + student_content("作答", said)
                        + f"答题模块判定：{verdict}"
                        + (f"（命中常见错答：{mistake.feedback}）" if mistake else "")
                        + "。",
                        shown=text_of(prelude),
                    ),
                    prelude,
                )
            return (
                AskObservation(
                    "said",
                    f"学生在等小题 {step.id} 的时候写了："
                    + student_content("学生的话", said)
                    + "程序判不了：读一读他是在答这道小题，还是在说别的。",
                    read=True,
                ),
                [],
            )
        return AskObservation("said", "学生说：" + student_content("学生的话", said), read=True), []

    async def _decide(
        self, turn: AskTurn, reply: AskReply, observation: AskObservation, prelude: list[dict]
    ) -> AsyncIterator[TutorEvent]:
        """把这一轮交给 Agent。提议没过底线、学生还什么都没看到时，告诉它哪里不行、让它重新决定一次；
        模型不可用、预算用尽、超时，或者重新决定也不行，降级。"""
        for event in reply.blocks_of(prelude):
            yield event
        last = self.turns + 1 >= MAX_TURNS
        reason = "答疑模型不可用"
        proposal: dict | None = None
        asked = observation
        loop = asyncio.get_running_loop()
        began = loop.time()
        for attempt in range(2):
            if not self.deps.harness.available(Tier.light):
                break
            stream = AskStream(self, turn, reply, asked, last=last)
            retry: str | None = None
            try:
                async for event in stream.events():
                    yield event
                return
            except Fallback as error:
                reason, retry = str(error)[:400], error.retry
            except Exception as error:
                if stream.committed:
                    raise  # 模型的话已经给学生看到了：不能再换成降级，让 Runner 按检查点回滚这一轮
                log.warning("ask.turn fell back for %s: %r", self.id, error)
                reason = str(error)[:400] or type(error).__name__
            proposal = stream.partial()
            if (
                retry is None
                or attempt
                or stream.committed
                or turn.cancelled
                or loop.time() - began > RETRY_WITHIN_S
            ):
                break
            self.record_decision("rejected", reason, proposal)
            asked = replace(
                asked,
                text=asked.text
                + f"\n你刚才的决定没被采用：{retry}这一轮重新决定（学生还没看到你的话）。",
                read=asked.read and stream.read_verdict is None,
                shown="；".join(x for x in (asked.shown, stream.read_shown) if x),
            )
        if turn.cancelled:
            return
        self.record_decision("fallback", reason, proposal)
        for event in self._fallback(turn, reply):
            yield event

    def _fallback(self, turn: AskTurn, reply: AskReply) -> list[TutorEvent]:
        """降级：一句如实的话，学生看不到报错。连着两轮这样（或者轮数用完）就收住，有焦点时给「练这一章」。"""
        self.fallbacks += 1
        close = self.fallbacks >= 2 or self.turns + 1 >= MAX_TURNS
        blocks = [text_block(CLOSING_REPLY if close else FALLBACK_REPLY)]
        if close and self.focus_kp is not None:
            offer = self.offer({"action": "practice_kp", "kp": self.focus_kp})
            if offer is not None:
                blocks.append(offer)
        return [*reply.blocks_of(blocks), *self.finish_turn(turn, reply, close=close)]

    async def _protect(self, text: str) -> None:
        """学生这句话里能算的式子：算出结果，之后整个会话都不下发（第二道防线，protect.py）。"""
        try:
            found = await asyncio.wait_for(
                asyncio.to_thread(protect.results, text), PROTECT_TIMEOUT_S
            )
        except Exception:
            log.warning("protecting student expressions failed for %s", self.id, exc_info=True)
            return
        for answer in found:
            if len(self.protected) >= MAX_PROTECTED:
                break
            if all(answer.values != p.values for p in self.protected):
                self.protected.append(answer)


def _input_text(answer: StudentInput) -> str:
    match answer:
        case TextInput(text=text):
            return text
        case NumberInput(value=value):
            return value
        case ChoiceInput(key=key):
            return key
        case CommandInput(command=command):
            return {"dont_understand": "我不懂", "rephrase": "换个说法"}.get(
                command.value, command.value
            )
        case HintRequestInput():
            return "请求提示"
    return ""


def _same(a: str, b: str) -> bool:
    x, y = parse_student_number(a), parse_student_number(b)
    if x is not None and y is not None:
        return math.isclose(x, y, rel_tol=1e-9, abs_tol=1e-9)
    return re.sub(r"[\s$]", "", a) == re.sub(r"[\s$]", "", b)
