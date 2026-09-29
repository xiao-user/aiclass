"""讲题协议：学生输入、等待输入、提示状态、讲题结果、SSE 事件（ai-protocol.md §4）。"""

from __future__ import annotations

from typing import Annotated, ClassVar, Literal

from pydantic import Field, TypeAdapter

from .base import (
    AwaitingKind,
    ErrorCause,
    FeedbackTone,
    Grade,
    HintLockReason,
    HintStrictness,
    TextbookEdition,
    TutorCommand,
    TutorPhase,
    Wire,
)
from .blocks import TutorBlock
from .problem import Problem

# ---------------------------------------------------------------- 学生输入


class TextInput(Wire):
    type: Literal["text"] = "text"
    text: str


class NumberInput(Wire):
    type: Literal["number"] = "number"
    value: str


class ChoiceInput(Wire):
    type: Literal["choice"] = "choice"
    key: str


class HintRequestInput(Wire):
    type: Literal["hint_request"] = "hint_request"
    level: int = 0


class CommandInput(Wire):
    type: Literal["command"] = "command"
    command: TutorCommand


StudentInput = Annotated[
    TextInput | NumberInput | ChoiceInput | HintRequestInput | CommandInput,
    Field(discriminator="type"),
]
STUDENT_INPUT = TypeAdapter(StudentInput)

# ---------------------------------------------------------------- 讲题状态


class InputChoice(Wire):
    key: str
    text: str


class AwaitingInput(Wire):
    kind: AwaitingKind = AwaitingKind.none
    choices: list[InputChoice] = []
    placeholder: str | None = None
    unit: str | None = None


class HintState(Wire):
    used_level: int = 0
    next_level: int = 1
    available: bool = True
    locked_reason: HintLockReason | None = None
    attempts_needed: int | None = None
    unlock_after_seconds: int | None = None


class SessionOutcome(Wire):
    solved: bool
    hints_used: int
    max_hint_level: int
    wrong_attempts: int
    variant_correct: bool | None = None
    final_answer: str | None = None
    method_points: list[str] = []
    knowledge_point_ids: list[str] = []
    suggested_error_cause: ErrorCause | None = None


class TutorContext(Wire):
    grade: Grade = Grade.grade7
    textbook: TextbookEdition = TextbookEdition.pep
    hint_strictness: HintStrictness = HintStrictness.standard
    weak_knowledge_point_ids: list[str] = []


# ---------------------------------------------------------------- 请求体


class StartSessionRequest(Wire):
    session_id: str
    problem: Problem
    context: TutorContext = TutorContext()


class SendInputRequest(Wire):
    input: StudentInput


class RestoreSessionRequest(Wire):
    problem: Problem
    context: TutorContext = TutorContext()
    history: list[StudentInput] = []


# ---------------------------------------------------------------- SSE 事件


class TurnStarted(Wire):
    event: ClassVar[str] = "turn_started"
    turn_id: str
    phase: TutorPhase | None = None
    status: str | None = None


class StatusEvent(Wire):
    event: ClassVar[str] = "status"
    turn_id: str
    text: str


class BlockStarted(Wire):
    event: ClassVar[str] = "block_started"
    turn_id: str
    block_id: str
    block_type: str
    level: int | None = None
    tone: FeedbackTone | None = None


class BlockDelta(Wire):
    event: ClassVar[str] = "block_delta"
    turn_id: str
    block_id: str
    delta: str


class BlockCompleted(Wire):
    event: ClassVar[str] = "block_completed"
    turn_id: str
    block: TutorBlock


class TurnCompleted(Wire):
    event: ClassVar[str] = "turn_completed"
    turn_id: str
    phase: TutorPhase
    awaiting: AwaitingInput
    hint: HintState
    outcome: SessionOutcome | None = None


class ErrorEvent(Wire):
    event: ClassVar[str] = "error"
    code: str
    message: str
    retryable: bool = False


TutorEvent = (
    TurnStarted
    | StatusEvent
    | BlockStarted
    | BlockDelta
    | BlockCompleted
    | TurnCompleted
    | ErrorEvent
)
