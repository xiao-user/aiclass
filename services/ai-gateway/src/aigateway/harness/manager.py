"""活跃任务的生命周期，各 Agent 服务共用。

持久化、幂等和提交在 TaskStore / AgentRunner；这一层管请求和 Runner 之间的事：活跃任务缓存
（每个任务一把锁、一个停止标志）、进程重启后从检查点接管、清除一个学习作用域、保留期。
它不认识题目、教学或协议。
"""

from __future__ import annotations

import asyncio
import time
from collections.abc import AsyncIterator, Callable
from dataclasses import dataclass, field
from pathlib import Path

from .agent import Agent, AgentDefinition, AgentRunner, RuntimeEvent
from .tasks import TaskConflict, TaskStore

LIVE_TTL_S = 6 * 3600
MAINTENANCE_INTERVAL_S = 3600


@dataclass
class LiveTask:
    """一个任务在内存里的句柄。领域状态在 Agent 对象上。"""

    owner: str
    id: str
    agent: Agent
    lock: asyncio.Lock = field(default_factory=asyncio.Lock)
    stop: asyncio.Event = field(default_factory=asyncio.Event)
    touched: float = field(default_factory=time.monotonic)

    async def acquire(self, wait_s: float | None = None) -> bool:
        """一个任务同一时间只跑一个运行。等了 `wait_s` 秒还被占着就返回 False。"""
        if wait_s is None:
            await self.lock.acquire()
            return True
        try:
            async with asyncio.timeout(wait_s):
                await self.lock.acquire()
        except TimeoutError:
            return False
        return True

    def release(self) -> None:
        self.lock.release()


class TaskManager:
    def __init__(
        self, path: Path, *, retention_days: float = 30, ttl_s: float = LIVE_TTL_S
    ) -> None:
        self.tasks = TaskStore(path, retention_days=retention_days)
        self.runner = AgentRunner(self.tasks)
        self._live: dict[tuple[str, str], LiveTask] = {}
        self._ttl_s = ttl_s
        self._maintained = 0.0
        self._purge_listeners: list[Callable[[list[tuple[str, str]]], None]] = []

    # ------------------------------------------------------------ 活跃任务

    def get(self, owner: str, task_id: str) -> LiveTask | None:
        self._evict()
        live = self._live.get((owner, task_id))
        if live is not None:
            live.touched = time.monotonic()
        return live

    def create(self, owner: str, task_id: str, agent: Agent) -> LiveTask:
        """保存第一个检查点，任务开始活跃。"""
        self.tasks.create(owner, task_id, agent.definition, agent.snapshot())
        return self.adopt(owner, task_id, agent)

    def adopt(self, owner: str, task_id: str, agent: Agent) -> LiveTask:
        live = LiveTask(owner, task_id, agent)
        self._live[(owner, task_id)] = live
        return live

    def recover(self, owner: str, task_id: str, definition: AgentDefinition) -> dict | None:
        """这个进程还没有接管的任务的最后检查点；没有、或属于旧的 Agent 版本都返回 None。"""
        try:
            checkpoint = self.tasks.load(owner, task_id, definition)
        except TaskConflict:
            return None
        if checkpoint is not None:
            self.tasks.recover(owner, task_id)
        return checkpoint

    def run(self, live: LiveTask, event_id: str, payload: dict) -> AsyncIterator[RuntimeEvent]:
        live.stop.clear()
        return self.runner.run(
            live.agent,
            owner=live.owner,
            task_id=live.id,
            event_id=event_id,
            payload=payload,
            stop=live.stop,
        )

    def cancel(self, owner: str, task_id: str) -> None:
        live = self._live.get((owner, task_id))
        if live is not None:
            live.stop.set()

    # ------------------------------------------------------------ 清除与保留期

    def erase_one(self, owner: str, task_id: str, definition: AgentDefinition) -> None:
        if self.tasks.erase_one(owner, task_id, definition):
            live = self._live.pop((owner, task_id), None)
            if live is not None:
                live.stop.set()
            for listener in self._purge_listeners:
                listener([(owner, task_id)])

    def erase(self, owner: str) -> list[str]:
        """清除学习数据：停下这个作用域进行中的任务，删除它的全部记录。"""
        for key in [key for key in self._live if key[0] == owner]:
            self._live.pop(key).stop.set()
        return self.tasks.erase(owner)

    def on_purge(self, listener: Callable[[list[tuple[str, str]]], None]) -> None:
        """Agent 服务在任务过期时删掉它放在任务旁边的东西（缓存、文件）。"""
        self._purge_listeners.append(listener)

    def maintain(self, *, force: bool = False) -> None:
        """保留期：清理长期没有活动的任务，最多一小时一次（force 时立刻）。"""
        now = time.monotonic()
        if not force and self._maintained and now - self._maintained < MAINTENANCE_INTERVAL_S:
            return
        self._maintained = now
        purged = self.tasks.purge()
        for owner, task_id in purged:
            self._live.pop((owner, task_id), None)
        if purged:
            for listener in self._purge_listeners:
                listener(purged)

    def _evict(self) -> None:
        now = time.monotonic()
        for key in [k for k, t in self._live.items() if now - t.touched > self._ttl_s]:
            del self._live[key]
