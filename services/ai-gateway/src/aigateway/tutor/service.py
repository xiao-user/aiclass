"""带练的接口适配：把请求变成任务事件，把运行事件映射回 TutorEvent（docs/tech/ai-gateway.md §5）。

回合怎么跑在 TutorAgent 里，缓存、锁、取消、恢复、清除与保留期在通用的 TaskManager 里。
这里只剩：开始 / 输入 / 停止 / 按历史重建 / 预热备课 / 清除学习数据。
"""

from __future__ import annotations

import logging
import uuid
from collections.abc import AsyncIterator, Callable
from contextlib import aclosing
from datetime import datetime

from ..bank import QuestionBank
from ..config import Settings
from ..education.guards import KeywordModeration
from ..harness import Harness
from ..harness.manager import LiveTask, TaskManager
from ..harness.models.base import Tier
from ..harness.progress import RunActivity
from ..harness.tasks import TaskConflict, TaskRuntime
from ..ops.context import client_label
from ..ops.learning_identity import learning_owner, task_owner
from ..protocol.base import Grade
from ..protocol.problem import Problem
from ..protocol.tutor import (
    ErrorEvent,
    RestoreSessionRequest,
    StartSessionRequest,
    StudentInput,
    TutorContext,
    TutorEvent,
)
from . import lesson, observe
from .agent import TUTOR_AGENT, Turn, TutorAgent, TutorDeps, lookup
from .events import EVENT_TYPES, activity_status
from .judgments import JudgmentStore
from .planning import PlanService

log = logging.getLogger(__name__)


class SessionLookup:
    """按会话 ID 取在内存里的带练 Agent（测试与运维检查用）。"""

    def __init__(self, manager: TaskManager) -> None:
        self._manager = manager

    def get(self, session_id: str, owner: str | None = None) -> TutorAgent | None:
        live = self._manager.get(owner or task_owner(), session_id)
        return live.agent if live is not None else None  # type: ignore[return-value]


class TutorService:
    def __init__(
        self,
        *,
        harness: Harness,
        manager: TaskManager,
        bank: QuestionBank,
        plans: PlanService,
        settings: Settings,
        now: Callable[[], datetime] = datetime.now,
    ) -> None:
        self.manager = manager
        self.plans = plans
        self.judgments = JudgmentStore(
            settings.data_dir / "tutor_judgments", settings.task_retention_days
        )
        self.deps = TutorDeps(
            harness=harness,
            bank=bank,
            plans=plans,
            tasks=manager.tasks,
            judgments=self.judgments,
            settings=settings,
            now=now,
            moderation=KeywordModeration(),
        )
        self.sessions = SessionLookup(manager)
        manager.on_purge(self.judgments.delete_many)
        manager.maintain(force=True)

    @property
    def tasks(self) -> TaskRuntime:
        return self.manager.tasks

    @property
    def bank(self) -> QuestionBank:
        return self.deps.bank

    @bank.setter
    def bank(self, bank: QuestionBank) -> None:
        self.deps.bank = bank

    # ------------------------------------------------------------ 对外接口

    async def start(self, request: StartSessionRequest) -> AsyncIterator[TutorEvent]:
        self.manager.maintain()
        if self.deps.blocked(request.problem.stem):
            yield ErrorEvent(code="content_blocked", message="这个问题我帮不了你，我们回到学习上吧")
            return
        live = self._live(request.session_id)
        if live is None:
            agent = TutorAgent.create(
                self.deps, request.session_id, request.problem, request.context
            )
            live = self.manager.create(agent.owner, agent.id, agent)
        await live.acquire()
        try:
            async with aclosing(self._events(live, "start", request.to_wire())) as events:
                async for event in events:
                    yield event
        finally:
            live.release()

    async def send(
        self, session_id: str, student_input: StudentInput, event_id: str | None = None
    ) -> AsyncIterator[TutorEvent]:
        live = self._live(session_id)
        if live is None:
            yield ErrorEvent(code="session_not_found", message="会话不存在或已过期")
            return
        if not await live.acquire(wait_s=10):
            yield ErrorEvent(code="busy", message="上一轮还没结束", retryable=True)
            return
        try:
            async with aclosing(
                self._events(
                    live, "input:" + (event_id or uuid.uuid4().hex), student_input.to_wire()
                )
            ) as events:
                async for event in events:
                    yield event
        finally:
            live.release()

    async def cancel(self, session_id: str) -> None:
        live = self._live(session_id)
        if live is not None:
            live.cancelled.set()

    async def restore(self, session_id: str, request: RestoreSessionRequest) -> None:
        """网关没有这个会话时，按历史输入重建（ai-protocol.md 4.8）。"""
        if self._live(session_id) is not None:
            return
        agent = TutorAgent.create(
            self.deps,
            session_id,
            request.problem,
            request.context,
            background=False,
            record_memory=not bool(request.history),
        )
        if request.history and not agent.strategy.restores_from_history:
            raise ValueError("自适应带练的服务端检查点不存在，请重新开始讲题；原对话仍保留。")
        if not agent.planned:
            await lesson.merge_lesson(agent)
        agent.engine.plan_start()
        for item in request.history:
            input_focus = agent.focus().id
            judgment = (
                await observe.judge(agent, Turn(input=item), item)
                if agent.engine.needs_judgment(item)
                else None
            )
            plan = agent.engine.plan(item, judgment)
            agent.input_count += 1
            agent.remember(item, plan.blocks, input_focus_id=input_focus)
        if request.conversation:
            agent.conversation = list(request.conversation)
        self.manager.create(agent.owner, agent.id, agent)

    def prepare(self, problem: Problem, grade: Grade, context: TutorContext | None = None) -> bool:
        """预热备课：学生还没点"开始讲题"，先把课备好。题库脚本题、没有模型时用不着，返回 False。"""
        if self.deps.blocked(problem.stem) or not self.deps.harness.available(Tier.reasoning):
            return False
        entry = lookup(self.deps.bank, problem)
        if entry is not None and entry.script is not None:
            return False
        self.plans.prepare(problem, grade.value, entry.reference if entry else None, context)
        return True

    def forget(self, owner: str) -> None:
        """清除学习数据：停止该学习作用域进行中的任务，删除它的全部任务、回放记录和判题缓存。"""
        self.judgments.delete_many((owner, task_id) for task_id in self.manager.erase(owner))

    # ------------------------------------------------------------ 内部

    def _live(self, session_id: str) -> LiveTask | None:
        """内存里有就用；没有就按最后提交的检查点接管（进程重启之后）。"""
        # 没有学习凭据时创建的旧任务保持原来的访问范围，不进入共享学习记忆。
        owners = [task_owner()]
        if learning_owner.get() is not None:
            owners.append(client_label.get())
        data = None
        for owner in owners:
            live = self.manager.get(owner, session_id)
            if live is not None:
                return live
            data = self.manager.recover(owner, session_id, TUTOR_AGENT)
            if data is not None:
                break
        if data is None:
            return None
        agent = TutorAgent.from_checkpoint(self.deps, owner, session_id, data)
        return self.manager.adopt(owner, session_id, agent)

    async def _events(
        self, live: LiveTask, event_id: str, payload: dict
    ) -> AsyncIterator[TutorEvent]:
        try:
            async with aclosing(self.manager.run(live, event_id, payload)) as source:
                async for event in source:
                    if event.kind == "activity":
                        yield activity_status(RunActivity.model_validate(event.payload))
                    else:
                        item = event.payload
                        yield EVENT_TYPES[item["event"]].model_validate(item)
        except TaskConflict:
            yield ErrorEvent(code="event_conflict", message="这次回答的记录有冲突，请重新发送。")
        except Exception:
            log.exception("tutor execution failed for %s", live.id)
            yield ErrorEvent(
                code="execution_failed", message="这次回复未能保存，请重试。", retryable=True
            )
