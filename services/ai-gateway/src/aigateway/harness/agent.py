"""Generic Agent execution: actions, streaming, cancellation and verified commits.

Agents own decisions. This module knows no teaching phases, problems or UI blocks.
"""

from __future__ import annotations

import asyncio
import time
from collections.abc import AsyncGenerator, AsyncIterator
from contextlib import aclosing
from copy import deepcopy
from dataclasses import dataclass
from typing import Literal, Protocol

from pydantic import BaseModel

from .context import TaskContext
from .definition import AgentDefinition
from .execution import (
    CapabilityDenied,
    DeadlineExceeded,
    ExecutionScope,
    execution_scope,
)
from .progress import RunActivity, observe_progress
from .runtime import Harness
from .skill import Skill
from .tasks import TaskRuntime


@dataclass(frozen=True)
class Output:
    payload: dict
    durable: bool = False


@dataclass(frozen=True)
class Reserve:
    checkpoint: dict


@dataclass(frozen=True)
class Commit:
    candidate: dict
    checkpoint: dict
    completed: bool = False


@dataclass(frozen=True)
class CallSkill:
    skill: Skill
    data: object


AgentSignal = Output | Reserve | Commit | CallSkill


@dataclass(frozen=True)
class RuntimeEvent:
    kind: Literal["output", "activity", "waiting", "completed"]
    payload: dict

    def record(self) -> dict:
        return {"runtimeEvent": self.kind, "payload": deepcopy(self.payload)}

    @classmethod
    def replay(cls, record: dict) -> RuntimeEvent:
        # Legacy persisted events remain opaque; only adapters know their schema.
        if "runtimeEvent" not in record:
            return cls("output", record)
        return cls(record["runtimeEvent"], record["payload"])


class ResultRejected(Exception):
    pass


class Agent(Protocol):
    definition: AgentDefinition

    def snapshot(self) -> dict: ...
    def restore(self, checkpoint: dict) -> None: ...
    def execute(self, context: TaskContext) -> AsyncGenerator[AgentSignal, BaseModel | None]: ...


class AgentRunner:
    def __init__(self, tasks: TaskRuntime, harness: Harness):
        self.tasks = tasks
        self.harness = harness

    def recover(self, owner: str, task_id: str, definition: AgentDefinition) -> dict | None:
        """Called when rebuilding a task after process loss, never for a live run."""
        checkpoint = self.tasks.load(owner, task_id, definition)
        if checkpoint is not None:
            self.tasks.recover(owner, task_id)
        return checkpoint

    async def run(
        self,
        agent: Agent,
        *,
        owner: str,
        task_id: str,
        event_id: str,
        payload: dict,
        cancelled: asyncio.Event,
    ) -> AsyncIterator[RuntimeEvent]:
        if cancelled.is_set():
            return
        definition = agent.definition
        if not definition.goal or definition.result is None:
            raise ValueError("Agent requires a goal and result contract")
        checkpoint = self.tasks.load(owner, task_id, definition)
        if checkpoint is None:
            raise ValueError("task does not exist")
        run = self.tasks.begin(owner, task_id, event_id, payload)
        if isinstance(run, list):
            for item in run:
                yield RuntimeEvent.replay(item)
            return
        before = deepcopy(checkpoint)
        context = TaskContext(
            owner,
            task_id,
            definition,
            payload,
            checkpoint,
            shared_memory_enabled=self.tasks.memory_enabled(owner),
            stop=cancelled,
        )
        scope = ExecutionScope(
            definition, self.tasks, run, time.monotonic() + definition.budget.run_seconds
        )
        committed = False
        records = []
        try:
            agent.restore(deepcopy(checkpoint))
            async with aclosing(self._observe(agent, context, scope, cancelled)) as source:
                async for signal in source:
                    scope.check()
                    if isinstance(signal, Reserve):
                        self.tasks.reserve(run, signal.checkpoint)
                        before = deepcopy(signal.checkpoint)
                        continue
                    if isinstance(signal, Commit):
                        payload = deepcopy(signal.candidate)
                        checkpoint = deepcopy(signal.checkpoint)
                        candidate = definition.result.schema.model_validate(payload)
                        if not definition.result.verify(
                            candidate, checkpoint, signal.completed, context
                        ):
                            raise ResultRejected("domain result verification failed")
                        facts = (
                            definition.result.project(
                                candidate, checkpoint, signal.completed, context
                            )
                            if definition.result.project is not None
                            else ()
                        )
                        if any(f.namespace not in definition.memory_writes for f in facts):
                            raise ResultRejected("memory namespace not permitted")
                        event = RuntimeEvent(
                            "completed" if signal.completed else "waiting", payload
                        )
                        self.tasks.commit(
                            run,
                            checkpoint,
                            [*records, event.record()],
                            completed=signal.completed,
                            memory=facts,
                        )
                        committed = True
                        yield event
                        return
                    if isinstance(signal, RuntimeEvent):
                        yield signal
                    elif isinstance(signal, Output):
                        event = RuntimeEvent("output", deepcopy(signal.payload))
                        if signal.durable:
                            records.append(event.record())
                        yield event
        finally:
            if not committed:
                try:
                    agent.restore(before)
                finally:
                    self.tasks.interrupt(run)

    async def _observe(
        self, agent: Agent, context: TaskContext, scope: ExecutionScope, cancelled: asyncio.Event
    ):
        queue: asyncio.Queue = asyncio.Queue()

        def progress(event: RunActivity):
            queue.put_nowait((RuntimeEvent("activity", event.model_dump(mode="json")), None))

        async def pump():
            try:
                with execution_scope(scope), observe_progress(progress):
                    async with aclosing(agent.execute(context)) as program:
                        reply = None
                        failure = None
                        while True:
                            try:
                                if failure is not None:
                                    error, failure = failure, None
                                    signal = await program.athrow(error)
                                else:
                                    signal = await program.asend(reply)
                            except StopAsyncIteration:
                                break
                            reply = None
                            scope.check()
                            if isinstance(signal, CallSkill):
                                try:
                                    reply = await self.harness.run(signal.skill, signal.data)
                                except (CapabilityDenied, DeadlineExceeded):
                                    raise
                                except Exception as error:
                                    # Model failures, invalid output and refused budgets go
                                    # back to the Agent, which decides how to continue.
                                    scope.check()
                                    failure = error
                                continue
                            acknowledged = asyncio.get_running_loop().create_future()
                            await queue.put((signal, acknowledged))
                            # Do not advance business state until the consumer resumes.
                            await acknowledged
            except Exception as error:
                await queue.put((error, None))
            finally:
                await queue.put((None, None))

        task = asyncio.create_task(pump())
        stopped = asyncio.create_task(cancelled.wait())
        timer = asyncio.create_task(asyncio.sleep(max(0, scope.deadline - time.monotonic())))
        pending = None
        try:
            while True:
                pending = asyncio.create_task(queue.get())
                done, _ = await asyncio.wait(
                    (pending, stopped, timer), return_when=asyncio.FIRST_COMPLETED
                )
                if stopped in done:
                    return
                if timer in done:
                    scope.reject(DeadlineExceeded("run deadline exceeded"))
                signal, acknowledged = pending.result()
                if signal is None:
                    return
                if isinstance(signal, Exception):
                    raise signal
                yield signal
                if acknowledged is not None and not acknowledged.done():
                    acknowledged.set_result(None)
        finally:
            tasks = [t for t in (task, stopped, timer, pending) if t is not None]
            for item in tasks:
                if not item.done():
                    item.cancel()
            await asyncio.gather(*tasks, return_exceptions=True)
