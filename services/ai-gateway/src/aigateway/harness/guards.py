"""Injectable output policy contracts, independent of learning strategies."""

from __future__ import annotations

from collections.abc import Sequence
from dataclasses import dataclass
from typing import Literal, Protocol


@dataclass(frozen=True)
class GuardResult:
    action: Literal["allow", "rewrite", "block"]
    text: str
    guard: str = ""
    reason: str = ""

    @staticmethod
    def allow(text: str) -> GuardResult:
        return GuardResult("allow", text)


@dataclass
class GuardContext:
    """Domain policies may extend this context."""


class OutputGuard(Protocol):
    name: str

    def check(self, sentence: str, ctx: GuardContext) -> GuardResult: ...


class InputGuard(Protocol):
    name: str

    def check(self, text: str, ctx: GuardContext) -> GuardResult: ...


def run_output_guards(
    sentence: str, guards: Sequence[OutputGuard], ctx: GuardContext
) -> GuardResult:
    current = sentence
    rewritten: GuardResult | None = None
    for guard in guards:
        result = guard.check(current, ctx)
        if result.action == "block":
            return result
        if result.action == "rewrite":
            current = result.text
            rewritten = result
    return rewritten if rewritten else GuardResult.allow(current)
