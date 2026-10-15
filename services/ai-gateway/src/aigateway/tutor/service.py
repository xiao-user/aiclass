"""讲题服务：会话管理、脚本来源、流式输出（docs/tech/ai-gateway.md §5）。

- 题库题用教研脚本；其他题先问"读懂题意"，同时后台备课；没有模型时用离线脚本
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
from collections.abc import AsyncIterator, Callable
from dataclasses import dataclass, field, replace
from datetime import datetime
from typing import Any, Literal

from ..bank import BankEntry, QuestionBank, Reference
from ..config import Settings
from ..harness import GuardContext, Harness, KeywordModeration, Trace
from ..harness.blocks import BlockClosed, BlockOpened, BlockText
from ..harness.guards import AnswerLeakGuard, run_output_guards
from ..harness.models.base import Tier
from ..protocol.base import FeedbackTone, Grade, TutorCommand
from ..protocol.blocks import block_text
from ..protocol.problem import Problem
from ..protocol.tutor import (
    BlockCompleted,
    BlockDelta,
    BlockStarted,
    CommandInput,
    ConversationMessage,
    ErrorEvent,
    HintRequestInput,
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
from .answers import TextAnswer
from .engine import TurnPlan, TutorEngine
from .hint_policy import HintPolicy
from .judging import JUDGE_SKILL, JudgeInput, Judgment
from .planning import PlanService, PreparedPlan
from .script import TutorScript, offline_script, opening_intro, understand_step
from .skills import RESPOND_SKILL, RespondInput, plan_to_script

log = logging.getLogger(__name__)

PLAN_TIMEOUT_S = 90.0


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
    input_count: int = 0

    def discard_pending(self) -> None:
        """上一轮没有完整发出：回到它开始前的状态。"""
        if self.pending is not None:
            _, rollback = self.pending
            self.pending = None
            rollback()
        self.pending_input = None
        self.pending_judgment = None


class SessionStore:
    """开发环境的内存存储；正式环境换成 Redis，接口不变（ai-gateway.md 5.7）。"""

    def __init__(self, ttl_s: float = 6 * 3600) -> None:
        self._sessions: dict[str, TutorSession] = {}
        self._ttl_s = ttl_s

    def get(self, session_id: str) -> TutorSession | None:
        self._evict()
        session = self._sessions.get(session_id)
        if session is not None:
            session.touched = time.monotonic()
        return session

    def put(self, session: TutorSession) -> None:
        self._sessions[session.id] = session

    def pop(self, session_id: str) -> TutorSession | None:
        return self._sessions.pop(session_id, None)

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
        # 只留恢复所需的已提交判题；与备课缓存保持相同保留期。
        directory = settings.data_dir / "tutor_judgments"
        cutoff = time.time() - settings.plan_cache_days * 86400
        if directory.is_dir():
            for path in directory.glob("*.json"):
                try:
                    if path.stat().st_mtime < cutoff:
                        path.unlink()
                except OSError:
                    log.warning("could not expire judgment %s", path.name)

    # ------------------------------------------------------------ 对外接口

    async def start(self, request: StartSessionRequest) -> AsyncIterator[TutorEvent]:
        if self._blocked(request.problem.stem):
            yield ErrorEvent(code="content_blocked", message="这个问题我帮不了你，我们回到学习上吧")
            return
        self.sessions.pop(request.session_id)
        session = self._create(request.session_id, request.problem, request.context)
        self.sessions.put(session)
        async with session.lock:
            async for event in self._stream_scripted(session, session.engine.plan_start()):
                yield event

    async def send(self, session_id: str, student_input: StudentInput) -> AsyncIterator[TutorEvent]:
        session = self.sessions.get(session_id)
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
            rollback = engine.checkpoint()
            judgment = None
            if engine.needs_judgment(student_input):
                yield StatusEvent(turn_id="pending", text="正在检查你的想法…")
                judgment = await self._judge(session, student_input)
            if session.cancelled.is_set():
                return
            plan = engine.plan(student_input, judgment)
            session.pending = (plan.turn_id, rollback)
            session.pending_input = student_input
            stream = (
                self._stream_assisted(session, plan)
                if plan.assist and self._harness.available(Tier.light)
                else self._stream_scripted(session, plan)
            )
            async for event in stream:
                yield event
        finally:
            session.lock.release()

    async def cancel(self, session_id: str) -> None:
        session = self.sessions.get(session_id)
        if session is not None:
            session.cancelled.set()
            session.discard_pending()

    async def restore(self, session_id: str, request: RestoreSessionRequest) -> None:
        """网关没有这个会话时，按历史输入重建（ai-protocol.md 4.8）。"""
        if self.sessions.get(session_id) is not None:
            return
        session = self._create(session_id, request.problem, request.context, background=False)
        if not session.planned:
            await self._merge_plan(session)
        session.engine.plan_start()
        for item in request.history:
            judgment = (
                await self._judge(session, item) if session.engine.needs_judgment(item) else None
            )
            plan = session.engine.plan(item, judgment)
            session.input_count += 1
            self._remember(session, item, plan.blocks)
            session.pending_judgment = None
        if request.conversation:
            session.conversation = list(request.conversation)
        self.sessions.put(session)

    # ------------------------------------------------------------ 会话与脚本

    def _lookup(self, problem: Problem) -> BankEntry | None:
        entry = self._bank.by_id(problem.id)
        if entry is None:
            match = self._bank.search(problem.stem, [o.text for o in problem.options])
            entry = match.entry if match else None
        return entry

    def _create(
        self, session_id: str, problem: Problem, context: TutorContext, *, background: bool = True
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

        engine = TutorEngine(
            session_id=session_id,
            problem=problem,
            script=script,
            policy=HintPolicy(context.hint_strictness),
            now=self._now,
            assist_available=self._harness.available(Tier.light),
        )
        session = TutorSession(session_id, problem, context, engine, source, reference=reference)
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
            yield StatusEvent(turn_id="pending", text="正在想怎么一步步讲…")
        await self._merge_plan(session)

    async def _merge_plan(self, session: TutorSession) -> None:
        script: TutorScript | None = None
        try:
            if session.plan_task is None:
                session.plan_task = self.plans.ensure(
                    session.problem,
                    session.context.grade.value,
                    session.reference,
                    session.id,
                    session.context,
                )
            prepared = await asyncio.wait_for(asyncio.shield(session.plan_task), PLAN_TIMEOUT_S)
            script = replace(
                plan_to_script(prepared.plan, session.problem), uncertain=prepared.uncertain
            )
        except Exception as error:
            log.warning("plan failed for %s: %r", session.id, error)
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
        session.engine.extend(script)
        session.planned = True

    # ------------------------------------------------------------ 流式输出

    async def _stream_scripted(
        self, session: TutorSession, plan: TurnPlan
    ) -> AsyncIterator[TutorEvent]:
        yield TurnStarted(turn_id=plan.turn_id, phase=plan.phase, status=plan.status)
        for block in plan.blocks:
            async for event in self._stream_block(plan.turn_id, block):
                if session.cancelled.is_set():
                    return
                yield event
        if self._commit(session, plan):
            yield _turn_completed(plan)

    async def _stream_block(self, turn_id: str, block: Any) -> AsyncIterator[TutorEvent]:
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
        size = max(1, self._settings.typing_chars_per_tick)
        tick = self._settings.typing_tick_ms / 1000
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
        if scaffold:
            for block in plan.blocks:
                async for event in self._stream_block(plan.turn_id, block):
                    if session.cancelled.is_set():
                        return
                    yield event
        engine = session.engine
        step = engine.step
        question = next((b["markdown"] for b in step.ask if b.get("type") == "question"), "")
        data = RespondInput(
            situation=plan.assist.kind,
            problem_stem=session.problem.stem,
            step_question=question,
            step_hints=tuple(step.hints[:1]),
            awaiting=step.awaiting,
            student_text=plan.assist.student_text,
            has_figure=bool(session.problem.figures),
            context=session.context,
            conversation=tuple(session.conversation),
        )
        guard = GuardContext(protected=engine.protected_answers(), public_text=session.problem.stem)
        produced = False
        completed_blocks = []
        opened: dict[str, BlockOpened] = {}
        try:
            async for event in self._harness.stream_blocks(
                RESPOND_SKILL,
                data,
                id_prefix=f"{plan.turn_id}-m",
                guard_context=guard,
                trace=Trace("tutor.respond", session_id=session.id),
            ):
                if session.cancelled.is_set():
                    return
                if isinstance(event, BlockOpened):
                    opened[event.block_id] = event
                elif isinstance(event, BlockText):
                    start = opened.pop(event.block_id, None)
                    if start is not None:
                        yield _block_started(plan.turn_id, start)
                    yield BlockDelta(
                        turn_id=plan.turn_id, block_id=event.block_id, delta=event.text
                    )
                elif isinstance(event, BlockClosed):
                    produced = True
                    completed_blocks.append(event.block)
                    yield BlockCompleted(turn_id=plan.turn_id, block=event.block)
        except Exception as error:
            log.warning("tutor.respond failed for %s: %r", session.id, error)
        if not produced and not scaffold:
            for block in plan.blocks:
                async for event in self._stream_block(plan.turn_id, block):
                    yield event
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
            session, session.pending_input, blocks if blocks is not None else plan.blocks
        )
        if session.pending_input is not None:
            if session.pending_judgment is not None:
                self._save_judgment(session)
            session.input_count += 1
        session.pending_input = None
        session.pending_judgment = None
        return True

    def _remember(
        self, session: TutorSession, input: StudentInput | None, blocks: list[Any]
    ) -> None:
        if input is not None:
            text = getattr(input, "text", getattr(input, "value", getattr(input, "key", "")))
            if isinstance(input, CommandInput):
                text = input.command.value
            if isinstance(input, HintRequestInput):
                text = "请求提示"
            session.conversation.append(ConversationMessage(role="student", content=text[:1200]))
        text = "\n".join(block_text(b) or "" for b in blocks).strip()
        if text:
            session.conversation.append(ConversationMessage(role="tutor", content=text[:1200]))
        session.conversation = session.conversation[-12:]

    def _judgment_path(self, session: TutorSession):
        return (
            self._settings.data_dir
            / "tutor_judgments"
            / (hashlib.sha256(session.id.encode()).hexdigest() + ".json")
        )

    async def _judge(self, session: TutorSession, input: StudentInput) -> Judgment:
        step = session.engine.step
        question = "\n".join(str(b.get("markdown", "")) for b in step.ask)
        identity = {
            "question": question,
            "input": input.to_wire(),
            "context": session.context.to_wire(),
            "problem": session.problem.to_wire(),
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
        expected = step.accept.accepted if isinstance(step.accept, TextAnswer) else ()
        text = input.text if isinstance(input, TextInput) else getattr(input, "value", "")
        try:
            result = await self._run_judgment(
                session,
                JudgeInput(
                    session.problem.stem,
                    question,
                    text,
                    expected,
                    session.context,
                    tuple(session.conversation),
                    figures=self.plans.figure_data(session.problem),
                    has_figure=bool(session.problem.figures),
                ),
            )
            if session.cancelled.is_set():
                return result
            guarded = run_output_guards(
                result.feedback,
                (KeywordModeration(), AnswerLeakGuard()),
                GuardContext(
                    protected=session.engine.protected_answers(), public_text=session.problem.stem
                ),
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
