"""Execution capabilities and cumulative reservations, inherited by child calls."""

from __future__ import annotations

import time
from contextlib import contextmanager
from contextvars import ContextVar
from dataclasses import dataclass

from .definition import AgentDefinition
from .tasks import RunToken, TaskRuntime


class RuntimePolicyError(Exception):
    pass


class CapabilityDenied(RuntimePolicyError):
    pass


class BudgetExceeded(RuntimePolicyError):
    pass


_scope: ContextVar[ExecutionScope | None] = ContextVar("agent_execution", default=None)


@dataclass
class ExecutionScope:
    agent: AgentDefinition
    tasks: TaskRuntime
    run: RunToken
    deadline: float
    failure: RuntimePolicyError | None = None

    def check(self):
        if self.failure is not None:
            raise self.failure
        if time.monotonic() > self.deadline:
            self.reject(BudgetExceeded("run deadline exceeded"))

    def reject(self, error: RuntimePolicyError):
        self.failure = error
        raise error

    def skill(self, name: str):
        self.check()
        if name not in self.agent.skills:
            self.reject(CapabilityDenied(f"skill not allowed: {name}"))

    def tool(self, name: str):
        self.check()
        if name not in self.agent.tools:
            self.reject(CapabilityDenied(f"tool not allowed: {name}"))
        self.charge(tool_calls=1)

    def charge(self, *, model_calls=0, tool_calls=0, output_tokens=0):
        self.check()
        if not self.tasks.reserve_budget(
            self.run,
            self.agent.budget,
            model_calls=model_calls,
            tool_calls=tool_calls,
            output_tokens=output_tokens,
        ):
            self.reject(BudgetExceeded("task capability budget exhausted"))


def current_execution() -> ExecutionScope | None:
    return _scope.get()


@contextmanager
def execution_scope(scope: ExecutionScope | None):
    token = _scope.set(scope)
    try:
        yield
    finally:
        _scope.reset(token)
