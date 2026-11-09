"""讲题协议：学生输入、等待输入、提示状态、讲题结果、SSE 事件（ai-protocol.md §4）。"""

from __future__ import annotations

from typing import Annotated, ClassVar, Literal

from pydantic import Field, TypeAdapter

from ..harness.progress import RunActivity
from .base import (
    AwaitingKind,
    ErrorCause,
    FeedbackTone,
    Grade,
    HintLockReason,
    HintStrictness,
    KpStatus,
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
    focus_text: str | None = Field(default=None, max_length=2000)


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


class StepProgress(Wire):
    """讲题进度：学生做对了几个备课步骤（ai-protocol.md 4.3 的 progress）。"""

    done: int = Field(ge=0)
    total: int = Field(ge=1)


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
    # 讲题里确认的具体误解（一句话，例如“把绝对值最小当成数最小”）；只有答错过或看过 L3 以上提示时才有
    diagnosis: str | None = None
    # 这条误解落在哪个细分知识点上（skill_graph.json 的 id，收尾时模型从本题所属知识点下的细则里选、程序核对）；
    # 客户端用它推一组针对这个误解的题（ai-protocol.md 4.7）
    focus_skill: str | None = None
    # 讲完时学生看到的那段收尾的话（tutor.wrapup 写的、过了检查的那两三句）：只有解出原题、收尾不是降级时才有，
    # 客户端随错题存下、揭开答案后展示（ai-protocol.md 4.7）；变式结果不带
    recap: str | None = None
    evidence_eligible: bool = True
    independence_eligible: bool = False
    answer_status: Literal["verified", "unverified", "conflict", "reference"] = "unverified"
    answer_source: str = "legacy_or_missing"
    variant_outcome: VariantOutcome | None = None


class VariantOutcome(Wire):
    problem: Problem
    correct: bool | None = None
    hints_used: int = 0
    max_hint_level: int = 0
    wrong_attempts: int = 0
    final_answer: str | None = None
    method_points: list[str] = []
    evidence_eligible: bool = True
    independence_eligible: bool = False
    answer_status: Literal["verified", "unverified", "conflict", "reference"] = "unverified"


class KnowledgeState(Wire):
    knowledge_point_id: str
    mastery: float = Field(ge=0, le=1)
    evidence_count: float = Field(ge=0)
    # 客户端算的状态（答疑的学情快照带它，讲题不带；ai-protocol.md 4.12）
    status: KpStatus | None = None


class ConversationMessage(Wire):
    role: Literal["student", "tutor"]
    content: str = Field(max_length=1200)


class InitialAttempt(Wire):
    kind: Literal["choice", "number", "expression"]
    value: str = Field(min_length=1, max_length=1200)
    reported_correct: bool | None = None
    hints_used: int = Field(default=0, ge=0, le=4)


class TutorContext(Wire):
    grade: Grade = Grade.grade7
    textbook: TextbookEdition = TextbookEdition.pep
    hint_strictness: HintStrictness = HintStrictness.standard
    teaching_policy_version: Literal[0, 1] = 0
    initial_attempt: InitialAttempt | None = None
    practice_hints_used: int = Field(default=0, ge=0, le=4)
    weak_knowledge_point_ids: list[str] = []
    knowledge_states: list[KnowledgeState] = Field(default_factory=list, max_length=12)
    recent_error_causes: list[ErrorCause] = Field(default_factory=list, max_length=5)


# ---------------------------------------------------------------- 请求体


class StartSessionRequest(Wire):
    session_id: str
    problem: Problem
    context: TutorContext = TutorContext()
    mode: Literal["tutor", "explain"] = "tutor"


class SendInputRequest(Wire):
    input: StudentInput
    event_id: str | None = Field(default=None, min_length=1, max_length=200)


class RestoreSessionRequest(Wire):
    problem: Problem
    context: TutorContext = TutorContext()
    history: list[StudentInput] = []
    conversation: list[ConversationMessage] = Field(default_factory=list, max_length=12)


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
    activity: RunActivity | None = None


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
    progress: StepProgress | None = None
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
