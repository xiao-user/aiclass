"""题目难度的在线校准（AI 精准学第一版，docs/tech/adaptive-practice.md 12.2）。

初值按 3 档（policy.DIFFICULTY_B）；逐题模式下的判分按 Elo 一题一题地挪（elo.update_item）。
判分记录（responses.jsonl）里用来校准的那几行带 `cal` 和当时的 θ̄，网关重启后按顺序重放，得到同样的难度。
"""

from __future__ import annotations

from collections.abc import Callable, Iterable, Mapping

from .elo import predict, update_item
from .policy import DIFFICULTY_B


class ItemDifficulty:
    def __init__(self) -> None:
        self._fitted: dict[str, tuple[float, float]] = {}  # 题号 -> (b, 校准过几次)

    def b(self, item_id: str, difficulty: int) -> float:
        fitted = self._fitted.get(item_id)
        return fitted[0] if fitted is not None else DIFFICULTY_B.get(difficulty, 0.0)

    def count(self, item_id: str) -> float:
        fitted = self._fitted.get(item_id)
        return fitted[1] if fitted is not None else 0.0

    def update(
        self, item_id: str, difficulty: int, problem_type: str, *, correct: bool, theta: float
    ) -> float:
        """用一次作答挪一下这道题的难度；返回挪之前的预计答对率。"""
        b = self.b(item_id, difficulty)
        p = predict(theta, b, problem_type)
        self._fitted[item_id] = update_item(b, self.count(item_id), 1.0 if correct else 0.0, p)
        return p

    def replay(
        self, rows: Iterable[Mapping[str, object]], meta: Callable[[str], tuple[int, str] | None]
    ) -> int:
        """按判分记录重放（只看带 `cal` 的行）。meta(题号) 给 (难度档, 题型)，题已经不在了就跳过。"""
        applied = 0
        for row in rows:
            theta, correct = row.get("theta"), row.get("correct")
            if not row.get("cal") or not isinstance(correct, bool):
                continue
            if not isinstance(theta, int | float) or isinstance(theta, bool):
                continue
            item_id = str(row.get("id"))
            found = meta(item_id)
            if found is None:
                continue
            self.update(item_id, found[0], found[1], correct=correct, theta=float(theta))
            applied += 1
        return applied
