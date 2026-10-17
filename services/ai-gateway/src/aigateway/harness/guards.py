"""输出守卫：可注入的策略接口、执行链，以及边生成边按句过守卫的文字过滤器。

守卫本身（防泄露、内容审核……）属于业务（education/）；这里只有接口和执行方式，不认识任何学习规则。
"""

from __future__ import annotations

import re
from collections.abc import Sequence
from dataclasses import dataclass
from typing import Literal, Protocol

# 句末：中文句号、问号、叹号、分号，英文句末标点后跟空白，或换行
_SENTENCE_END = re.compile(r"[。！？；!?;]|\n|[.](?=\s)")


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
    """业务守卫可以扩展它（例如带上受保护的答案）。"""


class OutputGuard(Protocol):
    name: str

    def check(self, sentence: str, ctx: GuardContext) -> GuardResult: ...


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


@dataclass(frozen=True)
class GuardHit:
    label: str
    guard: str
    reason: str


class SentenceFilter:
    """流式文字按句缓冲，每句过守卫后才放出。

    默认：被改写的句子放出改写后的文字，被拦的句子丢掉。`drop_rewrites` 为真时，不是原样通过的
    句子整句丢掉——教学讲解不要“这一步先不说”之类的占位。命中记在 `hits`，放出的句子记在 `released`。"""

    def __init__(
        self,
        guards: Sequence[OutputGuard],
        ctx: GuardContext,
        *,
        label: str = "",
        drop_rewrites: bool = False,
    ) -> None:
        self._guards = guards
        self._ctx = ctx
        self._label = label
        self._drop_rewrites = drop_rewrites
        self._pending = ""
        self.hits: list[GuardHit] = []
        self.released: list[str] = []

    @property
    def text(self) -> str:
        return "".join(self.released).strip()

    def feed(self, text: str, *, final: bool = False) -> list[str]:
        """收一段文字，返回这一段让放行的句子；`final` 为真时，不满一句的尾巴也当作一句。"""
        self._pending += text
        out: list[str] = []
        while True:
            match = _SENTENCE_END.search(self._pending)
            if match is None:
                if not (final and self._pending):
                    return out
                sentence, self._pending = self._pending, ""
            else:
                sentence = self._pending[: match.end()]
                self._pending = self._pending[match.end() :]
            result = run_output_guards(sentence, self._guards, self._ctx)
            if result.action != "allow":
                self.hits.append(GuardHit(self._label, result.guard, result.reason))
            if result.action == "block" or not result.text:
                continue
            if result.action == "rewrite" and self._drop_rewrites:
                continue
            self.released.append(result.text)
            out.append(result.text)


def filter_text(
    text: str, guards: Sequence[OutputGuard], ctx: GuardContext, *, drop_rewrites: bool = True
) -> str:
    """整段文字按句过守卫，返回放行的部分。"""
    sentences = SentenceFilter(guards, ctx, drop_rewrites=drop_rewrites)
    sentences.feed(text, final=True)
    return sentences.text
