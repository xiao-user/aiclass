"""Live task lifecycle shared by every Agent service.

Persistence, idempotency and commits belong to TaskRuntime / AgentRunner. This layer owns what
sits between a request and the runner: the cache of live tasks (one lock and one stop flag
each), recovery after a restart, erasing a learning scope and retention. It knows nothing about
problems, teaching or protocols.
"""

from __future__ import annotations

import asyncio
import time
from collections.abc import AsyncIterator, Callable
from dataclasses import dataclass, field
from pathlib import Path

from .agent import Agent, AgentRunner, RuntimeEvent
from .definition import AgentDefinition
from .runtime import Harness
from .tasks import TaskRuntime

LIVE_TTL_S = 6 * 3600
MAINTENANCE_INTERVAL_S = 3600


@dataclass
class LiveTask:
    """The in-memory handle of one task. The Agent object holds its domain state."""

    owner: str
    id: str
    agent: Agent
    lock: asyncio.Lock = field(default_factory=asyncio.Lock)
    cancelled: asyncio.Event = field(default_factory=asyncio.Event)
    touched: float = field(default_factory=time.monotonic)

    async def acquire(self, wait_s: float | None = None) -> bool:
        """One run at a time per task. False if another run still holds it after `wait_s`."""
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
        self,
        harness: Harness,
        path: Path,
        *,
        retention_days: float = 30,
        ttl_s: float = LIVE_TTL_S,
    ) -> None:
        self.tasks = TaskRuntime(path, retention_days=retention_days)
        self.runner = AgentRunner(self.tasks, harness)
        self._live: dict[tuple[str, str], LiveTask] = {}
        self._ttl_s = ttl_s
        self._maintained = 0.0
        self._purge_listeners: list[Callable[[list[tuple[str, str]]], None]] = []

    # ------------------------------------------------------------ live tasks

    def get(self, owner: str, task_id: str) -> LiveTask | None:
        self._evict()
        live = self._live.get((owner, task_id))
        if live is not None:
            live.touched = time.monotonic()
        return live

    def create(self, owner: str, task_id: str, agent: Agent) -> LiveTask:
        """Persist the first checkpoint and make the task live."""
        self.tasks.create(owner, task_id, agent.definition, agent.snapshot())
        return self.adopt(owner, task_id, agent)

    def adopt(self, owner: str, task_id: str, agent: Agent) -> LiveTask:
        live = LiveTask(owner, task_id, agent)
        self._live[(owner, task_id)] = live
        return live

    def recover(self, owner: str, task_id: str, definition: AgentDefinition) -> dict | None:
        """Last committed checkpoint of a task this process does not hold yet, if any."""
        return self.runner.recover(owner, task_id, definition)

    def run(self, live: LiveTask, event_id: str, payload: dict) -> AsyncIterator[RuntimeEvent]:
        live.cancelled.clear()
        return self.runner.run(
            live.agent,
            owner=live.owner,
            task_id=live.id,
            event_id=event_id,
            payload=payload,
            cancelled=live.cancelled,
        )

    def cancel(self, owner: str, task_id: str) -> None:
        live = self._live.get((owner, task_id))
        if live is not None:
            live.cancelled.set()

    # ------------------------------------------------------------ erase and retention

    def erase(self, owner: str) -> list[str]:
        """Clear-data request for a learning scope: stop its live tasks, delete every record."""
        for key in [key for key in self._live if key[0] == owner]:
            self._live.pop(key).cancelled.set()
        return self.tasks.erase(owner)

    def on_purge(self, listener: Callable[[list[tuple[str, str]]], None]) -> None:
        """Agent services delete whatever they keep beside a task (caches, files) when it expires."""
        self._purge_listeners.append(listener)

    def maintain(self, *, force: bool = False) -> None:
        """Retention: purge idle tasks, at most once an hour unless forced."""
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
