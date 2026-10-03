"""评测题：和题库同一种文件格式（BankRecord），但这些题不在运行时题库里。"""

from __future__ import annotations

import logging
import random
from dataclasses import dataclass
from pathlib import Path
from typing import Literal

from ..bank import Reference, load_records, missing_figures
from ..protocol.problem import Problem

log = logging.getLogger(__name__)


@dataclass(frozen=True)
class EvalCase:
    id: str
    grade: str
    problem: Problem
    reference: Reference

    @property
    def has_figures(self) -> bool:
        return bool(self.problem.figures)


def load_cases(paths: list[Path], bank_dir: Path | None = None) -> list[EvalCase]:
    """读评测题。带配图的题，图片在 bank_dir/figures/（和题库的图放在一起）：给了 bank_dir 就检查，
    缺图的题不要（没有图的配图题评不出什么）。"""
    cases: list[EvalCase] = []
    skipped = 0
    for path in paths:
        for record in load_records(path):
            if bank_dir is not None and missing_figures(record, bank_dir):
                skipped += 1
                continue
            entry = record.to_entry()
            assert entry.reference is not None
            cases.append(EvalCase(record.id, record.grade.value, entry.problem, entry.reference))
    if skipped:
        log.warning("evals: %d cases skipped because their figure files are missing", skipped)
    return cases


def pick(
    cases: list[EvalCase],
    *,
    limit: int | None = None,
    grade: str | None = None,
    seed: int = 1,
    figures: Literal["any", "only", "none"] = "any",
) -> list[EvalCase]:
    """按年级、有没有配图过滤，再随机（固定种子）取 limit 道，每个年级尽量均匀。"""
    chosen = [
        c
        for c in cases
        if (grade is None or c.grade == grade)
        and (figures == "any" or c.has_figures == (figures == "only"))
    ]
    if limit is None or limit >= len(chosen):
        return chosen
    rng = random.Random(seed)
    by_grade: dict[str, list[EvalCase]] = {}
    for case in chosen:
        by_grade.setdefault(case.grade, []).append(case)
    for group in by_grade.values():
        rng.shuffle(group)
    picked: list[EvalCase] = []
    while len(picked) < limit and any(by_grade.values()):
        for group in by_grade.values():
            if group and len(picked) < limit:
                picked.append(group.pop())
    return picked
