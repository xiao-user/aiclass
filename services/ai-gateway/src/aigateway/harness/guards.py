"""策略层：模型的每一句输出、学生的每一次输入，都要先过这里（docs/tech/ai-gateway.md 4.5、4.6）。"""

from __future__ import annotations

import logging
import re
from collections.abc import Iterable, Sequence
from dataclasses import dataclass, field
from typing import Literal, Protocol

from .tools.mathtools import normalize_math

log = logging.getLogger(__name__)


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
    """一次运行的策略上下文。protected 中的答案在学生作答前不能出现在输出里。"""

    protected: list[ProtectedAnswer] = field(default_factory=list)
    # 题干里本来就有的数字，出现在输出里不算泄露
    public_text: str = ""


@dataclass(frozen=True)
class ProtectedAnswer:
    label: str  # 例如 "final"、"step:s2"
    values: tuple[str, ...]  # 同一个答案的几种写法，例如 ("120", "120元")


class OutputGuard(Protocol):
    name: str

    def check(self, sentence: str, ctx: GuardContext) -> GuardResult: ...


class InputGuard(Protocol):
    name: str

    def check(self, text: str, ctx: GuardContext) -> GuardResult: ...


# ---------------------------------------------------------------- 防泄露答案

_NUMBER = re.compile(r"-?\d+(?:\.\d+)?(?:/\d+(?:\.\d+)?)?")


def _numbers_in(text: str) -> set[str]:
    return {_canonical_number(m) for m in _NUMBER.findall(normalize_math(text))}


def _canonical_number(raw: str) -> str:
    if "/" in raw:
        return raw
    try:
        value = float(raw)
    except ValueError:
        return raw
    return str(int(value)) if value.is_integer() else f"{value:g}"


def _compact(text: str) -> str:
    return re.sub(r"\s+", "", normalize_math(text)).lower()


class AnswerLeakGuard:
    """受保护的答案出现在输出里时，删掉这一句。

    - 数字答案：输出里出现同一个数（题干中本来就有的数除外）
    - 非数字答案（坐标、式子、文字）：规范化后作为子串出现
    宁可错删一句，也不能泄露答案；命中会记录在追踪里，用于评测。
    """

    name = "answer_leak"
    replacement = "（这一步的结果先不说，你来算算看。）"

    def check(self, sentence: str, ctx: GuardContext) -> GuardResult:
        if not ctx.protected or not sentence.strip():
            return GuardResult.allow(sentence)
        public = _numbers_in(ctx.public_text)
        numbers = _numbers_in(sentence) - public
        compact = _compact(sentence)
        for answer in ctx.protected:
            for value in answer.values:
                value_numbers = _numbers_in(value)
                is_plain_number = _NUMBER.fullmatch(normalize_math(value).strip()) is not None
                if is_plain_number:
                    hit = bool(value_numbers & numbers)
                else:
                    target = _compact(value)
                    hit = len(target) >= 2 and target in compact
                if hit:
                    log.info("answer leak blocked: %s in %r", answer.label, sentence)
                    return GuardResult(
                        "rewrite", self.replacement, self.name, f"leaked {answer.label}"
                    )
        return GuardResult.allow(sentence)


# ---------------------------------------------------------------- 内容审核

# 示意用的最小词表；正式环境接入内容安全服务（ai-protocol.md §1「内容安全」）
_DEFAULT_BLOCKED = ("赌博", "色情", "毒品", "自杀", "暴恐")


class KeywordModeration:
    name = "moderation"

    def __init__(self, blocked: Iterable[str] = _DEFAULT_BLOCKED) -> None:
        self._blocked = tuple(blocked)

    def check(self, text: str, ctx: GuardContext) -> GuardResult:
        for word in self._blocked:
            if word in text:
                return GuardResult("block", "", self.name, f"blocked word {word}")
        return GuardResult.allow(text)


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
