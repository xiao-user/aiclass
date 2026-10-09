"""练习：题库推题、取题、判分（docs/product/features/practice.md）。"""

from .service import PracticeService, UnknownProblem, WrongAnswerKind, load_blocked

__all__ = ["PracticeService", "UnknownProblem", "WrongAnswerKind", "load_blocked"]
