"""Observable execution progress; never exposes prompts, tool data or hidden reasoning."""

from __future__ import annotations

import asyncio
import uuid
from collections import deque
from collections.abc import AsyncIterator, Callable, Iterator
from contextlib import contextmanager
from contextvars import ContextVar
from typing import Literal

from pydantic import BaseModel


class RunActivity(BaseModel):
    id: str
    skill: str
    operation: Literal["model", "tool", "validation", "prepare"]
    state: Literal["running", "completed", "failed", "background"] = "running"
    tool: str | None = None
    summary: str | None = None


Observer = Callable[[RunActivity], None]
_observer: ContextVar[Observer | None] = ContextVar("harness_progress", default=None)


@contextmanager
def observe_progress(observer: Observer) -> Iterator[None]:
    token = _observer.set(observer)
    try:
        yield
    finally:
        _observer.reset(token)


def publish(event: RunActivity) -> None:
    observer = _observer.get()
    if observer is not None:
        observer(event)


@contextmanager
def activity(skill: str, operation: str, *, tool: str | None = None) -> Iterator[None]:
    event = RunActivity(id=uuid.uuid4().hex, skill=skill, operation=operation, tool=tool)
    publish(event)
    try:
        yield
    except BaseException:
        publish(event.model_copy(update={"state": "failed"}))
        raise
    else:
        publish(event.model_copy(update={"state": "completed"}))


class ProgressJournal:
    """Bounded shared-task history; unsubscribing never cancels its producer."""

    def __init__(self) -> None:
        self.events: deque[RunActivity] = deque(maxlen=128)
        self._subscribers: set[asyncio.Queue] = set()
        self._closed = False

    def publish(self, event: RunActivity) -> None:
        if self._closed:
            return
        self.events.append(event)
        for queue in self._subscribers:
            if queue.full():
                queue.get_nowait()
            queue.put_nowait(event)

    def close(self) -> None:
        latest = {event.id: event for event in self.events}
        for event in latest.values():
            if event.state == "running":
                self.publish(event.model_copy(update={"state": "background"}))
        self._closed = True
        for queue in self._subscribers:
            if queue.full():
                queue.get_nowait()
            queue.put_nowait(None)

    async def watch(self) -> AsyncIterator[RunActivity]:
        queue: asyncio.Queue = asyncio.Queue(maxsize=128)
        history = list(self.events)
        if not self._closed:
            self._subscribers.add(queue)
        try:
            for event in history:
                yield event
            if not self._closed:
                while (event := await queue.get()) is not None:
                    yield event
        finally:
            self._subscribers.discard(queue)
