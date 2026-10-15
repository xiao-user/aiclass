"""Scoped, defensive views of committed task context and memory."""

from __future__ import annotations

import asyncio
from copy import deepcopy
from dataclasses import dataclass

from .definition import AgentDefinition


@dataclass(frozen=True)
class ContextValue:
    value: object
    source: str


class TaskContext:
    def __init__(
        self,
        owner: str,
        task_id: str,
        agent: AgentDefinition,
        payload: dict,
        checkpoint: dict,
        *,
        shared_memory_enabled: bool = True,
        stop: asyncio.Event | None = None,
    ):
        self._stop = stop or asyncio.Event()
        self.owner = owner
        self.task_id = task_id
        self.agent_id = agent.id
        self.goal = agent.goal
        self._input = deepcopy(payload)
        self._context = {
            f.name: ContextValue(deepcopy(checkpoint.get(f.name)), f.source)
            for f in agent.context.context
        }
        self._memory = {
            f.name: ContextValue(
                deepcopy(checkpoint.get(f.name)) if not f.shared or shared_memory_enabled else [],
                f.source,
            )
            for f in agent.context.memory
        }

    @property
    def cancelled(self) -> bool:
        """The run was asked to stop. Agents check this between steps; the Runner also
        interrupts whatever the Agent is awaiting, so this is only a cooperative shortcut."""
        return self._stop.is_set()

    @property
    def input(self) -> dict:
        return deepcopy(self._input)

    def context(self, name: str) -> ContextValue:
        return deepcopy(self._context[name])

    def memory(self, name: str) -> ContextValue:
        return deepcopy(self._memory[name])
