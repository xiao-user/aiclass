"""讲题服务：会话管理、脚本来源、流式输出（docs/tech/ai-gateway.md §5）。

- 新会话按题目与作答证据选择教学动作；旧会话保持既有脚本顺序
- 同一个会话一次只处理一轮（锁）
- 每一轮开始前记下检查点，turn_completed 之前被打断就回滚（ai-protocol.md 4.8）
- 需要模型协助的输入交给 tutor.respond；模型不可用或出错时用脚本里的固定回复
"""

from __future__ import annotations

import asyncio
import hashlib
import json
import logging
import time
import uuid
from collections.abc import AsyncIterator, Callable
from contextlib import aclosing
from dataclasses import asdict, dataclass, field, replace
from datetime import datetime
from typing import Any, Literal

from ..bank import BankEntry, QuestionBank, Reference
from ..config import Settings
from ..education.guards import AnswerLeakGuard, GuardContext, KeywordModeration
from ..harness import Harness, Trace
from ..harness.agent import AgentRunner
from ..harness.blocks import BlockClosed, BlockOpened, BlockText
from ..harness.guards import run_output_guards
from ..harness.models.base import Tier
from ..harness.progress import RunActivity, publish
from ..harness.tasks import TaskConflict, TaskRuntime
from ..ops.context import client_label
from ..ops.learning_identity import learning_owner, task_owner
from ..protocol.base import FeedbackTone, Grade, TutorCommand, TutorPhase
from ..protocol.blocks import block_text
from ..protocol.problem import Problem
from ..protocol.tutor import (
    AwaitingInput,
    BlockCompleted,
    BlockDelta,
    BlockStarted,
    ChoiceInput,
    CommandInput,
    ConversationMessage,
    ErrorEvent,
    HintRequestInput,
    NumberInput,
    RestoreSessionRequest,
    StartSessionRequest,
    StatusEvent,
    StudentInput,
    TextInput,
    TurnCompleted,
    TurnStarted,
    TutorContext,
    TutorEvent,
)
from .agent import TUTOR_AGENT, TutorAgent
from .answers import AnyAnswer, TextAnswer
from .blocks import TUTOR_CODEC
from .checkpoint import script_json
from .context import TeachingContext
from .engine import Assist, TurnPlan, TutorEngine
from .focus import TutorFocus
from .hint_policy import HintPolicy
from .judging import JUDGE_SKILL, JudgeInput, Judgment
from .memory import bank_knowledge, relevant_history
from .planning import PlanService, PreparedPlan
from .script import ScriptStep, TutorScript, offline_script, opening_intro, understand_step
from .skills import RESPOND_SKILL, TEACHING_RESPONSE_SKILL, RespondInput, _step, plan_to_script
from .teaching import (
    MAX_DECISIONS,
    MAX_QUESTIONS,
    REVIEW_QUESTION_SKILL,
    TEACHING_SKILL,
    QuestionReviewInput,
    TeachingEvidence,
    TeachingInput,
    guard_teaching_message,
)

log = logging.getLogger(__name__)

PLAN_TIMEOUT_S = 90.0
_EVENT_TYPES = {
    cls.event: cls
    for cls in (
        TurnStarted,
        BlockStarted,
        BlockDelta,
        BlockCompleted,
        TurnCompleted,
        StatusEvent,
        ErrorEvent,
    )
}


@dataclass
class TutorSession:
    id: str
    problem: Problem
    context: TutorContext
    engine: TutorEngine
    source: Literal["bank", "generated", "offline"]
    # 备课任务由 PlanService 持有、可能被几个会话共用：会话结束时不取消它
    plan_task: asyncio.Future[PreparedPlan] | None = None
    # 题库里的标准答案（只有标准答案、没有教研脚本的题）：备课结果要和它一致
    reference: Reference | None = None
    planned: bool = True
    pending: tuple[str, Callable[[], None]] | None = None
    lock: asyncio.Lock = field(default_factory=asyncio.Lock)
    cancelled: asyncio.Event = field(default_factory=asyncio.Event)
    touched: float = field(default_factory=time.monotonic)
    conversation: list[ConversationMessage] = field(default_factory=list)
    pending_input: StudentInput | None = None
    pending_judgment: dict[str, Any] | None = None
    conversation_focus_id: str | None = None
    pending_input_focus_id: str | None = None
    input_count: int = 0
    owner: str = field(default_factory=task_owner)
    memory_kps: list[str] = field(default_factory=list)
    memory_eligible: bool = False

    def discard_pending(self) -> None:
        """上一轮没有完整发出：回到它开始前的状态。"""
        if self.pending is not None:
            _, rollback = self.pending
            self.pending = None
            rollback()
        self.pending_input = None
        self.pending_judgment = None
        self.pending_input_focus_id = None


class SessionStore:
    """活跃会话缓存；持久检查点由 TaskRuntime 保存。"""

    def __init__(self, ttl_s: float = 6 * 3600) -> None:
        self._sessions: dict[tuple[str, str], TutorSession] = {}
        self._ttl_s = ttl_s

    def get(self, session_id: str, owner: str | None = None) -> TutorSession | None:
        self._evict()
        session = self._sessions.get((owner or task_owner(), session_id))
        if session is not None:
            session.touched = time.monotonic()
        return session

    def put(self, session: TutorSession) -> None:
        self._sessions[(session.owner, session.id)] = session

    def pop(self, session_id: str) -> TutorSession | None:
        return self._sessions.pop((task_owner(), session_id), None)

    def drop_owner(self, owner: str) -> list[TutorSession]:
        keys = [key for key in self._sessions if key[0] == owner]
        return [self._sessions.pop(key) for key in keys]

    def _evict(self) -> None:
        now = time.monotonic()
        for key in [k for k, s in self._sessions.items() if now - s.touched > self._ttl_s]:
            del self._sessions[key]


class TutorService:
    def __init__(
        self,
        *,
        harness: Harness,
        bank: QuestionBank,
        plans: PlanService,
        settings: Settings,
        now: Callable[[], datetime] = datetime.now,
    ) -> None:
        self._harness = harness
        self._bank = bank
        self.plans = plans
        self._settings = settings
        self._now = now
        self._moderation = KeywordModeration()
        self.sessions = SessionStore()
        self.tasks = TaskRuntime(
            settings.data_dir / "harness.sqlite3", retention_days=settings.task_retention_days
        )
        self.runner = AgentRunner(self.tasks, harness)
        self._maintained = 0.0
        self._maintain()
        # 只留恢复所需的已提交判题；与任务保持相同保留期（没有对应任务的旧文件按修改时间过期）。
        directory = settings.data_dir / "tutor_judgments"
        cutoff = time.time() - settings.task_retention_days * 86400
        if directory.is_dir():
            for path in directory.glob("*.json"):
                try:
                    if path.stat().st_mtime < cutoff:
                        path.unlink()
                except OSError:
                    log.warning("could not expire judgment %s", path.name)

    # ------------------------------------------------------------ 对外接口

    def forget(self, owner: str) -> None:
        """清除学习数据：停止该学习作用域进行中的会话，删除它的全部任务、回放记录和判题缓存。"""
        for session in self.sessions.drop_owner(owner):
            session.cancelled.set()
        for task_id in self.tasks.erase(owner):
            self._judgment_file(owner, task_id).unlink(missing_ok=True)

    def _maintain(self) -> None:
        """保留期：每小时最多清理一次过期任务及其判题缓存。"""
        now = time.monotonic()
        if self._maintained and now - self._maintained < 3600:
            return
        self._maintained = now
        try:
            for owner, task_id in self.tasks.purge():
                self._judgment_file(owner, task_id).unlink(missing_ok=True)
        except OSError:
            log.warning("could not purge expired tutor tasks", exc_info=True)

    async def start(self, request: StartSessionRequest) -> AsyncIterator[TutorEvent]:
        self._maintain()
        if self._blocked(request.problem.stem):
            yield ErrorEvent(code="content_blocked", message="这个问题我帮不了你，我们回到学习上吧")
            return
        session = self._get_session(request.session_id)
        if session is None:
            session = self._create(request.session_id, request.problem, request.context)
            self.tasks.create(session.owner, session.id, TUTOR_AGENT, self._snapshot(session))
            self.sessions.put(session)
        async with session.lock:
            session.cancelled.clear()
            async with aclosing(
                self._run_turn(
                    session,
                    "start",
                    request.to_wire(),
                    lambda: self._start_turn(session),
                )
            ) as events:
                async for event in events:
                    yield event

    async def send(
        self, session_id: str, student_input: StudentInput, event_id: str | None = None
    ) -> AsyncIterator[TutorEvent]:
        session = self._get_session(session_id)
        if session is None:
            yield ErrorEvent(code="session_not_found", message="会话不存在或已过期")
            return
        try:
            await asyncio.wait_for(session.lock.acquire(), timeout=10)
        except TimeoutError:
            yield ErrorEvent(code="busy", message="上一轮还没结束", retryable=True)
            return
        try:
            session.cancelled.clear()
            session.discard_pending()
            async with aclosing(
                self._run_turn(
                    session,
                    "input:" + (event_id or uuid.uuid4().hex),
                    student_input.to_wire(),
                    lambda: self._send_turn(session, student_input),
                )
            ) as events:
                async for event in events:
                    yield event
        finally:
            session.lock.release()

    async def _send_turn(
        self, session: TutorSession, student_input: StudentInput
    ) -> AsyncIterator[TutorEvent]:
        engine = session.engine
        if isinstance(student_input, TextInput) and self._blocked(student_input.text):
            plan = engine.plan_message(
                [_feedback("我们把注意力放回题目上吧。说说你对这一步的想法？")]
            )
            async for event in self._stream_scripted(session, plan):
                yield event
            return
        if not session.planned and _advances(student_input):
            async for event in self._await_plan(session):
                yield event
        if session.cancelled.is_set():
            return
        rollback = engine.checkpoint()
        session.pending_input_focus_id = self._focus(session).id
        judgment = None
        if engine.needs_judgment(student_input):
            judgment = await self._judge(session, student_input)
        if session.cancelled.is_set():
            return
        if session.context.teaching_policy_version:
            self._observe(session, student_input, judgment)
        plan = engine.plan(student_input, judgment)
        if self._should_decide(session, student_input):
            plan = await self._adaptive_plan(session, plan, trigger=student_input.to_wire())
        if session.cancelled.is_set():
            return
        session.pending = (plan.turn_id, rollback)
        session.pending_input = student_input
        stream = (
            self._stream_assisted(session, plan)
            if plan.assist and self._harness.available(Tier.light)
            else self._stream_scripted(session, plan)
        )
        async for event in stream:
            yield event

    async def _run_turn(self, session: TutorSession, event_id: str, payload: dict, produce):
        agent = TutorAgent(self, session, produce)
        try:
            async with aclosing(
                self.runner.run(
                    agent,
                    owner=session.owner,
                    task_id=session.id,
                    event_id=event_id,
                    payload=payload,
                    cancelled=session.cancelled,
                )
            ) as source:
                async for event in source:
                    if event.kind == "activity":
                        yield _activity_status(RunActivity.model_validate(event.payload))
                    else:
                        item = event.payload
                        yield _EVENT_TYPES[item["event"]].model_validate(item)
        except TaskConflict:
            yield ErrorEvent(code="event_conflict", message="这次回答的记录有冲突，请重新发送。")
        except Exception:
            log.exception("tutor execution failed for %s", session.id)
            yield ErrorEvent(
                code="execution_failed", message="这次回复未能保存，请重试。", retryable=True
            )

    def _snapshot(self, session: TutorSession) -> dict:
        return {
            "problem": session.problem.to_wire(),
            "context": TutorContext.model_validate(session.context.to_wire()).to_wire(),
            "memory_kps": session.memory_kps,
            "memory_eligible": session.memory_eligible,
            "learning_memory": (
                session.context.learning_history
                if isinstance(session.context, TeachingContext)
                else []
            ),
            "source": session.source,
            "planned": session.planned,
            "reference": asdict(session.reference) if session.reference else None,
            "script": script_json(session.engine.script),
            "engine": session.engine.export_state(),
            "conversation": [m.to_wire() for m in session.conversation],
            "input_count": session.input_count,
            "conversation_focus_id": session.conversation_focus_id,
        }

    def _apply_snapshot(self, session: TutorSession, data: dict) -> None:
        session.memory_kps = list(data.get("memory_kps", []))
        session.memory_eligible = bool(data.get("memory_eligible", False))
        history = (
            data.get("learning_memory", []) if self.tasks.memory_enabled(session.owner) else []
        )
        session.context = TeachingContext.attach(
            TutorContext.model_validate(data["context"]), history
        )
        session.engine.script = TutorScript.from_json(data["script"])
        session.engine.restore_state(data["engine"])
        session.planned = data["planned"]
        session.conversation = [ConversationMessage.model_validate(m) for m in data["conversation"]]
        session.input_count = data["input_count"]
        session.conversation_focus_id = data.get("conversation_focus_id")
        session.pending = None
        session.pending_input = None
        session.pending_judgment = None
        session.pending_input_focus_id = None

    def _get_session(self, session_id: str) -> TutorSession | None:
        # Legacy tasks retain their original auth scope and never enter shared memory.
        owners = [task_owner()]
        if learning_owner.get() is not None:
            owners.append(client_label.get())
        data = None
        for owner in owners:
            cached = self.sessions.get(session_id, owner)
            if cached is not None:
                return cached
            data = self.runner.recover(owner, session_id, TUTOR_AGENT)
            if data is not None:
                break
        if data is None:
            return None
        problem = Problem.model_validate(data["problem"])
        context = TutorContext.model_validate(data["context"])
        engine = TutorEngine(
            session_id=session_id,
            problem=problem,
            script=TutorScript.from_json(data["script"]),
            policy=HintPolicy(context.hint_strictness),
            now=self._now,
            assist_available=self._harness.available(Tier.light),
        )
        session = TutorSession(
            session_id,
            problem,
            context,
            engine,
            data["source"],
            owner=owner,
            reference=Reference(**data["reference"]) if data["reference"] else None,
        )
        self._apply_snapshot(session, data)
        self.sessions.put(session)
        return session

    async def cancel(self, session_id: str) -> None:
        session = self._get_session(session_id)
        if session is not None:
            session.cancelled.set()
            session.discard_pending()

    async def restore(self, session_id: str, request: RestoreSessionRequest) -> None:
        """网关没有这个会话时，按历史输入重建（ai-protocol.md 4.8）。"""
        if self._get_session(session_id) is not None:
            return
        if request.context.teaching_policy_version and request.history:
            raise ValueError("自适应带练的服务端检查点不存在，请重新开始讲题；原对话仍保留。")
        session = self._create(
            session_id,
            request.problem,
            request.context,
            background=False,
            record_memory=not bool(request.history),
        )
        if not session.planned:
            await self._merge_plan(session)
        session.engine.plan_start()
        for item in request.history:
            input_focus = self._focus(session).id
            judgment = (
                await self._judge(session, item) if session.engine.needs_judgment(item) else None
            )
            plan = session.engine.plan(item, judgment)
            session.input_count += 1
            self._remember(session, item, plan.blocks, input_focus_id=input_focus)
            session.pending_judgment = None
        if request.conversation:
            session.conversation = list(request.conversation)
        self.tasks.create(session.owner, session.id, TUTOR_AGENT, self._snapshot(session))
        self.sessions.put(session)

    # ------------------------------------------------------------ 会话与脚本

    def _lookup(self, problem: Problem) -> BankEntry | None:
        entry = self._bank.by_id(problem.id)
        if entry is None:
            match = self._bank.search(problem.stem, [o.text for o in problem.options])
            entry = match.entry if match else None
        return entry

    def _create(
        self,
        session_id: str,
        problem: Problem,
        context: TutorContext,
        *,
        background: bool = True,
        record_memory: bool = True,
    ) -> TutorSession:
        entry = self._lookup(problem)
        reference: Reference | None = None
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
            elif self._harness.available(Tier.reasoning):
                # 题库里只有标准答案：脚本现场备课，答案必须和标准答案一致（ai-gateway.md 5.2）
                script, source, reference = _opening_script(), "generated", entry.reference
            else:
                script, source = offline_script(), "offline"
        elif self._harness.available(Tier.reasoning):
            script, source = _opening_script(), "generated"
        else:
            script, source = offline_script(), "offline"

        if context.teaching_policy_version and source == "bank":
            script = _whole_problem_verification(script)
        if context.teaching_policy_version and source == "offline":
            script = _unavailable_script()
        engine = TutorEngine(
            session_id=session_id,
            problem=problem,
            script=script,
            policy=HintPolicy(context.hint_strictness),
            now=self._now,
            assist_available=self._harness.available(Tier.light),
        )
        session = TutorSession(
            session_id,
            problem,
            TeachingContext.attach(
                context, relevant_history(self.tasks, task_owner(), problem, self._bank)
            ),
            engine,
            source,
            reference=reference,
            memory_kps=bank_knowledge(problem, self._bank),
            memory_eligible=record_memory and learning_owner.get() is not None,
        )
        if source == "generated":
            session.planned = False
            if background:
                session.plan_task = self.plans.ensure(
                    problem, context.grade.value, reference, session_id, context
                )
        log.info("tutor session %s: source=%s", session_id, source)
        return session

    def prepare(self, problem: Problem, grade: Grade, context: TutorContext | None = None) -> bool:
        """预热备课：学生还没点"开始讲题"，先把课备好。题库脚本题、没有模型时用不着，返回 False。"""
        if self._blocked(problem.stem) or not self._harness.available(Tier.reasoning):
            return False
        entry = self._lookup(problem)
        if entry is not None and entry.script is not None:
            return False
        self.plans.prepare(problem, grade.value, entry.reference if entry else None, context)
        return True

    async def _await_plan(self, session: TutorSession) -> AsyncIterator[TutorEvent]:
        task = session.plan_task
        if task is not None and not task.done():
            waiting = RunActivity(
                id=f"prepare:{session.id}", skill="tutor.plan", operation="prepare"
            )
            yield _activity_status(waiting)

            async def relay():
                async for event in self.plans.progress(task):
                    publish(event)

            watcher = asyncio.create_task(relay())
            try:
                await self._merge_plan(session)
            finally:
                if not task.done() or session.cancelled.is_set():
                    watcher.cancel()
                await asyncio.gather(watcher, return_exceptions=True)
            if not session.cancelled.is_set():
                yield _activity_status(waiting.model_copy(update={"state": "completed"}))
        else:
            await self._merge_plan(session)

    async def _merge_plan(self, session: TutorSession) -> None:
        script: TutorScript | None = None
        cancelled = None
        try:
            if session.plan_task is None:
                session.plan_task = self.plans.ensure(
                    session.problem,
                    session.context.grade.value,
                    session.reference,
                    session.id,
                    TutorContext.model_validate(session.context.to_wire()),
                )
            cancelled = asyncio.create_task(session.cancelled.wait())
            done, _ = await asyncio.wait(
                (session.plan_task, cancelled),
                timeout=PLAN_TIMEOUT_S,
                return_when=asyncio.FIRST_COMPLETED,
            )
            if cancelled in done or session.cancelled.is_set():
                return
            if session.plan_task not in done:
                raise TimeoutError("lesson preparation timed out")
            prepared = session.plan_task.result()
            script = replace(
                plan_to_script(prepared.plan, session.problem), uncertain=prepared.uncertain
            )
        except Exception as error:
            log.warning("plan failed for %s: %r", session.id, error)
        finally:
            if cancelled is not None:
                cancelled.cancel()
                await asyncio.gather(cancelled, return_exceptions=True)
        if script is None:
            # 备课失败：读懂题意之后直接收尾
            script = TutorScript(
                can_solve=False,
                intro=[],
                steps=[],
                summary=replace(
                    offline_script().summary,
                    extra=[
                        _feedback(
                            "这道题的分步讲解暂时没准备好，我们先练到这里。可以稍后再试，或者问问老师。"
                        )
                    ],
                ),
            )
        if session.context.teaching_policy_version:
            session.engine.script = script if script.steps else _unavailable_script()
        else:
            session.engine.extend(script)
        session.planned = True

    # ------------------------------------------------------------ 流式输出

    async def _stream_scripted(
        self, session: TutorSession, plan: TurnPlan
    ) -> AsyncIterator[TutorEvent]:
        yield TurnStarted(turn_id=plan.turn_id, phase=plan.phase, status=plan.status)
        for block in plan.blocks:
            async for event in self._stream_block(
                plan.turn_id, block, immediate=bool(session.context.teaching_policy_version)
            ):
                if session.cancelled.is_set():
                    return
                yield event
        if self._commit(session, plan):
            yield _turn_completed(plan)

    async def _stream_block(
        self, turn_id: str, block: Any, *, immediate: bool = False
    ) -> AsyncIterator[TutorEvent]:
        text = block_text(block)
        if text is None:
            yield BlockCompleted(turn_id=turn_id, block=block)
            return
        yield BlockStarted(
            turn_id=turn_id,
            block_id=block.id,
            block_type=block.type,
            level=getattr(block, "level", None),
            tone=getattr(block, "tone", None),
        )
        size = max(1, len(text) if immediate else self._settings.typing_chars_per_tick)
        tick = 0 if immediate else self._settings.typing_tick_ms / 1000
        for i in range(0, len(text), size):
            if tick:
                await asyncio.sleep(tick)
            yield BlockDelta(turn_id=turn_id, block_id=block.id, delta=text[i : i + size])
        yield BlockCompleted(turn_id=turn_id, block=block)

    async def _stream_assisted(
        self, session: TutorSession, plan: TurnPlan
    ) -> AsyncIterator[TutorEvent]:
        assert plan.assist is not None
        yield TurnStarted(turn_id=plan.turn_id, phase=plan.phase, status=plan.status)
        scaffold = plan.assist.kind == "scaffold"
        teaching = plan.assist.kind == "teach"
        if scaffold:
            for block in plan.blocks:
                async for event in self._stream_block(
                    plan.turn_id, block, immediate=bool(session.context.teaching_policy_version)
                ):
                    if session.cancelled.is_set():
                        return
                    yield event
        engine = session.engine
        focus = self._focus(session)
        step = focus.step
        question = next((b["markdown"] for b in step.ask if b.get("type") == "question"), "")
        current_input = session.pending_input or session.context.initial_attempt
        data = RespondInput(
            situation=plan.assist.kind,
            problem_stem=focus.stem,
            step_question=question,
            step_hints=tuple(step.hints[:1]),
            awaiting=step.awaiting,
            student_text=(current_input.model_dump_json() if current_input else "学生暂未作答")
            if teaching
            else plan.assist.student_text,
            has_figure=bool(focus.problem.figures),
            context=session.context,
            conversation=focus.conversation,
            focus_id=focus.id,
            objective=focus.objective,
            figures=self.plans.figure_data(focus.problem),
            teaching_brief=plan.assist.student_text if teaching else "",
        )
        guard = GuardContext(protected=engine.protected_answers(), public_text=focus.stem)
        produced = False
        completed_blocks = []
        opened: dict[str, BlockOpened] = {}
        ignored: set[str] = set()
        try:
            async for event in self._harness.stream_blocks(
                TEACHING_RESPONSE_SKILL if teaching else RESPOND_SKILL,
                data,
                id_prefix=f"{plan.turn_id}-m",
                guard_context=guard,
                codec=TUTOR_CODEC,
                trace=Trace(
                    "tutor.explain" if teaching else "tutor.respond", session_id=session.id
                ),
            ):
                if session.cancelled.is_set():
                    return
                if isinstance(event, BlockOpened):
                    if teaching and event.block_type not in ("text", "feedback"):
                        ignored.add(event.block_id)
                        continue
                    opened[event.block_id] = event
                elif isinstance(event, BlockText):
                    if event.block_id in ignored:
                        continue
                    start = opened.pop(event.block_id, None)
                    if start is not None:
                        yield _block_started(plan.turn_id, start)
                    yield BlockDelta(
                        turn_id=plan.turn_id, block_id=event.block_id, delta=event.text
                    )
                elif isinstance(event, BlockClosed):
                    if event.block_id in ignored:
                        continue
                    produced = True
                    completed_blocks.append(event.block)
                    yield BlockCompleted(turn_id=plan.turn_id, block=event.block)
        except Exception as error:
            log.warning("tutor.respond failed for %s: %r", session.id, error)
        if not produced and not scaffold:
            for block in plan.blocks:
                async for event in self._stream_block(
                    plan.turn_id, block, immediate=bool(session.context.teaching_policy_version)
                ):
                    yield event
        if teaching and produced:
            questions = [block for block in plan.blocks if block.type == "question"]
            for block in questions:
                async for event in self._stream_block(plan.turn_id, block, immediate=True):
                    if session.cancelled.is_set():
                        return
                    yield event
            completed_blocks.extend(questions)
        remembered = [*plan.blocks, *completed_blocks] if scaffold else completed_blocks
        if self._commit(session, plan, remembered if produced or scaffold else plan.blocks):
            yield _turn_completed(plan)

    def _commit(
        self, session: TutorSession, plan: TurnPlan, blocks: list[Any] | None = None
    ) -> bool:
        """发出 turn_completed，这一轮才生效。"""
        if session.cancelled.is_set():
            return False
        if session.pending is not None and session.pending[0] == plan.turn_id:
            session.pending = None
        self._remember(
            session,
            session.pending_input,
            blocks if blocks is not None else plan.blocks,
            input_focus_id=session.pending_input_focus_id,
        )
        if session.pending_input is not None:
            if session.pending_judgment is not None:
                self._save_judgment(session)
            session.input_count += 1
        session.pending_input = None
        session.pending_judgment = None
        session.pending_input_focus_id = None
        return True

    def _focus(self, session: TutorSession) -> TutorFocus:
        engine = session.engine
        kind = "variant" if engine.in_variant else "original"
        focus_id = f"{kind}:{engine.active_problem.id}"
        # Legacy original conversations remain valid. Ambiguous old variant history does not.
        same = session.conversation_focus_id == focus_id or (
            session.conversation_focus_id is None and kind == "original"
        )
        return TutorFocus(
            kind, engine.active_problem, engine.step, tuple(session.conversation) if same else ()
        )

    def _remember(
        self,
        session: TutorSession,
        input: StudentInput | None,
        blocks: list[Any],
        *,
        input_focus_id: str | None = None,
    ) -> None:
        focus = self._focus(session)
        switched = session.conversation_focus_id != focus.id
        if switched and focus.kind == "variant":
            session.conversation = [
                ConversationMessage(
                    role="tutor",
                    content=(
                        focus.stem
                        + "\n"
                        + "\n".join(str(b.get("markdown", "")) for b in focus.step.ask)
                    )[:1200],
                )
            ]
        session.conversation_focus_id = focus.id
        if input is not None and (input_focus_id is None or input_focus_id == focus.id):
            text = getattr(input, "text", getattr(input, "value", getattr(input, "key", "")))
            if isinstance(input, CommandInput):
                text = input.command.value
            if isinstance(input, HintRequestInput):
                text = "请求提示"
            session.conversation.append(ConversationMessage(role="student", content=text[:1200]))
        # On a transition the previous answer/feedback belongs to the old task.
        if not switched or focus.kind != "variant" or input_focus_id == focus.id:
            text = "\n".join(block_text(b) or "" for b in blocks).strip()
            if text:
                session.conversation.append(ConversationMessage(role="tutor", content=text[:1200]))
        session.conversation = session.conversation[-12:]

    def _judgment_file(self, owner: str, task_id: str):
        return (
            self._settings.data_dir
            / "tutor_judgments"
            / (hashlib.sha256(f"{owner}/{task_id}".encode()).hexdigest() + ".json")
        )

    def _judgment_path(self, session: TutorSession):
        return self._judgment_file(session.owner, session.id)

    async def _judge(self, session: TutorSession, input: StudentInput) -> Judgment:
        focus = self._focus(session)
        step = focus.step
        question = focus.question
        expected = (
            step.accept.accepted
            if isinstance(step.accept, TextAnswer)
            else step.accept.protected_values()
        )
        identity = {
            "question": question,
            "input": input.to_wire(),
            "context": TutorContext.model_validate(session.context.to_wire()).to_wire(),
            "problem": focus.problem.to_wire(),
            "focus_id": focus.id,
            "step_id": step.id,
            "expected": list(expected),
        }
        try:
            saved = json.loads(self._judgment_path(session).read_text("utf-8"))
            entry = saved.get(str(session.input_count), {})
            if entry.get("identity") == identity:
                return Judgment.model_validate(entry["judgment"])
        except (OSError, ValueError, KeyError):
            pass
        if not self._harness.available(Tier.light):
            result = Judgment(
                verdict="uncertain",
                confidence=0,
                feedback="这一步的文字回答暂时无法确认，请稍后重试，或用选项和数字继续作答。",
            )
            session.pending_judgment = {"identity": identity, "judgment": result.model_dump()}
            return result
        text = input.text if isinstance(input, TextInput) else getattr(input, "value", "")
        try:
            result = await self._run_judgment(
                session,
                JudgeInput(
                    focus.stem,
                    question,
                    text,
                    expected,
                    TutorContext.model_validate(session.context.to_wire()),
                    focus.conversation,
                    figures=self.plans.figure_data(focus.problem),
                    has_figure=bool(focus.problem.figures),
                    focus_id=focus.id,
                    objective=focus.objective,
                ),
            )
            if session.cancelled.is_set():
                return result
            guarded = run_output_guards(
                result.feedback,
                (KeywordModeration(), AnswerLeakGuard()),
                GuardContext(protected=session.engine.protected_answers(), public_text=focus.stem),
            )
            result = result.model_copy(update={"feedback": guarded.text})
            session.pending_judgment = {"identity": identity, "judgment": result.model_dump()}
            return result
        except Exception as error:
            log.warning("tutor.judge failed for %s: %r", session.id, error)
            result = Judgment(
                verdict="uncertain",
                confidence=0,
                feedback="暂时没能确认这一步的回答，请稍后重试；你的进度保留着。",
            )
            session.pending_judgment = {"identity": identity, "judgment": result.model_dump()}
            return result

    async def _start_turn(self, session: TutorSession) -> AsyncIterator[TutorEvent]:
        if session.context.teaching_policy_version:
            if not session.planned:
                async for event in self._await_plan(session):
                    yield event
            if session.cancelled.is_set():
                return
            self._entry_evidence(session)
            fallback = self._entry_resource(session)
            session.engine.select_resource(fallback)
            plan = session.engine.selected_plan()
            if session.engine.script.can_solve and not session.engine.script.uncertain:
                plan = await self._adaptive_plan(session, plan, trigger={"type": "start"})
        else:
            plan = session.engine.plan_start()
        if not session.cancelled.is_set():
            stream = (
                self._stream_assisted(session, plan)
                if plan.assist
                else self._stream_scripted(session, plan)
            )
            async for event in stream:
                yield event

    def _entry_evidence(self, session: TutorSession) -> None:
        engine = session.engine
        attempt = session.context.initial_attempt
        if engine.teaching.evidence:
            return
        hints = max(session.context.practice_hints_used, attempt.hints_used if attempt else 0)
        if attempt is None:
            engine.record_entry_attempt(incorrect=False, hints_used=hints)
            return
        input = (
            ChoiceInput(key=attempt.value)
            if attempt.kind == "choice"
            else NumberInput(value=attempt.value)
            if attempt.kind == "number"
            else TextInput(text=attempt.value)
        )
        final = engine.script.steps[-1]
        evaluable = (
            engine.script.can_solve
            and not engine.script.uncertain
            and not isinstance(final.accept, AnyAnswer | TextAnswer)
            and final.accept.can_evaluate(input)
        )
        verdict = (
            ("correct" if final.accept.matches(input) else "incorrect")
            if evaluable
            else "uncertain"
        )
        engine.teaching.add(
            TeachingEvidence(
                id="practice-entry",
                resource_id="original",
                focus_id=f"original:{session.problem.id}",
                question=session.problem.stem,
                input=input.to_wire(),
                verdict=verdict,
                assisted=hints > 0,
                submitted=attempt.reported_correct is not None,
            )
        )
        # 入口作答只作诊断证据，不能直接完成；已有帮助不能被忘记。
        engine.record_entry_attempt(
            incorrect=verdict == "incorrect" and attempt.reported_correct is not None,
            hints_used=hints,
        )

    def _entry_resource(self, session: TutorSession):
        engine = session.engine
        if engine.teaching.evidence:
            entry = engine.teaching.evidence[-1]
            if entry.verdict == "correct":
                return engine.script.steps[-1]
            from ..protocol.tutor import STUDENT_INPUT

            input = STUDENT_INPUT.validate_python(entry.input)
            for step in engine.script.steps:
                if any(m.match.matches(input) for m in step.mistakes):
                    return step
        return next(
            (step for step in engine.script.steps if step.phase.value != "understand"),
            engine.script.steps[0],
        )

    def _observe(self, session: TutorSession, input: StudentInput, judgment: Judgment | None):
        engine = session.engine
        engine.remember_resource()
        if not isinstance(input, ChoiceInput | NumberInput | TextInput):
            return
        step = engine.step
        if judgment is not None:
            verdict = judgment.verdict if judgment.confidence >= 0.7 else "uncertain"
        elif engine.needs_judgment(input) or not step.accept.can_evaluate(input):
            verdict = "uncertain"
        else:
            verdict = "correct" if step.accept.matches(input) else "incorrect"
        engine.teaching.add(
            TeachingEvidence(
                id=f"answer:{session.input_count + 1}",
                resource_id=step.id,
                question=self._focus(session).question,
                focus_id=self._focus(session).id,
                input=input.to_wire(),
                verdict=verdict,
                assisted=engine.current_assisted,
            )
        )

    def _should_decide(self, session: TutorSession, input: StudentInput) -> bool:
        engine = session.engine
        if (
            not session.context.teaching_policy_version
            or engine.completed
            or engine.in_variant
            or not engine.script.can_solve
            or engine.script.uncertain
        ):
            return False
        if isinstance(input, HintRequestInput):
            return False
        if isinstance(input, CommandInput):
            return input.command in (TutorCommand.rephrase, TutorCommand.dont_understand)
        from .engine import _asks_for_answer

        return not _asks_for_answer(getattr(input, "text", getattr(input, "value", "")))

    async def _adaptive_plan(
        self, session: TutorSession, fallback: TurnPlan, *, trigger: dict
    ) -> TurnPlan:
        engine = session.engine
        state = engine.teaching
        data = TeachingInput(
            session.problem,
            engine.script,
            engine.step.id,
            session.context,
            tuple(state.evidence),
            tuple(session.conversation),
            MAX_QUESTIONS - state.generated,
            json.dumps(trigger, ensure_ascii=False),
        )
        source, reason = "fallback", "教学模型不可用或预算已达上限"
        proposal = None
        try:
            if self._harness.available(Tier.light) and state.calls < MAX_DECISIONS:
                state.calls += 1
                proposal = await self._bounded_skill(session, TEACHING_SKILL, data)
                known = {e.id for e in state.evidence}
                if not set(proposal.evidence_ids) <= known or (known and not proposal.evidence_ids):
                    raise ValueError("decision must cite actual evidence")
                resource = next(
                    (s for s in engine.script.steps if s.id == proposal.resource_id), None
                )
                if proposal.question is not None:
                    if state.generated >= MAX_QUESTIONS:
                        raise ValueError("question budget exhausted")
                    if not self._harness.available(Tier.verify):
                        raise ValueError("independent review unavailable")
                    reviewed = await self._bounded_skill(
                        session, REVIEW_QUESTION_SKILL, QuestionReviewInput(data, proposal)
                    )
                    if not reviewed.approved:
                        raise ValueError("question review rejected: " + reviewed.reason)
                    q = proposal.question
                    resource = _step(
                        f"adaptive-{state.generated + 1}",
                        TutorPhase(q.phase),
                        q.question,
                        q.answer,
                        q.hints,
                        q.mistakes,
                        q.on_correct,
                    )
                if resource is None:
                    raise ValueError("resource is outside current lesson")
                protected = engine.protected_answers()
                from ..education.guards import ProtectedAnswer

                protected.append(
                    ProtectedAnswer("selected-resource", resource.accept.protected_values())
                )
                if proposal.question is not None:
                    protected.append(
                        ProtectedAnswer("new-question", resource.accept.protected_values())
                    )
                    question_text = "\n".join(b.get("markdown", "") for b in resource.ask)
                    checked = run_output_guards(
                        question_text,
                        (KeywordModeration(), AnswerLeakGuard()),
                        GuardContext(protected=protected, public_text=session.problem.stem),
                    )
                    if checked.text != question_text:
                        raise ValueError("new question failed output guards")
                message = guard_teaching_message(
                    proposal.message,
                    GuardContext(protected=protected, public_text=session.problem.stem),
                )
                if session.cancelled.is_set():
                    return fallback
                engine.select_resource(
                    resource, assisted=proposal.method in ("explain", "prerequisite")
                )
                if proposal.question is not None:
                    state.generated += 1
                source, reason = "model", proposal.reason
                public_summary = guard_teaching_message(
                    proposal.public_summary,
                    GuardContext(protected=protected, public_text=session.problem.stem),
                )
                if public_summary:
                    publish(
                        RunActivity(
                            id=f"{fallback.turn_id}:approach",
                            skill="tutor.decide",
                            operation="prepare",
                            state="completed",
                            summary=public_summary,
                        )
                    )
                plan = engine.selected_plan(message, turn_id=fallback.turn_id)
                plan = replace(plan, assist=Assist("teach", message))
            else:
                plan = fallback
        except Exception as error:
            log.warning("tutor.decide fallback for %s: %r", session.id, error)
            reason, plan = str(error)[:400], fallback
        state.decisions = [
            *state.decisions,
            {
                "source": source,
                "reason": reason,
                "resource_id": engine.step.id,
                "proposal": proposal.model_dump(mode="json") if proposal is not None else None,
            },
        ][-32:]
        return plan

    async def _bounded_skill(self, session: TutorSession, skill, data):
        task = asyncio.create_task(
            self._harness.run(skill, data, trace=Trace(skill.name, session_id=session.id))
        )
        cancelled = asyncio.create_task(session.cancelled.wait())
        try:
            done, _ = await asyncio.wait(
                (task, cancelled), timeout=20, return_when=asyncio.FIRST_COMPLETED
            )
            if cancelled in done or task not in done:
                raise TimeoutError("teaching decision interrupted or timed out")
            return task.result()
        finally:
            for pending in (task, cancelled):
                if not pending.done():
                    pending.cancel()
            await asyncio.gather(task, cancelled, return_exceptions=True)

    async def _run_judgment(self, session: TutorSession, data: JudgeInput) -> Judgment:
        task = asyncio.create_task(
            self._harness.run(JUDGE_SKILL, data, trace=Trace("tutor.judge", session_id=session.id))
        )
        cancelled = asyncio.create_task(session.cancelled.wait())
        try:
            done, _ = await asyncio.wait(
                (task, cancelled), timeout=15, return_when=asyncio.FIRST_COMPLETED
            )
            if cancelled in done:
                return Judgment(verdict="uncertain", confidence=0)
            if task not in done:
                raise TimeoutError("semantic judgment timed out")
            return task.result()
        finally:
            for pending in (task, cancelled):
                if not pending.done():
                    pending.cancel()
            await asyncio.gather(task, cancelled, return_exceptions=True)

    def _save_judgment(self, session: TutorSession) -> None:
        path = self._judgment_path(session)
        try:
            entries = json.loads(path.read_text("utf-8")) if path.exists() else {}
            entries[str(session.input_count)] = session.pending_judgment
            path.parent.mkdir(parents=True, exist_ok=True)
            temp = path.with_suffix(".tmp")
            temp.write_text(json.dumps(entries, ensure_ascii=False), "utf-8")
            temp.replace(path)
        except (OSError, ValueError) as error:
            log.warning("could not persist tutor judgment: %r", error)

    def _blocked(self, text: str) -> bool:
        return self._moderation.check(text, GuardContext()).action == "block"


def _activity_status(event: RunActivity) -> StatusEvent:
    # Backwards-compatible text describes the actual skill, never model chain-of-thought.
    labels = {
        "tutor.plan": "准备这道题的讲解",
        "tutor.solve": "独立核对题目",
        "tutor.judge": "核对你的回答",
        "tutor.decide": "选择适合当前作答的讲法",
        "tutor.review_question": "核验接下来的问题",
        "tutor.respond": "组织讲解",
        "tutor.explain": "生成针对当前作答的讲解",
    }
    return StatusEvent(
        turn_id="pending",
        text=event.summary or labels.get(event.skill, "处理当前学习任务"),
        activity=event,
    )


def _opening_script() -> TutorScript:
    """现场备课的题：先开场、问"读懂题意"，脚本的其余部分备好后接上（ai-gateway.md 5.3）。"""
    return TutorScript(
        intro=opening_intro(), steps=[understand_step()], summary=offline_script().summary
    )


def _advances(student_input: StudentInput) -> bool:
    """会让讲题往前推进的输入：处理前必须先备好课。"""
    if isinstance(student_input, HintRequestInput):
        return False
    return not (
        isinstance(student_input, CommandInput)
        and student_input.command in (TutorCommand.dont_understand, TutorCommand.rephrase)
    )


def _feedback(markdown: str) -> dict[str, Any]:
    return {"type": "feedback", "tone": FeedbackTone.neutral.value, "markdown": markdown}


def _block_started(turn_id: str, opened: BlockOpened) -> BlockStarted:
    level = opened.attrs.get("level")
    tone = opened.attrs.get("tone")
    return BlockStarted(
        turn_id=turn_id,
        block_id=opened.block_id,
        block_type=opened.block_type,
        level=int(level)
        if level and level.isdigit()
        else (1 if opened.block_type == "hint" else None),
        tone=(
            FeedbackTone(tone)
            if tone in FeedbackTone.__members__
            else (FeedbackTone.neutral if opened.block_type == "feedback" else None)
        ),
    )


def _turn_completed(plan: TurnPlan) -> TurnCompleted:
    return TurnCompleted(
        turn_id=plan.turn_id,
        phase=plan.phase,
        awaiting=plan.awaiting,
        hint=plan.hint,
        outcome=plan.outcome,
    )


def _whole_problem_verification(script: TutorScript) -> TutorScript:
    """多小问题不能只凭最后一个数宣称整题解出。"""
    if sum(step.phase == TutorPhase.answer for step in script.steps) <= 1:
        return script
    final = ScriptStep(
        id="verify-original",
        phase=TutorPhase.answer,
        ask=[{"type": "question", "markdown": "请完整写出这道题各小问的答案，我来一起核对。"}],
        awaiting=AwaitingInput(kind="text"),
        accept=TextAnswer((script.summary.final_answer or "",)),
        hints=["按小问整理你的结果，并检查是否回答了题目里的全部要求。"],
    )
    return replace(script, steps=[*script.steps, final])


def _unavailable_script() -> TutorScript:
    base = offline_script()
    return replace(
        base,
        summary=replace(base.summary, title="本次讲题", points=[]),
        steps=[
            ScriptStep(
                id="unavailable",
                phase=TutorPhase.understand,
                ask=[
                    _feedback(
                        "这道题的针对性讲解暂时无法准备，请稍后重试；也可以先记下你卡住的地方。"
                    )
                ],
                awaiting=AwaitingInput(kind="text"),
                accept=AnyAnswer(),
                on_correct=[
                    _feedback("这道题的讲解暂时未准备好，本次不记录为答对。可以稍后重新开始讲题。")
                ],
            )
        ],
    )
