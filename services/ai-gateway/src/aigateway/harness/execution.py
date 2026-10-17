"""一次 Agent 运行的执行范围：技能白名单、期限、按任务累计的预算。

Harness 在每次模型 / 工具调用前查当前范围（contextvar），Agent 不用自己记账，也绕不过去。
- 用了没声明的技能、超过本轮期限：致命，本轮失败并回滚，之后同一轮的任何调用都继续失败
- 预算用尽：只拒绝这一次调用（`BudgetExceeded` 原样抛给调用方），由 Agent 决定怎么降级
"""

from __future__ import annotations

import time
from collections.abc import Iterator
from contextlib import contextmanager
from contextvars import ContextVar
from dataclasses import dataclass
from typing import TYPE_CHECKING

if TYPE_CHECKING:
    from .agent import AgentDefinition
    from .tasks import RunToken, TaskStore


class RuntimePolicyError(Exception):
    pass


class CapabilityDenied(RuntimePolicyError):
    """Fatal: the Agent used a Skill it was never granted."""


class DeadlineExceeded(RuntimePolicyError):
    """Fatal: the run outlived its time limit."""


class BudgetExceeded(RuntimePolicyError):
    """Recoverable: this one call is refused; the Agent decides how to degrade."""


_scope: ContextVar[ExecutionScope | None] = ContextVar("agent_execution", default=None)


@dataclass
class ExecutionScope:
    agent: AgentDefinition
    tasks: TaskStore
    run: RunToken
    deadline: float
    failure: RuntimePolicyError | None = None

    def check(self) -> None:
        if self.failure is not None:
            raise self.failure
        if time.monotonic() > self.deadline:
            self.reject(DeadlineExceeded("run deadline exceeded"))

    def reject(self, error: RuntimePolicyError) -> None:
        # 致命错误记在范围上，Agent 吞掉异常也没用；预算只拒绝这一次
        if not isinstance(error, BudgetExceeded):
            self.failure = error
        raise error

    def skill(self, name: str) -> None:
        self.check()
        if name not in self.agent.skills:
            self.reject(CapabilityDenied(f"skill not allowed: {name}"))

    def charge(self, *, model_calls: int = 0, tool_calls: int = 0, output_tokens: int = 0) -> None:
        self.check()
        if not self.tasks.charge(
            self.run,
            self.agent.budget,
            model_calls=model_calls,
            tool_calls=tool_calls,
            output_tokens=output_tokens,
        ):
            self.reject(BudgetExceeded("task budget exhausted"))


def current_execution() -> ExecutionScope | None:
    return _scope.get()


@contextmanager
def execution_scope(scope: ExecutionScope | None) -> Iterator[None]:
    token = _scope.set(scope)
    try:
        yield
    finally:
        _scope.reset(token)
