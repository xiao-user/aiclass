"""练习协议：推题、取题、判分、提示（ai-protocol.md 4.11）。

标准答案和解析只出现在 CheckResponse 里（作答之后），题目对象里没有；提示（HintResponse）里也没有答案。
"""

from __future__ import annotations

from typing import Literal

from pydantic import Field

from .base import Grade, ProblemType, Wire
from .problem import Problem

SetKind = Literal["mixed", "challenge", "chapter", "diagnostic"]
Role = Literal["focus", "prerequisite", "probe", "review", "challenge"]
ReasonCode = Literal["weak", "prerequisite", "probe", "review", "challenge", "diagnostic"]


class MasteryItem(Wire):
    """一个知识点上的学情：能力值 θ（对数几率）和证据量 n。只列有作答证据的知识点。"""

    kp: str
    theta: float = Field(ge=-6, le=6)
    n: float = Field(ge=0, le=10_000)


class RecommendRequest(Wire):
    grade: Grade
    mastery: list[MasteryItem] = Field(default_factory=list, max_length=200)
    due: list[str] = Field(default_factory=list, max_length=100)
    seen: list[str] = Field(default_factory=list, max_length=500)
    kinds: list[SetKind] = Field(default_factory=lambda: ["mixed"], min_length=1, max_length=4)
    kp: str | None = None
    size: int | None = Field(default=None, ge=3, le=12)
    seed: int = Field(default=0, ge=0)


class Reason(Wire):
    code: ReasonCode
    kp: str | None = None
    mastery: int | None = None  # 百分比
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


class PracticeSet(Wire):
    id: str
    kind: SetKind
    focus_kp: str
    predicted_success: float
    reasons: list[Reason]
    problems: list[PlannedProblem]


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


class CheckResponse(Wire):
    correct: bool
    answer_label: str
    solution: str | None = None
    kp: list[str]
    difficulty: int


class HintRequest(Wire):
    problem_id: str = Field(max_length=64)
    # 1 方向（往哪里想）；2 关键一步（先求什么、设什么）
    level: Literal[1, 2] = 1


class HintResponse(Wire):
    level: int
    hint: str
    # true：模型根据这道题生成的（客户端显示"AI 生成"）；false：通用提示（没配置模型、出错、没过检查、今天的次数用完了）
    ai: bool
