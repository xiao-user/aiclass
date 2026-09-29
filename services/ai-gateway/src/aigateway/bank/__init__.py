"""题库：按题号或题干找到带讲题脚本的题目（docs/tech/ai-gateway.md 5.2）。

当前是本地实现（示例题）。正式题库上线后换成检索服务，接口不变。
"""

from __future__ import annotations

import re
from collections.abc import Sequence
from dataclasses import dataclass
from difflib import SequenceMatcher
from typing import Protocol

from ..content import ScriptedProblem

_NOISE = re.compile(r"\\[a-zA-Z]+|[\s$\\，。、；：？！,.;:?!（）()【】\[\]{}「」“”\"'_\-—]")


def normalize_stem(stem: str) -> str:
    """去掉空白、标点、LaTeX 命令后再比较，OCR 的细微差异不影响匹配。"""
    return _NOISE.sub("", stem).lower()


@dataclass(frozen=True)
class BankMatch:
    entry: ScriptedProblem
    score: float


class QuestionBank(Protocol):
    def by_id(self, problem_id: str) -> ScriptedProblem | None: ...

    def search(self, stem: str) -> BankMatch | None: ...


class LocalQuestionBank:
    def __init__(self, entries: Sequence[ScriptedProblem], threshold: float = 0.85) -> None:
        self._entries = list(entries)
        self._by_id = {e.problem.id: e for e in self._entries}
        self._normalized = [(normalize_stem(e.problem.stem), e) for e in self._entries]
        self._threshold = threshold

    def by_id(self, problem_id: str) -> ScriptedProblem | None:
        return self._by_id.get(problem_id)

    def search(self, stem: str) -> BankMatch | None:
        target = normalize_stem(stem)
        if len(target) < 8:
            return None
        best: BankMatch | None = None
        for normalized, entry in self._normalized:
            score = SequenceMatcher(None, target, normalized, autojunk=False).ratio()
            if score >= self._threshold and (best is None or score > best.score):
                best = BankMatch(entry, score)
        return best
