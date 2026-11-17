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
    # 数学之外的科目只从这一科按需出的题里选（4.11「别的科目：没题时 AI 出题」）；省了是数学
    subject: Subject = Subject.math
    mastery: list[MasteryItem] = Field(default_factory=list, max_length=200)
    due: list[str] = Field(default_factory=list, max_length=100)
    seen: list[str] = Field(default_factory=list, max_length=500)
    kinds: list[SetKind] = Field(default_factory=lambda: ["mixed"], min_length=1, max_length=4)
    kp: str | None = None
    # 只有 chapter 用：练这一章里的某个细分知识点（「练这个细则」）；不认识、不属于这一章的按整章选题
    skill: str | None = Field(default=None, max_length=80)
    size: int | None = Field(default=None, ge=3, le=12)
    seed: int = Field(default=0, ge=0)
    # 别的科目：学生最近在这一科做错、之后还没做对的题（最新的在前）。先推照着它们出的题、再推它们所在细则的题
    # （4.11「跟着错题推」，2026-11-16）；数学忽略
    wrong: list[str] = Field(default_factory=list, max_length=30)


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
    # 逐题推题（ai-protocol.md 4.11「逐题推题」）：选题编号、作答前用了提示、3 秒内交的、这个学生第一次做这个细则、用时。
    # 都可省，都记进判分记录；带了网关认得的选题编号、没用提示、不太快的作答用来校准题目难度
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
    # False：这道题已下架（举报、作答数据异常），这次作答不计学情；客户端记成只记活动
    evidence: bool = True
    origin: Literal["bank", "ai"] | None = None


# ---------------------------------------------------------------- 逐题推题（AI 精准学第一版，4.11「逐题推题」）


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
    b: float  # 网关现在估的题目难度：客户端存进作答记录，更新掌握度时用
    skills: list[str]  # 这道题标签的 core 和 uses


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


# ---------------------------------------------------------------- 别的科目：没题时 AI 出题（4.11）


class GenerateRequest(Wire):
    """看这一章（或一个细则）没做过的题够不够，不够就排进出题队列。不返回题目内容。"""

    subject: Subject
    grade: Grade
    kp: str = Field(max_length=64)
    skill: str | None = Field(default=None, max_length=80)
    seen: list[str] = Field(default_factory=list, max_length=500)
    # 出题跟着薄弱点走（4.11「跟着错题出」，2026-11-16）：最近在这一科做错、之后还没做对的题（最新的在前），
    # 和这一章的掌握度（定出题难度）。都可省
    wrong: list[str] = Field(default_factory=list, max_length=30)
    mastery: list[MasteryItem] = Field(default_factory=list, max_length=200)


GenerateState = Literal["ready", "generating", "unavailable"]
GenerateBlocker = Literal["cap", "model", "none", "unknown"]


class GenerateResponse(Wire):
    state: GenerateState
    ready: int = 0  # 现在能用的、没做过的道数（给了细则只数这个细则的）
    need: int = 3  # 开始一组至少要几道
    reason: GenerateBlocker | None = None  # 只有 unavailable 带
    focus: list[str] | None = None  # 这次照着出的错题（最多 3 个）；没有就不下发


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
