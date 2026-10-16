"""一对一带练 Agent：持有一个任务的全部教学状态，并自己执行回合。

一个回合是 观察（判作答、记证据）→ 决策（教学策略选下一步）→ 行动（下发内容块）→ 提交。
交付保证——输入幂等、失败回滚、结果门禁、预算——由通用 AgentRunner 负责；
“下一步教什么”由可替换的 TeachingStrategy 负责（strategy.py）。
"""

from __future__ import annotations

import asyncio
import logging
from collections.abc import AsyncIterator, Callable
from contextlib import aclosing
from dataclasses import asdict, dataclass
from datetime import datetime
from typing import Any

from ..bank import BankEntry, QuestionBank, Reference
from ..config import Settings
from ..education.guards import GuardContext, KeywordModeration
from ..harness import Harness
from ..harness.agent import Commit, Output, Reserve
from ..harness.context import TaskContext
from ..harness.definition import AgentDefinition, ContextField, ContextPolicy, ResultContract
from ..harness.models.base import Tier
from ..harness.tasks import TaskRuntime
from ..ops.learning_identity import learning_owner, task_owner
from ..protocol.base import TutorPhase
from ..protocol.blocks import block_text
from ..protocol.problem import Problem
from ..protocol.tutor import (
    STUDENT_INPUT,
    BlockCompleted,
    CommandInput,
    ConversationMessage,
    HintRequestInput,
    StudentInput,
    TextInput,
    TurnCompleted,
    TurnStarted,
    TutorContext,
    TutorEvent,
)
from . import deliver, lesson, observe
from .checkpoint import script_json
from .context import TeachingContext
from .engine import TutorEngine
from .focus import TutorFocus
from .hint_policy import HintPolicy
from .judgments import JudgmentStore
from .memory import NAMESPACE, bank_knowledge, project_result, relevant_history
from .planning import PlanService, PreparedPlan
from .script import TutorScript, feedback_block, offline_script, opening_script
from .strategy import TeachingStrategy, strategy_for

log = logging.getLogger(__name__)


def verify_result(
    result: TurnCompleted, checkpoint: dict, completed: bool, context: TaskContext
) -> bool:
    state = checkpoint["engine"]
    if completed != state["completed"] or completed != (result.phase == TutorPhase.completed):
        return False
    outcome = result.outcome
    if outcome is None:
        # 完成会话的那一轮带结果（引擎只有 _complete 一处完成会话，并总是附上）；
        # 会话已经结束后再收到的输入只回一句"讲完了"，阶段仍是 completed，没有新的结果。
        return True
    if not completed or outcome.solved != state["main_solved"]:
        return False
    if outcome.final_answer != checkpoint["script"]["summary"]["finalAnswer"]:
        return False
    eligible = state["main_solved"] and not checkpoint["script"]["uncertain"]
    if outcome.evidence_eligible != eligible:
        return False
    if (outcome.hints_used, outcome.max_hint_level, outcome.wrong_attempts) != (
        state["hints_used"],
        state["max_hint_level"],
        state["wrong_attempts"],
    ):
        return False
    variant = outcome.variant_outcome
    if variant is None:
        return not state["in_variant"]
    script_variant = checkpoint["script"].get("variant")
    return bool(script_variant) and (
        state["in_variant"]
        and variant.problem.to_wire() == script_variant["problem"]
        and variant.correct == state["variant_answer_correct"]
        and variant.evidence_eligible == (not checkpoint["script"]["uncertain"])
        and (variant.hints_used, variant.max_hint_level, variant.wrong_attempts)
        == (state["variant_hints_used"], state["variant_hint_level"], state["variant_attempts"])
    )


TUTOR_AGENT = AgentDefinition(
    "tutor",
    "1",
    goal="根据当前题目、作答与学情选择教学方法，引导学生作答并验证真实结果。",
    skills=(
        "tutor.judge",
        "tutor.decide",
        "tutor.review_question",
        "tutor.review_question_checked",
        "tutor.hint",
        "tutor.wrapup",
        "tutor.respond",
    ),
    tools=("calc", "solve"),
    context=ContextPolicy(
        context=(
            ContextField("problem", "task-input"),
            ContextField("context", "client-learning-snapshot"),
            ContextField("memory_kps", "validated-bank-association"),
            ContextField("memory_eligible", "server-task-origin"),
        ),
        memory=(
            ContextField("conversation", "committed-conversation"),
            ContextField("learning_memory", "verified-result-history", shared=True),
            ContextField("conversation_focus_id", "committed-task-focus"),
        ),
    ),
    result=ResultContract(TurnCompleted, verify_result, project_result),
    memory_writes=(NAMESPACE,),
)


@dataclass
class TutorDeps:
    """带练 Agent 依赖的服务。同一个对象被所有任务共享，不属于某一个任务。"""

    harness: Harness
    bank: QuestionBank
    plans: PlanService
    tasks: TaskRuntime
    judgments: JudgmentStore
    settings: Settings
    now: Callable[[], datetime]
    moderation: KeywordModeration

    def blocked(self, text: str) -> bool:
        return self.moderation.check(text, GuardContext()).action == "block"


@dataclass
class Turn:
    """一次运行的临时状态，运行结束就丢掉；已提交的状态都在 Agent 上。"""

    ctx: TaskContext | None = None
    input: StudentInput | None = None  # None 表示开场
    # 提交时写进对话记录与输入计数的作答；被拦截的输入不记（None）
    record: StudentInput | None = None
    input_focus_id: str | None = None
    judgment: dict[str, Any] | None = None

    @property
    def cancelled(self) -> bool:
        return self.ctx is not None and self.ctx.cancelled

    @classmethod
    def of(cls, ctx: TaskContext) -> Turn:
        payload = ctx.input
        if "sessionId" in payload:  # StartSessionRequest：开场
            return cls(ctx)
        return cls(ctx, input=STUDENT_INPUT.validate_python(payload))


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
        engine: TutorEngine,
        source: str,
        reference: Reference | None = None,
        memory_kps: list[str] | None = None,
        memory_eligible: bool = False,
    ) -> None:
        self.deps = deps
        self.owner = owner
        self.id = task_id
        self.problem = problem
        self.context = context
        self.engine = engine
        self.source = source
        # 题库里的标准答案（只有标准答案、没有教研脚本的题）：备课结果要和它一致
        self.reference = reference
        self.planned = True
        # 备课任务由 PlanService 持有、可能被几个任务共用：任务结束时不取消它
        self.plan_task: asyncio.Future[PreparedPlan] | None = None
        self.conversation: list[ConversationMessage] = []
        self.conversation_focus_id: str | None = None
        self.input_count = 0
        self.memory_kps = list(memory_kps or [])
        self.memory_eligible = memory_eligible

    @property
    def strategy(self) -> TeachingStrategy:
        return strategy_for(self.context)

    # ------------------------------------------------------------ 创建与检查点

    @classmethod
    def create(
        cls,
        deps: TutorDeps,
        task_id: str,
        problem: Problem,
        context: TutorContext,
        *,
        background: bool = True,
        record_memory: bool = True,
    ) -> TutorAgent:
        """新任务：脚本来自教研题库、现场备课或离线兜底。"""
        entry = lookup(deps.bank, problem)
        reference: Reference | None = None
        available = deps.harness.available
        if entry is not None:
            if not problem.knowledge_point_ids:
                problem = problem.model_copy(
                    update={"knowledge_point_ids": entry.problem.knowledge_point_ids}
                )
            if entry.problem.figures and not problem.figures:
                # 题库里这道题有配图，客户端交来的没带（图片没下载成功之类）：以题库的为准，模型要看图
                problem = problem.model_copy(update={"figures": entry.problem.figures})
            if entry.script is not None:
                script, source = entry.script, "bank"
            elif available(Tier.reasoning):
                # 题库里只有标准答案：脚本现场备课，答案必须和标准答案一致（ai-gateway.md 5.2）
                script, source, reference = opening_script(), "generated", entry.reference
            else:
                script, source = offline_script(), "offline"
        elif available(Tier.reasoning):
            script, source = opening_script(), "generated"
        else:
            script, source = offline_script(), "offline"

        script = strategy_for(context).finalize_script(script, source)
        engine = TutorEngine(
            session_id=task_id,
            problem=problem,
            script=script,
            policy=HintPolicy(context.hint_strictness),
            now=deps.now,
            assist_available=available(Tier.light),
        )
        owner = task_owner()
        agent = cls(
            deps,
            owner=owner,
            task_id=task_id,
            problem=problem,
            context=TeachingContext.attach(
                context, relevant_history(deps.tasks, owner, problem, deps.bank)
            ),
            engine=engine,
            source=source,
            reference=reference,
            memory_kps=bank_knowledge(problem, deps.bank),
            memory_eligible=record_memory and learning_owner.get() is not None,
        )
        if source == "generated":
            agent.planned = False
            if background:
                agent.plan_task = deps.plans.ensure(
                    problem, context.grade.value, reference, task_id, context
                )
        log.info("tutor session %s: source=%s", task_id, source)
        return agent

    @classmethod
    def from_checkpoint(cls, deps: TutorDeps, owner: str, task_id: str, data: dict) -> TutorAgent:
        """进程重启后按最后提交的检查点重建，不重新备课，也不重判已完成的输入。"""
        problem = Problem.model_validate(data["problem"])
        context = TutorContext.model_validate(data["context"])
        engine = TutorEngine(
            session_id=task_id,
            problem=problem,
            script=TutorScript.from_json(data["script"]),
            policy=HintPolicy(context.hint_strictness),
            now=deps.now,
            assist_available=deps.harness.available(Tier.light),
        )
        agent = cls(
            deps,
            owner=owner,
            task_id=task_id,
            problem=problem,
            context=context,
            engine=engine,
            source=data["source"],
            reference=Reference(**data["reference"]) if data["reference"] else None,
        )
        agent.restore(data)
        return agent

    def snapshot(self) -> dict:
        return {
            "problem": self.problem.to_wire(),
            "context": TutorContext.model_validate(self.context.to_wire()).to_wire(),
            "memory_kps": self.memory_kps,
            "memory_eligible": self.memory_eligible,
            "learning_memory": (
                self.context.learning_history if isinstance(self.context, TeachingContext) else []
            ),
            "source": self.source,
            "planned": self.planned,
            "reference": asdict(self.reference) if self.reference else None,
            "script": script_json(self.engine.script),
            "engine": self.engine.export_state(),
            "conversation": [m.to_wire() for m in self.conversation],
            "input_count": self.input_count,
            "conversation_focus_id": self.conversation_focus_id,
        }

    def restore(self, checkpoint: dict) -> None:
        self.memory_kps = list(checkpoint.get("memory_kps", []))
        self.memory_eligible = bool(checkpoint.get("memory_eligible", False))
        history = (
            checkpoint.get("learning_memory", [])
            if self.deps.tasks.memory_enabled(self.owner)
            else []
        )
        self.context = TeachingContext.attach(
            TutorContext.model_validate(checkpoint["context"]), history
        )
        self.engine.script = TutorScript.from_json(checkpoint["script"])
        self.engine.restore_state(checkpoint["engine"])
        self.planned = checkpoint["planned"]
        self.conversation = [
            ConversationMessage.model_validate(m) for m in checkpoint["conversation"]
        ]
        self.input_count = checkpoint["input_count"]
        self.conversation_focus_id = checkpoint.get("conversation_focus_id")

    # ------------------------------------------------------------ 回合

    async def execute(self, ctx: TaskContext):
        # 两个视图都来自该所有者已提交的检查点，从不来自模型输出。
        self.context = TeachingContext.attach(
            TeachingContext.model_validate(ctx.context("context").value),
            ctx.memory("learning_memory").value or [],
        )
        self.conversation = [
            ConversationMessage.model_validate(m) for m in ctx.memory("conversation").value
        ]
        before = self.snapshot()
        turn = Turn.of(ctx)
        async with aclosing(self._turn(turn)) as source:
            async for event in source:
                payload = {"event": event.event, **event.to_wire()}
                if isinstance(event, TurnStarted):
                    # 被打断的回复占用过的轮次号、块号不再复用
                    current = self.engine.export_state()
                    for name in ("turn_counter", "block_counter"):
                        before["engine"][name] = max(before["engine"][name], current[name])
                    yield Reserve(before)
                if isinstance(event, TurnCompleted):
                    yield Commit(payload, self.snapshot(), self.engine.completed)
                else:
                    yield Output(payload, durable=isinstance(event, TurnStarted | BlockCompleted))

    def _turn(self, turn: Turn) -> AsyncIterator[TutorEvent]:
        return self._open(turn) if turn.input is None else self._reply(turn)

    async def _open(self, turn: Turn) -> AsyncIterator[TutorEvent]:
        strategy = self.strategy
        if strategy.awaits_lesson_on_open and not self.planned:
            async for event in lesson.await_lesson(self, turn):
                yield event
        if turn.cancelled:
            return
        plan = await strategy.open(self, turn)
        if turn.cancelled:
            return
        async for event in deliver.deliver(self, turn, plan):
            yield event

    async def _reply(self, turn: Turn) -> AsyncIterator[TutorEvent]:
        engine, student_input = self.engine, turn.input
        assert student_input is not None
        if isinstance(student_input, TextInput) and self.deps.blocked(student_input.text):
            plan = engine.plan_message(
                [feedback_block("我们把注意力放回题目上吧。说说你对这一步的想法？")]
            )
            async for event in deliver.scripted(self, turn, plan):
                yield event
            return
        if not self.planned and lesson.advances(student_input):
            async for event in lesson.await_lesson(self, turn):
                yield event
        if turn.cancelled:
            return
        turn.input_focus_id = self.focus().id
        judgment = (
            await observe.judge(self, turn, student_input)
            if engine.needs_judgment(student_input)
            else None
        )
        if turn.cancelled:
            return
        plan = await self.strategy.after_input(self, turn, judgment)
        if turn.cancelled:
            return
        turn.record = student_input
        async for event in deliver.deliver(self, turn, plan):
            yield event

    def complete(self, turn: Turn, plan, blocks: list[Any] | None = None) -> bool:
        """发出 turn_completed 之前让这一轮生效：对话记录、输入计数、已提交的判定。"""
        if turn.cancelled:
            return False
        self.remember(
            turn.record,
            blocks if blocks is not None else plan.blocks,
            input_focus_id=turn.input_focus_id,
        )
        if turn.record is not None:
            if turn.judgment is not None:
                self.deps.judgments.save(self.owner, self.id, self.input_count, turn.judgment)
            self.input_count += 1
        return True

    # ------------------------------------------------------------ 当前题目与对话

    def focus(self) -> TutorFocus:
        engine = self.engine
        kind = "variant" if engine.in_variant else "original"
        focus_id = f"{kind}:{engine.active_problem.id}"
        # 旧的原题对话仍有效；含混的旧变式对话不沿用
        same = self.conversation_focus_id == focus_id or (
            self.conversation_focus_id is None and kind == "original"
        )
        return TutorFocus(
            kind, engine.active_problem, engine.step, tuple(self.conversation) if same else ()
        )

    def remember(
        self,
        student_input: StudentInput | None,
        blocks: list[Any],
        *,
        input_focus_id: str | None = None,
    ) -> None:
        focus = self.focus()
        switched = self.conversation_focus_id != focus.id
        if switched and focus.kind == "variant":
            self.conversation = [
                ConversationMessage(
                    role="tutor",
                    content=(
                        focus.stem
                        + "\n"
                        + "\n".join(str(b.get("markdown", "")) for b in focus.step.ask)
                    )[:1200],
                )
            ]
        self.conversation_focus_id = focus.id
        if student_input is not None and (input_focus_id is None or input_focus_id == focus.id):
            text = getattr(
                student_input,
                "text",
                getattr(student_input, "value", getattr(student_input, "key", "")),
            )
            if isinstance(student_input, CommandInput):
                text = student_input.command.value
            if isinstance(student_input, HintRequestInput):
                text = "请求提示"
            self.conversation.append(ConversationMessage(role="student", content=text[:1200]))
        # 切换题目时，上一道题的作答和反馈属于旧题
        if not switched or focus.kind != "variant" or input_focus_id == focus.id:
            text = "\n".join(block_text(b) or "" for b in blocks).strip()
            if text:
                self.conversation.append(ConversationMessage(role="tutor", content=text[:1200]))
        self.conversation = self.conversation[-12:]


def lookup(bank: QuestionBank, problem: Problem) -> BankEntry | None:
    entry = bank.by_id(problem.id)
    if entry is None:
        match = bank.search(problem.stem, [o.text for o in problem.options])
        entry = match.entry if match else None
    return entry
