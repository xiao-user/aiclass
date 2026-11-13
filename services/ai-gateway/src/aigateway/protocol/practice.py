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
ReasonCode = Literal["weak", "prerequisite", "probe", "review", "challenge", "diagnostic", "skill"]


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
    # 只有 chapter 用：练这一章里的某个细分知识点（「练这个细则」）；不认识、不属于这一章的按整章选题
    skill: str | None = Field(default=None, max_length=80)
    size: int | None = Field(default=None, ge=3, le=12)
    seed: int = Field(default=0, ge=0)


class Reason(Wire):
    code: ReasonCode
    kp: str | None = None
    skill: str | None = None  # 只有 code == "skill" 带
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
    origin: Literal["bank", "ai"] | None = None  # 只有题池里 AI 出的题带 "ai"


class PracticeSet(Wire):
    id: str
    kind: SetKind
    focus_kp: str
    predicted_success: float
    reasons: list[Reason]
    problems: list[PlannedProblem]
    # 细则的组：细则的 id，和这一组前面有几题标着它；按整章选题的组是 None 和 0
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
    # 选这道题时的预计答对率（客户端推荐里就有）：网关用来按作答校准难度，可省
    predicted: float | None = Field(default=None, ge=0, le=1)


class CheckResponse(Wire):
    correct: bool
    answer_label: str
    solution: str | None = None
    kp: list[str]
    difficulty: int
    # False：这道题已下架（举报、作答数据异常），这次作答不计学情；客户端记成只记活动
    evidence: bool = True
    origin: Literal["bank", "ai"] | None = None


ReportReason = Literal["wrong_answer", "unclear", "display", "other"]


class ReportRequest(Wire):
    """学生觉得这道题有问题（ai-protocol.md 4.11「举报」）。"""

    problem_id: str = Field(max_length=64)
    reason: ReportReason


class HintRequest(Wire):
    problem_id: str = Field(max_length=64)
    # 1 方向（往哪里想）；2 关键一步（先求什么、设什么）
    level: Literal[1, 2] = 1


class HintResponse(Wire):
    level: int
    hint: str
    # true：模型根据这道题生成的（客户端显示"AI 生成"）；false：通用提示（没配置模型、出错、没过检查、今天的次数用完了）
    ai: bool
