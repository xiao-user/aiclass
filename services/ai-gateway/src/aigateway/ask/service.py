"""答疑的接口适配：把请求变成任务事件，把运行事件映射回协议事件（ai-protocol.md 4.12）。

回合怎么跑在 AskAgent 里；缓存、锁、停止、恢复、清除与保留期在通用的 TaskManager 里（和讲题共用一个）。
这里只有：开始 / 输入 / 停止。
"""

from __future__ import annotations

import logging
import uuid
from collections.abc import AsyncIterator, Callable
from contextlib import aclosing

from ..education.guards import KeywordModeration
from ..harness import Harness
from ..harness.manager import LiveTask, TaskManager
from ..harness.progress import RunActivity
from ..harness.tasks import TaskConflict
from ..ops.learning_identity import task_owner
from ..protocol.ask import StartAskRequest
from ..protocol.base import Grade
from ..protocol.problem import Problem
from ..protocol.tutor import ErrorEvent, StudentInput, TutorEvent
from ..tutor.events import EVENT_TYPES, activity_status
from .agent import ASK_AGENT, AskAgent, AskDeps
from .catalog import Catalog

log = logging.getLogger(__name__)


class AskService:
    def __init__(
        self,
        *,
        harness: Harness,
        manager: TaskManager,
        catalog: Catalog,
        kp_counts: Callable[[], dict[str, int]] | None = None,
        prepare: Callable[[Problem, Grade], object] | None = None,
    ) -> None:
        self.manager = manager
        self.deps = AskDeps(
            harness=harness,
            catalog=catalog,
            moderation=KeywordModeration(),
            kp_counts=kp_counts,
            prepare=prepare,
        )
        problems = catalog.problems()
        if problems:
            log.error("ask disabled, catalog problems: %s", problems[:5])
        self.enabled = not problems

    def session(self, session_id: str) -> AskAgent | None:
        """内存里（或检查点里）这个会话的答疑 Agent：测试、评测和运维检查用。"""
        live = self._live(session_id)
        agent = live.agent if live is not None else None
        return agent if isinstance(agent, AskAgent) else None

    async def start(self, request: StartAskRequest) -> AsyncIterator[TutorEvent]:
        self.manager.maintain()
        if not self.enabled:
            yield ErrorEvent(code="upstream_unavailable", message="答疑暂时用不了，稍后再试。")
            return
        selection = request.context.selection
        material = request.question + (
            "\n" + selection.text + "\n" + selection.context_text if selection else ""
        )
        material += "\n" + request.context.material
        material += "\n" + "\n".join(m.content for m in request.context.conversation)
        if self.deps.blocked(material):
            yield ErrorEvent(code="content_blocked", message="这个问题我帮不了你，我们回到学习上吧")
            return
        live = self._live(request.session_id)
        if live is None:
            agent = AskAgent.create(self.deps, request)
            try:
                live = self.manager.create(agent.owner, agent.id, agent)
            except TaskConflict:
                yield ErrorEvent(code="invalid_input", message="会话编号已被占用，请重新开始。")
                return
            except Exception:
                log.exception("could not create ask task %s", agent.id)
                yield ErrorEvent(
                    code="execution_failed", message="会话未能保存，请重试。", retryable=True
                )
                return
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

    def _live(self, session_id: str) -> LiveTask | None:
        """内存里有就用；没有就按最后提交的检查点接管（进程重启之后）。别的 Agent 的任务不算。"""
        owner = task_owner()
        live = self.manager.get(owner, session_id)
        if live is not None:
            return live if isinstance(live.agent, AskAgent) else None
        data = self.manager.recover(owner, session_id, ASK_AGENT)
        if data is None:
            return None
        try:
            agent = AskAgent.from_checkpoint(self.deps, owner, session_id, data)
        except Exception:
            log.exception("unreadable ask checkpoint %s", session_id)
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
            yield ErrorEvent(code="event_conflict", message="这次输入的记录有冲突，请重新发送。")
        except Exception:
            log.exception("ask execution failed for %s", live.id)
            yield ErrorEvent(
                code="execution_failed", message="这次回复未能保存，请重试。", retryable=True
            )
