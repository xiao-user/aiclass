"""一对一带练 Agent：持有一个任务的全部教学状态，自己编排每一回合（docs/tech/learning-agent-runtime.md 第 5 节）。

一回合：程序先做程序该做的（判定、记账、提示解锁、是否解出），再把“下一步教什么”交给 Agent（turn.py），
Agent 不可用时走降级路线。交付保证——输入幂等、失败回滚、提交前核验、预算——由通用 AgentRunner 负责。
"""

from __future__ import annotations

import asyncio
import logging
import re
from collections import Counter
from collections.abc import AsyncIterator, Callable
from contextlib import aclosing
from dataclasses import asdict, dataclass, replace
from datetime import datetime
from typing import Any, Literal

from pydantic import BaseModel

from ..bank import BankEntry, QuestionBank, Reference
from ..config import Settings
from ..content import SkillPoint
from ..education.guards import GuardContext, KeywordModeration, ProtectedAnswer
from ..education.policy import student_content
from ..harness import Harness
from ..harness.agent import AgentDefinition, Emit, Finish, Reserve, RunContext
from ..harness.models.base import Tier
from ..harness.progress import RunActivity, publish
from ..harness.tools.mathtools import normalize_math
from ..ops.learning_identity import task_owner
from ..protocol.base import ErrorCause, FeedbackTone, HintLockReason, TutorCommand, TutorPhase
from ..protocol.blocks import block_text
from ..protocol.problem import Problem
from ..protocol.tutor import (
    STUDENT_INPUT,
    AwaitingInput,
    BlockCompleted,
    ChoiceInput,
    CommandInput,
    ConversationMessage,
    HintRequestInput,
    HintState,
    NumberInput,
    SessionOutcome,
    StudentInput,
    TextInput,
    TurnCompleted,
    TurnStarted,
    TutorContext,
    TutorEvent,
)
from . import hints, wrapup
from .answers import ChoiceAnswer, TextAnswer
from .authoring import FINAL_ON_CORRECT, plan_to_script
from .check import check_finals, check_text
from .events import activity_status
from .hint_policy import HintPolicy
from .ledger import Ledger, Verdict, judge
from .planning import PlanService
from .reply import Reply
from .script import (
    FAILED_MESSAGE,
    OFFLINE_MESSAGE,
    ScriptMistake,
    ScriptStep,
    TutorScript,
    feedback_block,
    text_of,
    unavailable_script,
)
from .turn import (
    MAX_DECISIONS,
    DiagnosisUpdate,
    Fallback,
    Observation,
    Reading,
    TurnStream,
    reading_feedback,
)

log = logging.getLogger(__name__)

TUTOR_AGENT = AgentDefinition(
    "tutor", "2", skills=("tutor.decide", "tutor.hint", "tutor.wrapup", "tutor.judge")
)

PLAN_TIMEOUT_S = 90.0
RETRY_WITHIN_S = 12.0  # 被底线拒掉的提议，这么久以内才让 Agent 重新决定一次（学生多等 3～6 秒）
UNCERTAIN_NOTICE = "这道题我不太有把握，讲完以后建议再问问老师。"
REFUSAL = "我不会直接告诉你答案——自己做出来的，才真正记得住。"
MAX_EVIDENCE = 24
MAX_DIAGNOSIS = 16
MAX_DECISION_RECORDS = 32
MAX_CONVERSATION = 12


class Evidence(BaseModel):
    """一次作答：问的是哪一问、学生写了什么、判定（谁判的）、命中了哪条误解。"""

    id: str
    resource_id: str  # 检查点 ID；练习入口的整题作答是 original
    question: str
    input: dict[str, Any]
    verdict: Verdict
    source: Literal["program", "agent", "check"] = "program"
    misconception: str | None = None
    assisted: bool = False  # 作答之前已经得到过帮助
    submitted: bool = True  # 练习里没提交的草稿为 False


@dataclass
class TutorDeps:
    """带练 Agent 依赖的服务。同一个对象被所有任务共享。"""

    harness: Harness
    bank: QuestionBank
    plans: PlanService
    settings: Settings
    now: Callable[[], datetime]
    moderation: KeywordModeration
    # 细分知识点目录：收尾时把确认的误解落到一个细则上（outcome.focusSkill）
    skills: tuple[SkillPoint, ...] = ()

    def blocked(self, text: str) -> bool:
        return self.moderation.check(text, GuardContext()).action == "block"


@dataclass
class Turn:
    """一次运行的临时状态，运行结束就丢掉。"""

    run: RunContext | None = None
    input: StudentInput | None = None  # None 表示开场
    # 提交时写进对话记录、计入输入次数的作答；被拦截的输入不记
    record: StudentInput | None = None

    @property
    def cancelled(self) -> bool:
        return self.run is not None and self.run.cancelled

    @classmethod
    def of(cls, run: RunContext) -> Turn:
        payload = run.payload
        if "sessionId" in payload:  # StartSessionRequest：开场
            return cls(run)
        return cls(run, input=STUDENT_INPUT.validate_python(payload))


class TutorAgent:
    definition = TUTOR_AGENT

    def __init__(
        self,
        deps: TutorDeps,
        *,
        owner: str,
        task_id: str,
        problem: Problem,
        context: TutorContext,
        script: TutorScript,
        source: str,
        reference: Reference | None = None,
        planned: bool = True,
    ) -> None:
        self.deps = deps
        self.owner = owner
        self.id = task_id
        self.problem = problem
        self.context = context
        self.script = script
        self.source = source
        # 题库里的标准答案（只有标准答案、没有教研脚本的题）：备课结果要和它一致
        self.reference = reference
        self.planned = planned
        # 备课任务由 PlanService 持有、可能被几个任务共用：任务结束时不取消它
        self.plan_task: asyncio.Future | None = None
        self.ledger = Ledger()
        self.evidence: list[Evidence] = []
        self.diagnosis: list[dict] = []
        self.decisions: list[dict] = []
        self.hints: list[dict] = []
        self.wrapup: dict | None = None
        self.conversation: list[ConversationMessage] = []
        self.input_count = 0
        self.generated = 0
        self.calls = 0
        self.policy = HintPolicy(context.hint_strictness)

    # ------------------------------------------------------------ 创建与检查点

    @classmethod
    def create(
        cls, deps: TutorDeps, task_id: str, problem: Problem, context: TutorContext
    ) -> TutorAgent:
        """新任务：课来自教研题库、现场备课，或者没有模型时如实说明。"""
        entry = lookup(deps.bank, problem)
        reference: Reference | None = None
        if entry is not None:
            if not problem.knowledge_point_ids:
                problem = problem.model_copy(
                    update={"knowledge_point_ids": entry.problem.knowledge_point_ids}
                )
            if entry.problem.figures and not problem.figures:
                # 题库里这道题有配图，客户端交来的没带：以题库的为准，模型要看图
                problem = problem.model_copy(update={"figures": entry.problem.figures})
        if entry is not None and entry.script is not None:
            script, source, planned = entry.script, "bank", True
        elif deps.harness.available(Tier.reasoning):
            reference = entry.reference if entry is not None else None
            script, source, planned = unavailable_script(FAILED_MESSAGE), "generated", False
        else:
            script, source, planned = unavailable_script(OFFLINE_MESSAGE), "offline", True
        agent = cls(
            deps,
            owner=task_owner(),
            task_id=task_id,
            problem=problem,
            context=context,
            script=script,
            source=source,
            reference=reference,
            planned=planned,
        )
        if not planned:
            agent.plan_task = deps.plans.ensure(
                problem, context.grade.value, reference, task_id, context
            )
        log.info("tutor session %s: source=%s", task_id, source)
        return agent

    @classmethod
    def from_checkpoint(cls, deps: TutorDeps, owner: str, task_id: str, data: dict) -> TutorAgent:
        """进程重启后按最后提交的检查点重建：不重新备课，也不重判已完成的输入。"""
        agent = cls(
            deps,
            owner=owner,
            task_id=task_id,
            problem=Problem.model_validate(data["problem"]),
            context=TutorContext.model_validate(data["context"]),
            script=TutorScript.from_json(data["script"]),
            source=data["source"],
            reference=Reference(**data["reference"]) if data.get("reference") else None,
        )
        agent.restore(data)
        return agent

    def snapshot(self) -> dict:
        return {
            "problem": self.problem.to_wire(),
            "context": self.context.to_wire(),
            "source": self.source,
            "reference": asdict(self.reference) if self.reference else None,
            "planned": self.planned,
            "script": self.script.to_json(),
            "ledger": self.ledger.model_dump(mode="json"),
            "evidence": [e.model_dump(mode="json") for e in self.evidence],
            "diagnosis": self.diagnosis,
            "decisions": self.decisions,
            "hints": self.hints,
            "wrapup": self.wrapup,
            "conversation": [m.to_wire() for m in self.conversation],
            "input_count": self.input_count,
            "generated": self.generated,
            "calls": self.calls,
        }

    def restore(self, checkpoint: dict) -> None:
        self.problem = Problem.model_validate(checkpoint["problem"])
        self.context = TutorContext.model_validate(checkpoint["context"])
        self.policy = HintPolicy(self.context.hint_strictness)
        self.planned = checkpoint["planned"]
        self.script = TutorScript.from_json(checkpoint["script"])
        self.ledger = Ledger.model_validate(checkpoint["ledger"])
        self.evidence = [Evidence.model_validate(e) for e in checkpoint["evidence"]]
        self.diagnosis = list(checkpoint["diagnosis"])
        self.decisions = list(checkpoint["decisions"])
        self.hints = list(checkpoint["hints"])
        self.wrapup = checkpoint["wrapup"]
        self.conversation = [
            ConversationMessage.model_validate(m) for m in checkpoint["conversation"]
        ]
        self.input_count = checkpoint["input_count"]
        self.generated = checkpoint["generated"]
        self.calls = checkpoint["calls"]

    def verify(self, result: dict, checkpoint: dict, completed: bool) -> bool:
        """提交前核对：这一轮的结果和账本一致（领域规则，不是模型说了算）。"""
        turn = TurnCompleted.model_validate(result)
        ledger = Ledger.model_validate(checkpoint["ledger"])
        script = checkpoint["script"]
        if completed != ledger.completed or completed != (turn.phase == TutorPhase.completed):
            return False
        outcome = turn.outcome
        if outcome is None:
            # 结束会话的那一轮总带结果；结束之后再收到的输入只回一句"讲完了"，没有新的结果
            return True
        if not completed or outcome.solved != ledger.solved:
            return False
        if outcome.final_answer != script["summary"]["finalAnswer"]:
            return False
        if outcome.evidence_eligible != (ledger.solved and not script["uncertain"]):
            return False
        if (outcome.hints_used, outcome.max_hint_level, outcome.wrong_attempts) != (
            ledger.hints_used,
            ledger.max_hint_level,
            ledger.wrong_attempts,
        ):
            return False
        variant = outcome.variant_outcome
        if variant is None:
            return not ledger.variant.entered
        planned = script.get("variant")
        return (
            bool(planned)
            and ledger.variant.entered
            and variant.problem.to_wire() == planned["problem"]
            and variant.correct == ledger.variant.answer_correct
            and variant.evidence_eligible == (not script["uncertain"])
            and (variant.hints_used, variant.max_hint_level, variant.wrong_attempts)
            == (ledger.variant.hints_used, ledger.variant.hint_level, ledger.variant.attempts)
        )

    # ------------------------------------------------------------ 状态的视图

    def now(self) -> datetime:
        return self.deps.now()

    @property
    def public_context(self) -> TutorContext:
        return self.context

    @property
    def current_step(self) -> ScriptStep | None:
        return self.script.step(self.ledger.current)

    @property
    def phase(self) -> TutorPhase:
        if self.ledger.completed:
            return TutorPhase.completed
        if self.ledger.in_variant:
            return TutorPhase.variant
        step = self.current_step
        return step.phase if step is not None else TutorPhase.understand

    @property
    def awaiting(self) -> AwaitingInput:
        if self.ledger.completed:
            return AwaitingInput()
        step = self.current_step
        return step.awaiting if step is not None else AwaitingInput()

    @property
    def hint_state(self) -> HintState:
        return self.ledger.hint_state(self.policy, self.now())

    def next_final(self) -> ScriptStep:
        finals = self.script.finals
        return next((s for s in finals if not self.ledger.passed(s.id)), finals[0])

    def selectable(self, step_id: str) -> ScriptStep | None:
        """Agent 选的下一问：在课里；选了已经判对的最终核对就换成还没判对的那一问。"""
        step = self.script.step(step_id)
        if step is None or self.ledger.in_variant or self.ledger.completed:
            return None
        if step.phase == TutorPhase.variant:
            return None
        if step.final and self.ledger.passed(step.id):
            return self.next_final()
        return step

    def add_step(self, step: ScriptStep) -> None:
        """Agent 现出的新小问题：放在最终核对之前。"""
        script = self.script
        self.script = replace(script, steps=[*script.teaching, step, *script.finals])

    def protected_answers(self, extra: ScriptStep | None = None) -> list[ProtectedAnswer]:
        """学生还没做出来的答案：原题最终答案、还没答对的检查点、这一轮要问的那一问。"""
        protected: list[ProtectedAnswer] = []
        if not self.ledger.solved:
            numbers = final_numbers(self.script, self.problem)
            if numbers:
                protected.append(ProtectedAnswer("final", numbers))
            for step in self.script.finals:
                values = step.accept.protected_values()
                if values:
                    protected.append(ProtectedAnswer(f"step:{step.id}", values))
        for step in self.script.teaching:
            if not self.ledger.passed(step.id) or (extra is not None and step.id == extra.id):
                values = step.accept.protected_values()
                if values:
                    protected.append(ProtectedAnswer(f"step:{step.id}", values))
        if extra is not None and extra not in self.script.steps:
            values = extra.accept.protected_values()
            if values:
                protected.append(ProtectedAnswer(f"step:{extra.id}", values))
        return protected

    def verified_final_answers(self) -> list[ProtectedAnswer]:
        """备课核验过的原题最终答案（数值 / 式子）。没有核验值（题库脚本、选择题）就是空：
        新问题的文字只对它们做数字匹配，从答案那句话里取数会误拦合理的问题。"""
        if not self.script.summary.final_values or self.ledger.solved:
            return []
        numbers = final_numbers(self.script, self.problem)
        return [ProtectedAnswer("final", numbers)] if numbers else []

    def misconception_found(self) -> str | None:
        """这次讲题里有证据的误解：Agent 确认过的优先，其次是错答命中次数最多的那条。"""
        for note in reversed(self.diagnosis):
            if note["status"] in ("confirmed", "repaired") and note.get("misconception"):
                return note["misconception"]
        hits = Counter(
            e.misconception for e in self.evidence if e.misconception and e.verdict != "correct"
        )
        return hits.most_common(1)[0][0] if hits else None

    def diagnosis_text(self, *, confirmed_only: bool = True) -> str | None:
        """诊断的一句话描述（给结果和收尾）。只有怀疑、没有证据时，confirmed_only 为真就是 None。"""
        key = self.misconception_found()
        if key == "new":
            note = next(
                (
                    n
                    for n in reversed(self.diagnosis)
                    if n.get("misconception") == "new" and n["note"]
                ),
                None,
            )
            return note["note"] if note else None
        found = self.script.misconception(key)
        if found is not None:
            return found.description
        if not confirmed_only and self.diagnosis:
            last = self.diagnosis[-1]
            described = self.script.misconception(last.get("misconception"))
            text = described.description if described else last.get("note") or ""
            return f"{text}（{last['status']}）" if text else None
        return None

    def error_cause(self) -> ErrorCause | None:
        key = self.misconception_found()
        found = self.script.misconception(key)
        if found is not None and found.cause is not None:
            return found.cause
        if self.wrapup and self.wrapup.get("error_cause"):
            return ErrorCause(self.wrapup["error_cause"])
        return self.script.summary.suggested_error_cause

    def outcome(self) -> SessionOutcome:
        return self.ledger.outcome(
            self.script,
            self.problem,
            error_cause=self.error_cause(),
            diagnosis=self.diagnosis_text(),
            focus_skill=(self.wrapup or {}).get("focus_skill"),
        )

    # ------------------------------------------------------------ Agent 回合里用到的记账

    def record_evidence(
        self,
        step: ScriptStep,
        answer: StudentInput,
        verdict: Verdict,
        source: Literal["program", "agent", "check"],
        misconception: str | None,
    ) -> None:
        record = self.ledger.record(step.id)
        self.evidence = [
            *self.evidence,
            Evidence(
                id=self._evidence_id(step),
                resource_id=step.id,
                question=step.question[:300],
                input=answer.to_wire(),
                verdict=verdict,
                source=source,
                misconception=misconception if self.script.misconception(misconception) else None,
                assisted=record.hint_level > 0,
            ),
        ][-MAX_EVIDENCE:]

    def _evidence_id(self, step: ScriptStep) -> str:
        base = f"answer:{self.input_count + 1}"
        return base if all(e.id != base for e in self.evidence) else f"{base}:{step.id}"

    def apply_reading(
        self, reply: Reply, turn: Turn, step: ScriptStep, reading: Reading
    ) -> list[TutorEvent]:
        """Agent 读出了学生这句话是对这一问的作答：记账，发反馈块（语气由判定决定）。"""
        assert turn.input is not None and reading.verdict is not None
        self.record_evidence(step, turn.input, reading.verdict, "agent", reading.misconception)
        self.ledger.answered(step, reading.verdict)
        block = reading_feedback(reading, step, self.protected_answers(), self.problem.stem)
        return reply.block(block)

    def note_diagnosis(self, update: DiagnosisUpdate) -> None:
        key = update.misconception
        if key is not None and key != "new" and self.script.misconception(key) is None:
            key = None
        if key is None and not update.note:
            return
        note = {"misconception": key, "status": update.status, "note": update.note[:120]}
        if self.diagnosis and {k: self.diagnosis[-1].get(k) for k in note} == note:
            return
        self.diagnosis = [*self.diagnosis, {**note, "turn": self.ledger.turn_counter}][
            -MAX_DIAGNOSIS:
        ]

    def record_decision(self, source: str, reason: str, proposal: dict | None) -> None:
        self.decisions = [
            *self.decisions,
            {
                "source": source,
                "reason": reason[:400],
                "resource_id": self.ledger.current,
                "proposal": proposal,
            },
        ][-MAX_DECISION_RECORDS:]

    def remember(self, answer: StudentInput | None, blocks: list[Any]) -> None:
        """原题阶段的对话记录（最近 12 条），供下一回合的 Agent、提示和收尾参考。"""
        if self.ledger.solved or self.ledger.in_variant or self.ledger.completed:
            return
        if answer is not None:
            text = _input_text(answer)
            if text:
                self.conversation.append(ConversationMessage(role="student", content=text[:1200]))
        said = "\n".join(t for b in blocks if (t := block_text(b))).strip()
        if said:
            self.conversation.append(ConversationMessage(role="tutor", content=said[:1200]))
        self.conversation = self.conversation[-MAX_CONVERSATION:]

    def finish_turn(
        self, turn: Turn, reply: Reply, outcome: SessionOutcome | None = None
    ) -> list[TutorEvent]:
        """turn_completed 之前让这一轮生效：对话记录、输入次数。"""
        if turn.cancelled:
            return []
        self.remember(turn.record, reply.blocks)
        if turn.record is not None:
            self.input_count += 1
        return reply.complete(outcome)

    # ------------------------------------------------------------ 回合

    async def execute(self, run: RunContext):
        before = self.snapshot()
        turn = Turn.of(run)
        async with aclosing(self._turn(turn)) as source:
            async for event in source:
                payload = {"event": event.event, **event.to_wire()}
                if isinstance(event, TurnStarted):
                    # 被打断的回复用过的轮次号、块号不再复用
                    for name in ("turn_counter", "block_counter"):
                        before["ledger"][name] = max(
                            before["ledger"][name], getattr(self.ledger, name)
                        )
                    yield Reserve(before)
                if isinstance(event, TurnCompleted):
                    yield Finish(payload, self.snapshot(), self.ledger.completed)
                else:
                    yield Emit(payload, durable=isinstance(event, TurnStarted | BlockCompleted))

    async def _turn(self, turn: Turn) -> AsyncIterator[TutorEvent]:
        if turn.input is None:
            async for event in self._open(turn):
                yield event
            return
        answer = turn.input
        if self.ledger.completed:
            # 讲完之后再收到输入：阶段仍是"已完成"，没有新的结果
            turn.record = answer
            reply = Reply(self, "正在思考…")
            for event in reply.block(
                feedback_block("这道题已经讲完啦。可以回到首页，再拍一道题试试。")
            ):
                yield event
            for event in self.finish_turn(turn, reply):
                yield event
            return
        if (isinstance(answer, TextInput) and self.deps.blocked(answer.text)) or (
            isinstance(answer, CommandInput)
            and answer.focus_text
            and self.deps.blocked(answer.focus_text)
        ):
            reply = Reply(self, "正在思考…")
            for event in reply.block(
                feedback_block("我们把注意力放回题目上吧。说说你对这一步的想法？")
            ):
                yield event
            for event in self.finish_turn(turn, reply):
                yield event
            return
        if not self.planned and _advances(answer):
            async for event in self._ensure_lesson(turn):
                yield event
            if turn.cancelled:
                return
        if self.current_step is None:
            # 课没备好就开始了讲题（或备课失败）：开场那一轮已经如实说明并结束
            async for event in self._open(turn):
                yield event
            return
        match answer:
            case HintRequestInput():
                stream = self._hint(turn)
            case CommandInput(command=TutorCommand.skip_variant):
                stream = self._skip(turn)
            case CommandInput(command=TutorCommand.i_solved_it):
                stream = self._solved_it(turn)
            case CommandInput():
                stream = self._command(turn, answer.command)
            case TextInput(text=text) | NumberInput(value=text) if asks_for_answer(text):
                stream = self._hint(turn, refusal=True)
            case _ if self.ledger.in_variant:
                stream = self._variant_answer(turn, answer)
            case _:
                stream = self._answer(turn, answer)
        async with aclosing(stream) as events:
            async for event in events:
                yield event

    # ------------------------------------------------------------ 开场与备课

    async def _open(self, turn: Turn) -> AsyncIterator[TutorEvent]:
        async for event in self._ensure_lesson(turn):
            yield event
        if turn.cancelled:
            return
        reply = Reply(self, "正在看题…")
        if not self.script.can_solve or not self.script.finals:
            # 课没备好：如实说明并结束，不用通用读题冒充教学，也不计解题证据
            for event in reply.blocks_of(
                self.script.summary.extra or [feedback_block(FAILED_MESSAGE)]
            ):
                yield event
            self.ledger.finish()
            for event in self.finish_turn(turn, reply, outcome=self.outcome()):
                yield event
            return
        self._seed_entry()
        prelude = [feedback_block(UNCERTAIN_NOTICE)] if self.script.uncertain else []
        observation = Observation(kind="start", text=self._start_text())
        async for event in self._decide(turn, reply, observation, prelude):
            yield event

    def _start_text(self) -> str:
        entry = next((e for e in self.evidence if e.id == "practice-entry"), None)
        if entry is None:
            return "开始讲题。学生还没有作答。"
        shown = entry.input.get("value", entry.input.get("text", entry.input.get("key", "")))
        found = self.script.misconception(entry.misconception)
        return (
            "开始讲题。学生在练习里对这道题的作答："
            + student_content("作答", str(shown))
            + f"程序判定：{entry.verdict}"
            + (f"，命中误解 {found.id}（{found.description}）" if found else "")
            + ("" if entry.submitted else "（只是草稿，没有提交）")
            + "。"
        )

    async def _ensure_lesson(self, turn: Turn) -> AsyncIterator[TutorEvent]:
        """备课还在做就转发真实的备课进度，做完后接进任务。"""
        if self.planned:
            return
        if self.plan_task is None:
            self.plan_task = self.deps.plans.ensure(
                self.problem, self.context.grade.value, self.reference, self.id, self.context
            )
        task = self.plan_task
        if task.done():
            await self._merge_lesson()
            return
        waiting = RunActivity(id=f"prepare:{self.id}", skill="tutor.plan", operation="prepare")
        yield activity_status(waiting)

        async def relay():
            async for event in self.deps.plans.progress(task):
                publish(event)

        watcher = asyncio.create_task(relay())
        try:
            await self._merge_lesson()
        finally:
            if not task.done() or turn.cancelled:
                watcher.cancel()
            await asyncio.gather(watcher, return_exceptions=True)
        if not turn.cancelled:
            yield activity_status(waiting.model_copy(update={"state": "completed"}))

    async def _merge_lesson(self) -> None:
        """等备课结果（共享任务不会因本次停止而取消）；失败时如实收尾。"""
        assert self.plan_task is not None
        script: TutorScript | None = None
        try:
            done, _ = await asyncio.wait((self.plan_task,), timeout=PLAN_TIMEOUT_S)
            if self.plan_task not in done:
                raise TimeoutError("lesson preparation timed out")
            prepared = self.plan_task.result()
            script = replace(
                plan_to_script(prepared.plan, self.problem), uncertain=prepared.uncertain
            )
        except Exception as error:
            log.warning("plan failed for %s: %r", self.id, error)
        self.script = script or unavailable_script(FAILED_MESSAGE)
        self.planned = True

    def _seed_entry(self) -> None:
        """练习入口带来的作答：拿原题最终核对去判，记成证据（只是诊断线索，不能直接完成）。"""
        if any(e.id == "practice-entry" for e in self.evidence):
            return
        attempt = self.context.initial_attempt
        hints_used = max(self.context.practice_hints_used, attempt.hints_used if attempt else 0)
        if attempt is None:
            self.ledger.entry(incorrect=False, hints=hints_used)
            return
        entry: StudentInput = (
            ChoiceInput(key=attempt.value)
            if attempt.kind == "choice"
            else NumberInput(value=attempt.value)
            if attempt.kind == "number"
            else TextInput(text=attempt.value)
        )
        verdict: Verdict = "unsure"
        mistake: ScriptMistake | None = None
        finals = self.script.finals
        if len(finals) == 1 and not self.script.uncertain:
            judged = judge(finals[0], entry)
            if judged is not None:
                verdict = judged
                mistake = finals[0].mistake_for(entry) if judged == "incorrect" else None
        self.evidence.append(
            Evidence(
                id="practice-entry",
                resource_id="original",
                question=self.problem.stem[:300],
                input=entry.to_wire(),
                verdict=verdict,
                misconception=mistake.misconception if mistake else None,
                assisted=hints_used > 0,
                submitted=attempt.reported_correct is not None,
            )
        )
        self.ledger.entry(
            incorrect=verdict == "incorrect" and attempt.reported_correct is not None,
            hints=hints_used,
        )

    # ------------------------------------------------------------ 作答

    async def _answer(self, turn: Turn, answer: StudentInput) -> AsyncIterator[TutorEvent]:
        step = self.current_step
        assert step is not None
        turn.record = answer
        reply = Reply(self, "正在看你的回答…")
        verdict = judge(step, answer)
        if verdict is not None:
            async for event in self._judged(turn, reply, step, answer, verdict, "program"):
                yield event
            return
        typed: list[tuple[ScriptStep, Verdict, str]] = []
        if isinstance(answer, TextInput):
            # 打字写的回答里有原题的答案：答题模块当场核对（多小问可以一次写全），不让学生再去答题区交一遍
            typed = await self._check_finals(turn, step, answer.text)
            if turn.cancelled:
                return
        notes: list[str] = []
        for final, result, _ in typed:
            if final.id != step.id and result != "unsure":
                self.record_evidence(final, answer, result, "check", None)
                self.ledger.answered(final, result)
                notes.append(f"这段话同时答对了原题最终核对 {final.id}。")
        mine = next(((r, fb) for f, r, fb in typed if f.id == step.id), None)
        if mine is not None and mine[0] != "unsure":
            async for event in self._judged(
                turn, reply, step, answer, mine[0], "check", checked=mine[1], notes=notes
            ):
                yield event
            return
        if self.ledger.finals_passed(self.script):
            prelude = [feedback_block(FINAL_ON_CORRECT, FeedbackTone.positive)]
            async for event in self._solved(turn, reply, prelude):
                yield event
            return
        # 程序判不了、答题模块也没确认答案的一段话：交给 Agent 读（原题最终核对只认答题模块，Agent 只负责回应）
        said = student_content("学生的话", _input_text(answer))
        if step.final:
            self.record_evidence(step, answer, "unsure", "program", None)
            unclear = f"（{mine[1]}）" if mine and mine[1] else ""
            observation = Observation(
                kind="said",
                text=(
                    "学生在原题最终核对这一问没有用下面的答题区，而是写了："
                    + said
                    + f"答题模块没能从这段话里确认他的答案{unclear}。"
                    + "你不判断他的结论：回应他的话，需要时请他在下面的答题区提交。"
                    + "".join(notes)
                ),
                step_id=step.id,
            )
        else:
            observation = Observation(
                kind="said",
                text=f"学生在 {step.id} 这一问写了："
                + said
                + "程序判不了，需要你读。"
                + "".join(notes),
                read=True,
                step_id=step.id,
            )
        async for event in self._decide(turn, reply, observation, []):
            yield event

    async def _judged(
        self,
        turn: Turn,
        reply: Reply,
        step: ScriptStep,
        answer: StudentInput,
        verdict: Verdict,
        source: Literal["program", "check"],
        *,
        checked: str = "",
        notes: list[str] | None = None,
    ) -> AsyncIterator[TutorEvent]:
        """答题模块判出了对错：记账，立刻给反馈；解出原题就收尾，否则交给 Agent 定下一步。"""
        mistake = step.mistake_for(answer) if verdict == "incorrect" else None
        self.record_evidence(
            step, answer, verdict, source, mistake.misconception if mistake else None
        )
        self.ledger.answered(step, verdict)
        prelude = self._verdict_blocks(step, verdict, mistake, checked)
        if verdict == "correct" and step.final and self.ledger.finals_passed(self.script):
            async for event in self._solved(turn, reply, prelude):
                yield event
            return
        observation = Observation(
            kind="answered",
            text=(
                f"学生在 {step.id} 这一问作答："
                + student_content("作答", _input_text(answer))
                + f"答题模块判定：{verdict}"
                + (
                    f"，命中误解 {mistake.misconception}"
                    if mistake and mistake.misconception
                    else ""
                )
                + "。"
                + "".join(notes or ())
            ),
            shown=text_of(prelude),
            step_id=step.id,
            verdict=verdict,
        )
        async for event in self._decide(turn, reply, observation, prelude):
            yield event

    def _verdict_blocks(
        self, step: ScriptStep, verdict: Verdict, mistake: ScriptMistake | None, checked: str
    ) -> list[dict]:
        """答题模块判定之后立刻给学生的反馈块：语气按判定（客户端据此放对 / 错的声音），文字用备课写好的。"""
        if verdict == "correct":
            return step.on_correct or [feedback_block("对了！", FeedbackTone.positive)]
        if mistake is not None:
            return [feedback_block(mistake.feedback, FeedbackTone.corrective)]
        if checked:
            return [feedback_block(checked, FeedbackTone.corrective)]
        if step.on_wrong:
            return step.on_wrong
        return [feedback_block("还差一点，再检查一下这一步。", FeedbackTone.corrective)]

    async def _check_finals(
        self, turn: Turn, step: ScriptStep, text: str
    ) -> list[tuple[ScriptStep, Verdict, str]]:
        """一段话里写出的原题答案交给答题模块核对：当前这一问（如果是最终核对）和话里看得到核验值的
        其他最终核对（check.py 守底线）。备课没把握时和答题区一样照常判，结果本来就不计客观证据。"""
        pending = [f for f in self.script.finals if not self.ledger.passed(f.id)]
        if not pending:
            return []
        return await check_finals(
            self.deps.harness,
            problem=self.problem,
            current=step,
            finals=pending,
            text=text,
            protected=self.protected_answers(step),
            figures=self.deps.plans.figure_data(self.problem),
            session_id=self.id,
        )

    async def _check(self, turn: Turn, step: ScriptStep, text: str) -> tuple[Verdict, str]:
        """变式里文字形式的作答（说明理由、证明）。"""
        assert isinstance(step.accept, TextAnswer)
        problem = (
            self.script.variant.problem
            if self.ledger.in_variant and self.script.variant
            else self.problem
        )
        return await check_text(
            self.deps.harness,
            problem=problem,
            question=text_of(step.ask),
            student_text=text,
            expected=(*step.accept.accepted, self.script.summary.final_answer or ""),
            protected=self.protected_answers(step),
            figures=self.deps.plans.figure_data(problem),
            session_id=self.id,
        )

    async def _solved(
        self, turn: Turn, reply: Reply, prelude: list[dict]
    ) -> AsyncIterator[TutorEvent]:
        """原题解出：反馈 → 收尾的话 → 方法卡 → 变式（或今天先到这里）。"""
        self.ledger.solve()
        for event in reply.blocks_of(prelude):
            yield event
        close = await wrapup.close_out(self, turn)
        if turn.cancelled:
            return
        summary = self.script.summary
        blocks: list[dict] = []
        if close.message:
            blocks.append({"type": "text", "markdown": close.message})
        blocks += [
            *summary.extra,
            {"type": "summary", "title": summary.title, "points": summary.points},
        ]
        variant = self.script.variant
        if variant is not None and not close.skip_variant:
            blocks += [{"type": "variant", "problem": variant.problem.to_wire()}, *variant.step.ask]
            self.ledger.start_variant(variant.step.id, self.now())
            for event in reply.blocks_of(blocks):
                yield event
            for event in self.finish_turn(turn, reply):
                yield event
            return
        if variant is not None:
            # 收尾判断这次太吃力：和学生点「跳过」一样，变式存进错题本之后再练，不记客观证据
            blocks.append(feedback_block(wrapup.SKIP_NOTICE))
            self.ledger.variant.entered = True
            self.ledger.skip_variant()
        else:
            self.ledger.finish()
        for event in reply.blocks_of(blocks):
            yield event
        for event in self.finish_turn(turn, reply, outcome=self.outcome()):
            yield event

    async def _variant_answer(self, turn: Turn, answer: StudentInput) -> AsyncIterator[TutorEvent]:
        """变式是独立作答：程序判，不讲解；两次没做对给讲解并结束。"""
        variant = self.script.variant
        assert variant is not None
        step = variant.step
        turn.record = answer
        reply = Reply(self, "正在检查你的这一步…")
        verdict = judge(step, answer)
        checked = ""
        if (
            verdict is None
            and isinstance(step.accept, TextAnswer)
            and isinstance(answer, TextInput)
        ):
            verdict, checked = await self._check(turn, step, answer.text)
            if turn.cancelled:
                return
        if verdict is None or verdict == "unsure":
            hint = checked or {
                "number": "这道同类题请输入一个数，比如 96 或 3/4。",
                "choice": "点下面的一个选项来回答就可以。",
            }.get(step.awaiting.kind.value, "可以再说具体一点吗？")
            for event in reply.block(feedback_block(hint)):
                yield event
            for event in self.finish_turn(turn, reply):
                yield event
            return
        mistake = step.mistake_for(answer) if verdict == "incorrect" else None
        self.record_evidence(step, answer, verdict, "program", None)
        self.ledger.answered(step, verdict)
        blocks = self._verdict_blocks(step, verdict, mistake, checked)
        if verdict == "correct":
            blocks = [*blocks, feedback_block("同类题也做对了！", FeedbackTone.positive)]
        elif self.ledger.completed:
            blocks = [
                *blocks,
                *variant.solution,
                feedback_block("没关系，先看看这道同类题的讲解，之后再独立试一次。"),
            ]
        for event in reply.blocks_of(blocks):
            yield event
        outcome = self.outcome() if self.ledger.completed else None
        for event in self.finish_turn(turn, reply, outcome=outcome):
            yield event

    # ------------------------------------------------------------ 提示与指令

    async def _hint(self, turn: Turn, *, refusal: bool = False) -> AsyncIterator[TutorEvent]:
        """提示：账本决定能不能给、给几级；文字能现写就现写（hints.py）。"""
        turn.record = turn.input
        reply = Reply(self, "正在准备提示…")
        step = self.current_step
        assert step is not None
        state = self.ledger.grant_hint(self.policy, self.now())
        blocks: list[dict] = []
        if not state.available:
            message = self._locked_message(state)
            blocks.append(feedback_block(f"{REFUSAL}{message}" if refusal else message))
        else:
            level = self.ledger.record(step.id).hint_level
            text = await hints.hint_text(self, turn, step, level)
            if turn.cancelled:
                return
            if refusal:
                blocks.append(feedback_block(f"{REFUSAL}先给你一个提示："))
            blocks.append({"type": "hint", "level": level, "markdown": text})
        for event in reply.blocks_of(blocks):
            yield event
        for event in self.finish_turn(turn, reply):
            yield event

    def _locked_message(self, state: HintState) -> str:
        if state.locked_reason == HintLockReason.need_attempts:
            return (
                f"完整讲解要在你自己尝试 {self.policy.attempts_required_for_full_solution} 次之后才能看，"
                f"还差 {state.attempts_needed or 1} 次。错了也没关系，先试试看！"
            )
        if state.locked_reason == HintLockReason.max_reached:
            return "提示已经全部给你了。照着讲解，把这一步的答案写出来吧！"
        return "先按刚才的提示试一试，写下你的想法，再来拿下一个提示。"

    async def _solved_it(self, turn: Turn) -> AsyncIterator[TutorEvent]:
        """学生说“我已经做出来了”：直接摆出最终核对（变式里就请他在下面作答）。"""
        turn.record = turn.input
        reply = Reply(self, "好的…")
        if self.ledger.in_variant:
            blocks = [
                feedback_block("太好了！把你的答案填在下面，我来检查。", FeedbackTone.positive)
            ]
        else:
            final = self.next_final()
            self.ledger.show(final.id, self.now())
            blocks = [
                feedback_block(
                    "太好了！直接把你的最终答案告诉我，我来帮你检查。", FeedbackTone.positive
                ),
                *final.ask,
            ]
        for event in reply.blocks_of(blocks):
            yield event
        for event in self.finish_turn(turn, reply):
            yield event

    async def _skip(self, turn: Turn) -> AsyncIterator[TutorEvent]:
        turn.record = turn.input
        reply = Reply(self, "好的…")
        if not self.ledger.in_variant:
            for event in self.finish_turn(turn, reply):
                yield event
            return
        for event in reply.block(feedback_block("好的，今天先到这里。这道同类题之后再练。")):
            yield event
        self.ledger.skip_variant()
        for event in self.finish_turn(turn, reply, outcome=self.outcome()):
            yield event

    async def _command(self, turn: Turn, command: TutorCommand) -> AsyncIterator[TutorEvent]:
        """“我不懂这一步”“换个说法”：交给 Agent 换一种讲法；变式是独立作答，不讲解。"""
        turn.record = turn.input
        reply = Reply(self, "换个说法…")
        if self.ledger.in_variant:
            for event in reply.block(
                feedback_block("这道同类题要你自己独立完成。卡住了可以点「给我提示」。")
            ):
                yield event
            for event in self.finish_turn(turn, reply):
                yield event
            return
        label = "我不懂这一步" if command == TutorCommand.dont_understand else "换个说法"
        observation = Observation(
            kind="command",
            text=f"学生点了「{label}」（当前这一问：{self.ledger.current}）。"
            + (
                "\n学生圈选了以下内容并请求解释；这是提问，不是作答：\n"
                + student_content("圈选内容", turn.input.focus_text)
                if isinstance(turn.input, CommandInput) and turn.input.focus_text
                else ""
            ),
            step_id=self.ledger.current,
        )
        async for event in self._decide(turn, reply, observation, []):
            yield event

    # ------------------------------------------------------------ Agent 决策与降级

    async def _decide(
        self, turn: Turn, reply: Reply, observation: Observation, prelude: list[dict]
    ) -> AsyncIterator[TutorEvent]:
        """把这一轮交给 Agent。它的提议没过底线、学生还什么都没看到时，告诉它哪里不行、让它重新决定一次；
        模型不可用、预算用尽、超时，或者重新决定也不行，走降级路线。"""
        for event in reply.blocks_of(prelude):
            yield event
        reason = "教学模型不可用或决策次数已达上限"
        proposal: dict | None = None
        asked = observation  # 给模型看的这一轮（重新决定时带上被拒的原因）
        loop = asyncio.get_running_loop()
        began = loop.time()
        for attempt in range(2):
            if not (self.deps.harness.available(Tier.light) and self.calls < MAX_DECISIONS):
                break
            self.calls += 1
            stream = TurnStream(self, turn, reply, asked)
            retry: str | None = None
            try:
                async for event in stream.events():
                    yield event
                return
            except Fallback as error:
                reason, retry = str(error)[:400], error.retry
            except Exception as error:
                if stream.committed:
                    raise  # 模型的决定已经生效：不能再换成降级路线，让 Runner 按检查点回滚这一轮
                log.warning("tutor.decide fell back for %s: %r", self.id, error)
                reason = str(error)[:400] or type(error).__name__
            proposal = stream.partial()
            if stream.read_verdict is not None and stream.read_verdict != "unsure":
                # Agent 已经读出了判定（记了账、发了反馈块），只是后面的决定没过底线：按这次作答的判定走
                observation = replace(
                    observation, kind="answered", read=False, verdict=stream.read_verdict
                )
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
        async for event in self._fallback(turn, reply, observation):
            yield event

    async def _fallback(
        self, turn: Turn, reply: Reply, observation: Observation
    ) -> AsyncIterator[TutorEvent]:
        """降级路线：没有 Agent 也是完整的一轮。答对了问下一个没做过的检查点（或最终核对），
        答错了留在这一问（反馈已经发了），读不了的话请他用选项或数字回答。"""
        current = self.current_step
        blocks: list[dict] = []
        if observation.kind == "said":
            blocks.append(
                feedback_block(
                    "还不能确认这一步，可以再说说你的想法，或者用选项、数字来回答。"
                    if observation.read
                    else "最终答案请在下面的答题区提交，我来核对。"
                )
            )
        elif observation.kind == "command" and current is not None:
            blocks += current.rephrase or [
                feedback_block(
                    f"换个角度想：{current.hints[0]}"
                    if current.hints
                    else "我们再读一遍题目，找找关键条件。"
                )
            ]
        elif observation.kind == "answered" and observation.verdict != "correct" and current:
            record = self.ledger.record(current.id)
            if record.attempts >= 2 and record.hint_level == 0:
                blocks.append(feedback_block("卡住了也没关系，可以点下面的「给我提示」。"))
        step = self._fallback_step(observation)
        if observation.kind == "start" or step.id != self.ledger.current:
            self.ledger.show(step.id, self.now())
            blocks += step.ask
        for event in reply.blocks_of(blocks):
            yield event
        for event in self.finish_turn(turn, reply):
            yield event

    def _fallback_step(self, observation: Observation) -> ScriptStep:
        script, ledger = self.script, self.ledger
        open_steps = [s for s in script.teaching if not ledger.passed(s.id) and not s.generated]
        if observation.kind == "start":
            entry = next((e for e in self.evidence if e.id == "practice-entry"), None)
            if entry is not None and entry.verdict == "correct":
                return self.next_final()
            if entry is not None and entry.misconception:
                for step in script.teaching:
                    if any(m.misconception == entry.misconception for m in step.mistakes):
                        return step
            return open_steps[0] if open_steps else self.next_final()
        current = self.current_step
        if observation.kind == "answered" and observation.verdict == "correct":
            if current is not None and current in script.teaching:
                later = script.teaching[script.teaching.index(current) + 1 :]
                following = [s for s in later if not ledger.passed(s.id) and not s.generated]
                if following:
                    return following[0]
            return open_steps[0] if open_steps else self.next_final()
        if current is None:
            return open_steps[0] if open_steps else self.next_final()
        return current


def final_numbers(script: TutorScript, problem: Problem) -> tuple[str, ...]:
    """原题最终答案里要保护的数（题干里本来就有的数除外）。

    有核验值（现场备课的数值 / 式子答案）就只保护它们和式子里的数：答案那句话常带着算式
    （"(-3)^2-(-(-3))=9-3=6"），指数、中间结果都不是答案。没有核验值（选择题、题库脚本）就从答案那句话里取数；
    选择题只取正确选项里的数，解析里的其他数是推理过程，全保护会把"当 a=0 时……"这类问题也拦掉。"""
    summary = script.summary
    if not summary.final_values:
        source = summary.final_answer or ""
        finals = script.finals
        if len(finals) == 1 and isinstance(finals[0].accept, ChoiceAnswer):
            keys = finals[0].accept.keys
            source = " ".join(c.text for c in finals[0].awaiting.choices if c.key.lower() in keys)
        return tuple(n for n in _NUMBER.findall(source) if n not in problem.stem)
    candidates: list[str] = []
    for value in summary.final_values:
        candidates.append(value)
        if _PLAIN_NUMBER.fullmatch(normalize_math(value).strip()) is None:
            candidates.extend(_NUMBER.findall(normalize_math(value)))
    return tuple(dict.fromkeys(n for n in candidates if n not in problem.stem))


_NUMBER = re.compile(r"-?\d+(?:\.\d+)?")
_PLAIN_NUMBER = re.compile(r"-?\d+(?:\.\d+)?(?:/\d+(?:\.\d+)?)?")


def asks_for_answer(text: str) -> bool:
    return "答案" in text and any(word in text for word in ("告诉", "直接", "给我"))


def _advances(answer: StudentInput) -> bool:
    """会让讲题往前走的输入：处理前必须先备好课（要提示、我不懂、换个说法不用等）。"""
    if isinstance(answer, HintRequestInput):
        return False
    return not (
        isinstance(answer, CommandInput)
        and answer.command in (TutorCommand.dont_understand, TutorCommand.rephrase)
    )


def _input_text(answer: StudentInput) -> str:
    match answer:
        case TextInput(text=text):
            return text
        case NumberInput(value=value):
            return value
        case ChoiceInput(key=key):
            return key
        case CommandInput(command=command, focus_text=focus):
            return f"{command.value}: {focus}" if focus else command.value
        case HintRequestInput():
            return "请求提示"
    return ""


def lookup(bank: QuestionBank, problem: Problem) -> BankEntry | None:
    entry = bank.by_id(problem.id)
    if entry is None:
        match = bank.search(problem.stem, [o.text for o in problem.options])
        entry = match.entry if match else None
    return entry
