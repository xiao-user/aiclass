"""带练的接口适配：把请求变成任务事件，把运行事件映射回 TutorEvent（ai-protocol.md §4）。

回合怎么跑在 TutorAgent 里；缓存、锁、停止、恢复、清除与保留期在通用的 TaskManager 里。
这里只有：开始 / 输入 / 停止 / 确认任务还在 / 预热备课 / 清除学习数据。
"""

from __future__ import annotations

import logging
import uuid
from collections.abc import AsyncIterator, Callable
from contextlib import aclosing
from datetime import datetime

from ..bank import QuestionBank
from ..config import Settings
from ..content import SkillPoint
from ..education.guards import KeywordModeration
from ..harness import Harness
from ..harness.manager import LiveTask, TaskManager
from ..harness.models.base import Tier
from ..harness.progress import RunActivity
from ..harness.tasks import TaskConflict
from ..ops.learning_identity import task_owner
from ..protocol.base import Grade
from ..protocol.problem import Problem
from ..protocol.tutor import (
    ErrorEvent,
    StartSessionRequest,
    StudentInput,
    TutorContext,
    TutorEvent,
)
from .agent import TUTOR_AGENT, TutorAgent, TutorDeps, lookup
from .events import EVENT_TYPES, activity_status
from .planning import PlanService

log = logging.getLogger(__name__)


class TutorService:
    def __init__(
        self,
        *,
        harness: Harness,
        manager: TaskManager,
        bank: QuestionBank,
        plans: PlanService,
        settings: Settings,
        skills: tuple[SkillPoint, ...] = (),
        now: Callable[[], datetime] = datetime.now,
    ) -> None:
        self.manager = manager
        self.plans = plans
        self.deps = TutorDeps(
            harness=harness,
            bank=bank,
            plans=plans,
            settings=settings,
            now=now,
            moderation=KeywordModeration(),
            skills=skills,
        )
        manager.maintain(force=True)

    @property
    def bank(self) -> QuestionBank:
        return self.deps.bank

    @bank.setter
    def bank(self, bank: QuestionBank) -> None:
        self.deps.bank = bank

    def session(self, session_id: str) -> TutorAgent | None:
        """内存里（或检查点里）这个会话的带练 Agent：测试、评测和运维检查用。"""
        live = self._live(session_id)
        agent = live.agent if live is not None else None
        return agent if isinstance(agent, TutorAgent) else None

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
            try:
                live = self.manager.create(agent.owner, agent.id, agent)
            except TaskConflict:
                yield ErrorEvent(code="session_not_found", message="会话已删除或不可用")
                return
            except Exception:
                log.exception("could not create tutor task %s", agent.id)
                yield ErrorEvent(
                    code="execution_failed", message="会话未能保存，请重试。", retryable=True
                )
                return
        await live.acquire()
        try:
            payload = request.to_wire()
            if request.mode == "tutor":
                payload.pop("mode", None)
            async with aclosing(self._events(live, "start", payload)) as events:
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
            event = "input:" + (event_id or uuid.uuid4().hex)
            async with aclosing(self._events(live, event, student_input.to_wire())) as events:
                async for item in events:
                    yield item
        finally:
            live.release()

    async def cancel(self, session_id: str) -> None:
        live = self._live(session_id)
        if live is not None:
            live.stop.set()

    def restore(self, session_id: str) -> bool:
        """客户端重新打开会话时确认网关还有它（检查点在 SQLite 里，进程重启也能接管）。
        没有就返回 False：不再按客户端的历史重放重建（ai-protocol.md 4.8）。"""
        return self._live(session_id) is not None

    def prepare(self, problem: Problem, grade: Grade, context: TutorContext | None = None) -> bool:
        """预热备课：学生还没点"开始讲题"，先把课备好。题库脚本题、没有模型时用不着，返回 False。"""
        if self.deps.blocked(problem.stem) or not self.deps.harness.available(Tier.reasoning):
            return False
        entry = lookup(self.deps.bank, problem)
        if entry is not None and entry.script is not None:
            return False
        self.plans.prepare(problem, grade.value, entry.reference if entry else None, context)
        return True

    def _live(self, session_id: str) -> LiveTask | None:
        """内存里有就用；没有就按最后提交的检查点接管（进程重启之后）。"""
        owner = task_owner()
        live = self.manager.get(owner, session_id)
        if live is not None:
            return live if isinstance(live.agent, TutorAgent) else None
        data = self.manager.recover(owner, session_id, TUTOR_AGENT)
        if data is None:
            return None
        try:
            agent = TutorAgent.from_checkpoint(self.deps, owner, session_id, data)
        except Exception:
            log.exception("unreadable tutor checkpoint %s", session_id)
            return None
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
