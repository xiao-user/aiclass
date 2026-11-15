"""协议模型的基类与枚举。JSON 字段用 camelCase，枚举值用 snake_case（docs/tech/ai-protocol.md §1）。"""

from __future__ import annotations

from enum import StrEnum
from typing import Any

from pydantic import BaseModel, ConfigDict
from pydantic.alias_generators import to_camel


class Wire(BaseModel):
    """与客户端交换的数据：Python 里用 snake_case，JSON 里用 camelCase。"""

    model_config = ConfigDict(
        alias_generator=to_camel,
        populate_by_name=True,
        extra="ignore",
        frozen=True,
    )

    def to_wire(self) -> dict[str, Any]:
        return self.model_dump(mode="json", by_alias=True, exclude_none=True)


class Subject(StrEnum):
    math = "math"
    physics = "physics"
    chemistry = "chemistry"
    chinese = "chinese"
    english = "english"
    biology = "biology"
    history = "history"
    geography = "geography"
    morality = "morality"  # 道德与法治


class Grade(StrEnum):
    grade7 = "grade7"
    grade8 = "grade8"
    grade9 = "grade9"


class TextbookEdition(StrEnum):
    pep = "pep"
    bnu = "bnu"
    ecnu = "ecnu"
    jsp = "jsp"
    zjep = "zjep"
    hkp = "hkp"
    other = "other"


class ProblemType(StrEnum):
    choice = "choice"
    fill = "fill"
    solve = "solve"


class ErrorCause(StrEnum):
    misread = "misread"
    concept = "concept"
    method = "method"
    calculation = "calculation"
    careless = "careless"


class HintStrictness(StrEnum):
    lenient = "lenient"
    standard = "standard"
    strict = "strict"


class TutorPhase(StrEnum):
    understand = "understand"
    strategy = "strategy"
    solve = "solve"
    answer = "answer"
    summary = "summary"
    variant = "variant"
    completed = "completed"


class AwaitingKind(StrEnum):
    none = "none"
    text = "text"
    number = "number"
    choice = "choice"


class HintLockReason(StrEnum):
    try_first = "try_first"
    need_attempts = "need_attempts"
    max_reached = "max_reached"


class TutorCommand(StrEnum):
    dont_understand = "dont_understand"
    rephrase = "rephrase"
    i_solved_it = "i_solved_it"
    skip_variant = "skip_variant"
    show_explanation = "show_explanation"


class FeedbackTone(StrEnum):
    positive = "positive"
    neutral = "neutral"
    corrective = "corrective"


class KpStatus(StrEnum):
    """客户端算的知识点状态，和图谱的颜色一致（04 第 4 节）。"""

    not_started = "not_started"
    learning = "learning"
    solid = "solid"
    mastered = "mastered"
    due_review = "due_review"
    stuck = "stuck"
