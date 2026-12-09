from typing import Annotated, Literal

from pydantic import BaseModel, ConfigDict, Field, NonNegativeInt, PositiveInt
from pydantic.json_schema import models_json_schema

LessonId = Annotated[str, Field(pattern=r"^les_[A-Za-z0-9_-]{1,76}$")]
ItemKind = Literal["choice", "multi_choice", "true_false", "number", "expression", "subjective"]
ItemStatus = Literal["open", "closed", "revealed", "voided"]
Rate = Annotated[float, Field(ge=0, le=1)]


class Snapshot(BaseModel):
    model_config = ConfigDict(extra="allow", strict=True)


class Versioned(Snapshot):
    schemaVersion: int = Field(default=1, ge=1, le=1)


class ArchiveSummary(Snapshot):
    lessonId: LessonId
    title: str | None = None
    className: str
    startedAt: NonNegativeInt
    endedAt: NonNegativeInt | None = None
    revision: NonNegativeInt
    exerciseCount: PositiveInt


class ArchiveIndex(Snapshot):
    lessons: list[ArchiveSummary]
    more: bool


class Counts(Snapshot):
    right: NonNegativeInt
    wrong: NonNegativeInt
    missing: NonNegativeInt
    pending: NonNegativeInt
    late: NonNegativeInt


class ExerciseQuestion(Counts):
    itemId: str
    position: PositiveInt
    printedNumber: PositiveInt = Field(default=None)
    stem: str
    kind: ItemKind
    kp: list[str]
    status: ItemStatus
    submitted: NonNegativeInt
    expected: NonNegativeInt
    rate: Rate | None


class ExerciseResponse(Snapshot):
    itemId: str
    state: Literal["right", "wrong", "missing", "pending", "late", "voided", "unassigned"]
    answer: str | None
    elapsedMs: NonNegativeInt | None


class ExerciseStudent(Counts):
    id: str
    seat: str
    name: str
    assigned: bool
    submitted: NonNegativeInt
    total: NonNegativeInt
    rate: Rate | None
    responses: list[ExerciseResponse]


class ExerciseStatistics(Counts):
    title: str = Field(default=None)
    id: str
    number: PositiveInt
    openedAt: NonNegativeInt
    questions: Annotated[list[ExerciseQuestion], Field(min_length=1)]
    students: list[ExerciseStudent]
    participants: NonNegativeInt
    complete: NonNegativeInt
    partial: NonNegativeInt
    notSubmitted: NonNegativeInt
    unassigned: NonNegativeInt
    submitted: NonNegativeInt
    rate: Rate | None


class Option(Snapshot):
    key: str
    text: str


class Distribution(Snapshot):
    label: str
    count: NonNegativeInt
    correct: bool | None


class Result(Snapshot):
    right: NonNegativeInt
    wrong: NonNegativeInt
    ungraded: NonNegativeInt


class Key(Snapshot):
    label: str
    status: Literal["corroborated", "verified", "teacher_confirmed", "unconfirmed"]


class LateSubmission(Snapshot):
    ref: str
    label: str


class PrivateLists(Snapshot):
    missing: list[str]
    wrong: list[str]
    late: list[LateSubmission]


class ItemView(Snapshot):
    itemId: str
    kind: ItemKind
    source: Literal["bank", "screenshot", "teacher", "ai_variant"]
    stem: str
    options: list[Option]
    figureUrls: list[str]
    kp: list[str]
    status: ItemStatus
    exerciseTitle: str = Field(default=None)
    printedNumber: PositiveInt = Field(default=None)
    setId: str | None
    position: PositiveInt | None
    openedAt: NonNegativeInt
    timerEndsAt: NonNegativeInt | None
    submitted: NonNegativeInt
    late: NonNegativeInt
    excludedLate: NonNegativeInt
    distribution: list[Distribution] | None
    result: Result | None
    evidence: Literal["objective", "activity_only"] | None
    key: Key
    corrections: NonNegativeInt
    aiGenerated: bool
    privateLists: PrivateLists


class ArchivedLesson(Versioned):
    lessonId: LessonId
    exercises: Annotated[list[ExerciseStatistics], Field(min_length=1)]
    items: Annotated[list[ItemView], Field(min_length=1)]


class ArchiveEvent(Snapshot):
    t: Literal[
        "item.opened",
        "item.closed",
        "item.revealed",
        "item.corrected",
        "item.voided",
        "answer.accepted",
        "lesson.ended",
    ]
    at: NonNegativeInt


class Archive(ArchiveSummary, ArchivedLesson):
    model_config = ConfigDict(extra="forbid", strict=True)

    events: Annotated[list[ArchiveEvent], Field(min_length=1)]
    figures: Annotated[list[str], Field(max_length=4096)]


def archive_schema() -> dict:
    return models_json_schema(
        [(model, "validation") for model in (ArchiveIndex, ArchivedLesson, Archive)],
        title="AIClass exercise archive v1",
    )[1]
