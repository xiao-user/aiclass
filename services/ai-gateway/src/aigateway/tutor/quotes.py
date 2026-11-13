"""题目里的原话（`mark` 动作，docs/tech/explain-agent.md 第 5 节）：模型照抄的一段话在题干 / 选项里找。

板书讲解讲到一个条件时，左边题目上同步亮出那段原话。模型只说“标哪段话”，位置由这里定：
- 比较时去掉空白、统一全半角（NFKC）、去掉公式两边的 `$`，`\\times`、`^\\circ` 这类写法和 `×`、`°` 看成一样；
- **只认一处**：找不到、出现多次、切断一个数或一个字母词（`8` 不能标到 `80` 里）、落在表格行里，都不算；
- 找到以后返回题目里的原样子串，碰到公式就扩到整个公式（公式渲染里取不到单个字符的位置）。

客户端拿返回的原样子串在自己的题目里找（ai-protocol.md 4.13）。纯函数，不碰模型。
"""

from __future__ import annotations

import re
import unicodedata
from dataclasses import dataclass

from ..protocol.problem import Problem

MAX_QUOTE = 40  # 折叠后的字数上限：标一大段等于没标

# LaTeX 写法 → 比较时当作的符号（模型有时照抄源码，有时写成符号）
_SYMBOLS = {
    "times": "×",
    "div": "÷",
    "cdot": "·",
    "pm": "±",
    "angle": "∠",
    "triangle": "△",
    "pi": "π",
    "leq": "≤",
    "le": "≤",
    "geq": "≥",
    "ge": "≥",
    "neq": "≠",
    "ne": "≠",
    "approx": "≈",
    "circ": "°",
    "degree": "°",
    "parallel": "∥",
    "perp": "⊥",
}
# 只影响排版、不影响内容的命令：比较时去掉
_LAYOUT = frozenset({"left", "right", "displaystyle", "quad", "qquad", "mathrm", "text"})
_DEGREE = re.compile(r"\^\s*(?:\{\s*\\circ\s*\}|\\circ)")
_COMMAND = re.compile(r"[A-Za-z]+")
_OPTION_LABEL = re.compile(r"^\s*[(（]?([A-Ha-h])[)）]?\s*[.．、:：]\s*")


@dataclass(frozen=True)
class QuoteMatch:
    """找到的原话：题目里的原样子串，和它在哪个选项里（None 是题干）。"""

    quote: str
    option: str | None = None


@dataclass(frozen=True)
class _Folded:
    """折叠后的文字，每个字记着它在原文里的范围（左闭右开）。"""

    chars: str
    starts: tuple[int, ...]
    ends: tuple[int, ...]


def fold(text: str) -> _Folded:
    chars: list[str] = []
    starts: list[int] = []
    ends: list[int] = []

    def emit(value: str, start: int, end: int) -> None:
        for ch in value:
            chars.append(ch)
            starts.append(start)
            ends.append(end)

    i, n = 0, len(text)
    while i < n:
        c = text[i]
        if c == "\\":
            nxt = text[i + 1] if i + 1 < n else ""
            if nxt in ("$", "%", "{", "}"):
                if nxt in ("$", "%"):
                    emit(nxt, i, i + 2)
                i += 2
                continue
            found = _COMMAND.match(text, i + 1)
            if found:
                name = found.group(0)
                if name in _SYMBOLS:
                    emit(_SYMBOLS[name], i, found.end())
                elif name not in _LAYOUT:
                    emit("\\" + name, i, found.end())
                i = found.end()
                continue
            i += 2 if nxt else 1  # `\,` `\;` `\ ` 这类间距
            continue
        if c == "^":
            degree = _DEGREE.match(text, i)
            if degree:
                emit("°", i, degree.end())
                i = degree.end()
                continue
        if c in "${}" or c.isspace():
            i += 1
            continue
        for ch in unicodedata.normalize("NFKC", c):
            if not ch.isspace():
                emit(ch, i, i + 1)
        i += 1
    return _Folded("".join(chars), tuple(starts), tuple(ends))


def formula_spans(text: str) -> list[tuple[int, int]]:
    """原文里的公式 `$…$` / `$$…$$`（含两边的 `$`）；没关上的不算。"""
    spans: list[tuple[int, int]] = []
    i, n = 0, len(text)
    while i < n:
        if text[i] == "\\":
            i += 2
            continue
        if text[i] != "$":
            i += 1
            continue
        delimiter = "$$" if text.startswith("$$", i) else "$"
        k = i + len(delimiter)
        while k < n and not text.startswith(delimiter, k):
            k += 2 if text[k] == "\\" else 1
        if k >= n:
            break
        spans.append((i, k + len(delimiter)))
        i = k + len(delimiter)
    return spans


def _is_word(ch: str) -> bool:
    return ch.isascii() and ch.isalnum()


def _splits_token(text: str, start: int, end: int) -> bool:
    """匹配的两头是不是切在一个数或一个字母词的中间（`8` 落在 `80` 里、`0.8` 里的 `8`、`AB` 落在 `ABC` 里）。"""

    def cuts(inside: str, outside: str, beyond: str) -> bool:
        if not inside or not outside:
            return False
        if inside.isdigit() and (outside.isdigit() or (outside == "." and beyond.isdigit())):
            return True
        return inside.isascii() and inside.isalpha() and outside.isascii() and outside.isalpha()

    before = text[start - 1] if start > 0 else ""
    before2 = text[start - 2] if start > 1 else ""
    after = text[end] if end < len(text) else ""
    after2 = text[end + 1] if end + 1 < len(text) else ""
    return cuts(text[start], before, before2) or cuts(text[end - 1], after, after2)


def _in_table(text: str, start: int, end: int, spans: list[tuple[int, int]]) -> bool:
    """落在表格行里（这一行在匹配之前、公式外面有竖线）：客户端把表格排成表，标不上。"""
    line_start = text.rfind("\n", 0, start) + 1
    for i in range(line_start, end):
        if text[i] == "|" and not any(s <= i < e for s, e in spans):
            return True
    return False


def _expand(start: int, end: int, spans: list[tuple[int, int]]) -> tuple[int, int]:
    for s, e in spans:
        if s < end and start < e:
            start, end = min(start, s), max(end, e)
    return start, end


@dataclass(frozen=True)
class _Field:
    option: str | None
    text: str
    folded: _Folded
    spans: tuple[tuple[int, int], ...]


class ProblemQuotes:
    """一道题的题干和选项；`find` 找模型照抄的原话。"""

    def __init__(self, problem: Problem) -> None:
        texts = [(None, problem.stem), *((o.key, o.text) for o in problem.options)]
        self._fields = tuple(
            _Field(key, text, fold(text), tuple(formula_spans(text))) for key, text in texts
        )

    def find(self, quote: str, option: str | None = None) -> QuoteMatch | None:
        needle = fold(quote).chars
        if not needle or len(needle) > MAX_QUOTE:
            return None
        wanted = option.strip().lower() if option and option.strip() else None
        found = self._matches(needle, wanted)
        if not found and wanted is not None:
            found = self._matches(needle, None)  # 选项字母写错了：在整道题里找，照样只认一处
        if not found and wanted is None:
            label = _OPTION_LABEL.match(quote)
            if label and quote[label.end() :].strip():
                return self.find(quote[label.end() :], label.group(1))
        if len(found) != 1:
            return None
        key, start, end = found[0]
        field = next(f for f in self._fields if f.option == key)
        return QuoteMatch(field.text[start:end], key)

    def _matches(self, needle: str, option: str | None) -> list[tuple[str | None, int, int]]:
        out: list[tuple[str | None, int, int]] = []
        for field in self._fields:
            if option is not None and (field.option or "").lower() != option:
                continue
            spans = list(field.spans)
            at = field.folded.chars.find(needle)
            while at >= 0:
                start = field.folded.starts[at]
                end = field.folded.ends[at + len(needle) - 1]
                if not _splits_token(field.text, start, end) and not _in_table(
                    field.text, start, end, spans
                ):
                    hit = (field.option, *_expand(start, end, spans))
                    if hit not in out:
                        out.append(hit)
                at = field.folded.chars.find(needle, at + 1)
        return out
