"""题库检索：按题号或题干（含选项）找到题库里的同一道题。

识题得到的题干难免有 OCR 的细微差异，所以按"相似度"匹配；但数字、运算符不同就是另一道题
（"计算 3-5" 和 "计算 3+5" 文字相似度高达 0.89），所以两边的"算式签名"（按顺序出现的数字和
运算符）必须完全一致才算命中；签名一致、只有字词不同的题（"甲比乙多 5 本"和"乙比甲多 5 本"相似度
0.895）也是另一道题，所以相似度阈值取 0.93。宁可不命中，让模型现场备课，也不能把别的题的答案和脚本用上。

签名也是索引：先取签名相同的几条，再按文字相似度挑最像的；签名相同的条目很多（例如没有数字的
概念题）时，用字符二元组倒排索引缩小到几十条。题库有几千题时，一次检索不到几毫秒。

带配图的题，文字不足以确定是哪一道（"如图，求∠1 的度数"配上不同的图是不同的题；照片里的图我们
又没法和题库的图比对）：这样的题不参加按文字检索，只能按题号取（客户端已经拿到题库题时）。
参加检索的条件：整个题库里没有第二道文字一样的题，并且文字里有数字（有具体条件，重名的可能小）。
"""

from __future__ import annotations

import re
import unicodedata
from collections import Counter
from collections.abc import Sequence
from dataclasses import dataclass
from difflib import SequenceMatcher
from typing import Protocol

from ..harness.tools.mathtools import normalize_math
from ..protocol.base import Grade, ProblemType
from .entries import BankEntry

_NOISE = re.compile(r"\\[a-zA-Z]+|[\s$\\，。、；：？！,.;:?!（）()【】\[\]{}「」“”\"'_\-—]")
_SIGNATURE = re.compile(r"\d+(?:\.\d+)?|[-+*/^=<>]")
MIN_LENGTH = 8
CANDIDATES = 40


def normalize_stem(stem: str) -> str:
    """去掉空白、标点、LaTeX 命令后再比较，OCR 的细微差异不影响匹配。"""
    return _NOISE.sub("", unicodedata.normalize("NFKC", stem)).lower()


def problem_text(stem: str, options: Sequence[str] = ()) -> str:
    return stem + "\n" + "\n".join(options)


def signature(text: str) -> tuple[str, ...]:
    """按顺序出现的数字和运算符。LaTeX、全角、×÷− 的各种写法先统一（\\frac{1}{2} 与 1/2 同签名）。"""
    unified = unicodedata.normalize("NFKC", normalize_math(text)).replace("–", "-")
    return tuple(_SIGNATURE.findall(unified))


def _has_number(sig: tuple[str, ...]) -> bool:
    return any(token[0].isdigit() for token in sig)


def _bigrams(text: str) -> set[str]:
    return {text[i : i + 2] for i in range(len(text) - 1)}


@dataclass(frozen=True)
class BankMatch:
    entry: BankEntry
    score: float


class QuestionBank(Protocol):
    def __len__(self) -> int: ...

    def by_id(self, problem_id: str) -> BankEntry | None: ...

    def search(self, stem: str, options: Sequence[str] = ()) -> BankMatch | None: ...

    def browse(
        self,
        *,
        grade: Grade | None = None,
        problem_type: ProblemType | None = None,
        figures: bool | None = None,
        query: str = "",
        offset: int = 0,
        limit: int = 30,
    ) -> tuple[int, list[BankEntry]]: ...


class LocalQuestionBank:
    def __init__(self, entries: Sequence[BankEntry], threshold: float = 0.93) -> None:
        self._entries = list(entries)
        self._by_id = {e.problem.id: e for e in self._entries}
        self._threshold = threshold
        self._normalized: list[str] = []
        self._by_signature: dict[tuple[str, ...], list[int]] = {}
        self._postings: dict[str, list[int]] = {}
        texts = [
            problem_text(e.problem.stem, [o.text for o in e.problem.options]) for e in self._entries
        ]
        normalized_texts = [normalize_stem(t) for t in texts]
        repeated = {t for t, n in Counter(normalized_texts).items() if n > 1}
        self.unsearchable = 0
        for index, entry in enumerate(self._entries):
            text, normalized = texts[index], normalized_texts[index]
            self._normalized.append(normalized)
            sig = signature(text)
            if entry.problem.figures and (normalized in repeated or not _has_number(sig)):
                self.unsearchable += 1
                continue
            self._by_signature.setdefault(sig, []).append(index)
            for gram in _bigrams(normalized):
                self._postings.setdefault(gram, []).append(index)

    def __len__(self) -> int:
        return len(self._entries)

    def stats(self) -> dict[str, int]:
        kinds = Counter(e.kind for e in self._entries)
        figures = sum(1 for e in self._entries if e.problem.figures)
        return {
            "total": len(self._entries),
            **kinds,
            "with_figures": figures,
            "figure_problems_not_searchable": self.unsearchable,
        }

    def by_id(self, problem_id: str) -> BankEntry | None:
        return self._by_id.get(problem_id)

    def browse(
        self,
        *,
        grade: Grade | None = None,
        problem_type: ProblemType | None = None,
        figures: bool | None = None,
        query: str = "",
        offset: int = 0,
        limit: int = 30,
    ) -> tuple[int, list[BankEntry]]:
        """按条件翻题库（开发环境的"题库浏览"）：返回符合条件的总数和从 offset 起的一页，按题库顺序。
        query 匹配题号或题干（不区分大小写）。"""
        needle = query.strip().lower()
        matched = [
            entry
            for entry in self._entries
            if (grade is None or entry.problem.grade == grade)
            and (problem_type is None or entry.problem.type == problem_type)
            and (figures is None or bool(entry.problem.figures) == figures)
            and (
                not needle
                or needle in entry.problem.id.lower()
                or needle in entry.problem.stem.lower()
            )
        ]
        return len(matched), matched[offset : offset + limit]

    def search(self, stem: str, options: Sequence[str] = ()) -> BankMatch | None:
        text = problem_text(stem, options)
        target = normalize_stem(text)
        if len(target) < MIN_LENGTH:
            return None
        candidates = self._by_signature.get(signature(text), [])
        if len(candidates) > CANDIDATES:
            candidates = self._closest(target, candidates)
        best: BankMatch | None = None
        for index in candidates:
            score = SequenceMatcher(None, target, self._normalized[index], autojunk=False).ratio()
            if score >= self._threshold and (best is None or score > best.score):
                best = BankMatch(self._entries[index], score)
        return best

    def _closest(self, target: str, candidates: list[int]) -> list[int]:
        """签名相同的条目太多时，按共有的二元组挑最像的几十条。太常见的二元组没有区分度，降权。"""
        allowed = set(candidates)
        shared: Counter[int] = Counter()
        for gram in _bigrams(target):
            postings = self._postings.get(gram, ())
            weight = 1.0 / (1 + len(postings) / 50)
            for index in postings:
                if index in allowed:
                    shared[index] += weight
        return [index for index, _ in shared.most_common(CANDIDATES)]
