"""练习协议：推题、取题、判分、提示、别的科目按需出题（ai-protocol.md 4.11）。

标准答案和解析只出现在 CheckResponse 里（作答之后），题目对象里没有；提示（HintResponse）里也没有答案。
"""

from __future__ import annotations

from typing import Literal

from pydantic import Field

from .base import Grade, ProblemType, Subject, Wire
from .problem import Problem

SetKind = Literal["mixed", "challenge", "chapter", "diagnostic"]
Role = Literal["focus", "prerequisite", "probe", "review", "challenge"]
ReasonCode = Literal["weak", "prerequisite", "probe", "review", "challenge", "diagnostic", "skill"]


class MasteryItem(Wire):
    """一个知识点上的学情：能力值 θ（对数几率）和证据量 n。只列有作答证据的知识点。"""

    kp: str
    theta: float = Field(ge=-6, le=6)
    n: float = Field(ge=0, le=10_000)


class RecommendRequest(Wire):
    grade: Grade
    subject: Subject = Subject.math
    mastery: list[MasteryItem] = Field(default_factory=list, max_length=200)
    due: list[str] = Field(default_factory=list, max_length=100)
    seen: list[str] = Field(default_factory=list, max_length=500)
    kinds: list[SetKind] = Field(default_factory=lambda: ["mixed"], min_length=1, max_length=4)
    kp: str | None = None
    skill: str | None = Field(default=None, max_length=80)
    size: int | None = Field(default=None, ge=3, le=12)
    seed: int = Field(default=0, ge=0)
    wrong: list[str] = Field(default_factory=list, max_length=30)


class Reason(Wire):
    code: ReasonCode
    kp: str | None = None
    skill: str | None = None
    mastery: int | None = None
    other_kp: str | None = None
    other_mastery: int | None = None


class PlannedProblem(Wire):
    id: str
    kp: list[str]
    focus_kp: str
    difficulty: int
    type: ProblemType
    figures: bool
    role: Role
    predicted: float
    origin: Literal["bank", "ai"] | None = None


class PracticeSet(Wire):
    id: str
    kind: SetKind
    focus_kp: str
    predicted_success: float
    reasons: list[Reason]
    problems: list[PlannedProblem]
    skill: str | None = None
    skill_matched: int = 0


class RecommendResponse(Wire):
    sets: list[PracticeSet]


class KpStat(Wire):
    kp: str
    total: int
    choice: int
    fill: int
    solve: int
    d1: int
    d2: int
    d3: int
    figures: int


class KpStatsResponse(Wire):
    kps: list[KpStat]


class ProblemsRequest(Wire):
    ids: list[str] = Field(min_length=1, max_length=20)


class ProblemsResponse(Wire):
    problems: list[Problem]


class ProblemListResponse(Wire):
    total: int
    problems: list[Problem]


class Answer(Wire):
    kind: Literal["choice", "number", "expression"]
    value: str = Field(max_length=200)


class CheckRequest(Wire):
    problem_id: str = Field(max_length=64)
    answer: Answer
    predicted: float | None = Field(default=None, ge=0, le=1)
    selection: str | None = Field(default=None, max_length=40)
    hinted: bool | None = None
    fast: bool | None = None
    first: bool | None = None
    duration_ms: int | None = Field(default=None, ge=0, le=3_600_000)


class CheckResponse(Wire):
    correct: bool
    answer_label: str
    solution: str | None = None
    kp: list[str]
    difficulty: int
    evidence: bool = True
    origin: Literal["bank", "ai"] | None = None


class Observation(Wire):
    """细则上的一次观测：做没做对、是不是够分量的题（填空 / 解答或难度 ≥ 2）、距今几天。"""

    correct: bool
    heavy: bool = False
    days: float = Field(default=0, ge=0, le=3650)


class SkillStateIn(Wire):
    """一个细则的学情（Elo）：能力值、更新过几次、最近的观测（旧的在前，最多 12 次）。"""

    id: str = Field(max_length=80)
    theta: float = Field(ge=-6, le=6)
    n: float = Field(ge=0, le=10_000)
    recent: list[Observation] = Field(default_factory=list, max_length=12)


class NextRequest(Wire):
    grade: Grade
    kp: str = Field(max_length=64)
    skill: str = Field(max_length=80)
    skills: list[SkillStateIn] = Field(default_factory=list, max_length=200)
    seen: list[str] = Field(default_factory=list, max_length=3000)
    done: list[str] = Field(default_factory=list, max_length=12)
    size: int = Field(default=6, ge=3, le=12)
    seed: int = Field(default=0, ge=0)


class NextProblem(PlannedProblem):
    b: float
    skills: list[str]


class NextReason(Wire):
    code: Literal["skill", "confirm"]
    kp: str
    skill: str


StopReason = Literal["mastered", "spinning", "too_hard", "exhausted", "size"]


class NextResponse(Wire):
    action: Literal["item", "stop", "unsupported"]
    selection: str | None = None
    problem: NextProblem | None = None
    reason: NextReason | None = None
    stop: StopReason | None = None


class GenerateRequest(Wire):
    """看这一章（或一个细则）没做过的题够不够，不够就排进出题队列。不返回题目内容。"""

    subject: Subject
    grade: Grade
    kp: str = Field(max_length=64)
    skill: str | None = Field(default=None, max_length=80)
    seen: list[str] = Field(default_factory=list, max_length=500)
    wrong: list[str] = Field(default_factory=list, max_length=30)
    mastery: list[MasteryItem] = Field(default_factory=list, max_length=200)


GenerateState = Literal["ready", "generating", "unavailable"]
GenerateBlocker = Literal["cap", "model", "none", "unknown"]


class GenerateResponse(Wire):
    state: GenerateState
    ready: int = 0
    need: int = 3
    reason: GenerateBlocker | None = None
    focus: list[str] | None = None


ReportReason = Literal["wrong_answer", "unclear", "display", "other"]


class ReportRequest(Wire):
    """学生觉得这道题有问题（ai-protocol.md 4.11「举报」）。"""

    problem_id: str = Field(max_length=64)
    reason: ReportReason


class HintRequest(Wire):
    problem_id: str = Field(max_length=64)
    level: Literal[1, 2] = 1


class HintResponse(Wire):
    level: int
    hint: str
    ai: bool
