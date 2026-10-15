"""Agent contracts. No task-specific strategies or presentation protocols."""

from __future__ import annotations

from collections.abc import Callable
from dataclasses import dataclass, field
from typing import TYPE_CHECKING

from pydantic import BaseModel

if TYPE_CHECKING:
    from .context import TaskContext
    from .memory import MemoryWrite


@dataclass(frozen=True)
class BudgetLimits:
    model_calls: int = 128
    tool_calls: int = 256
    output_tokens: int = 262144
    run_seconds: float = 180

    def __post_init__(self):
        if min(self.model_calls, self.tool_calls, self.output_tokens) < 0 or self.run_seconds <= 0:
            raise ValueError("invalid runtime budget")


@dataclass(frozen=True)
class ContextField:
    name: str
    source: str
    shared: bool = False


@dataclass(frozen=True)
class ContextPolicy:
    context: tuple[ContextField, ...] = ()
    memory: tuple[ContextField, ...] = ()


@dataclass(frozen=True)
class ResultContract:
    schema: type[BaseModel]
    verify: Callable[[BaseModel, dict, bool, TaskContext], bool]
    project: Callable[[BaseModel, dict, bool, TaskContext], tuple[MemoryWrite, ...]] | None = None


@dataclass(frozen=True)
class AgentDefinition:
    id: str
    version: str
    goal: str = ""
    skills: tuple[str, ...] = ()
    tools: tuple[str, ...] = ()
    context: ContextPolicy = field(default_factory=ContextPolicy)
    budget: BudgetLimits = field(default_factory=BudgetLimits)
    result: ResultContract | None = None
    memory_writes: tuple[str, ...] = ()
