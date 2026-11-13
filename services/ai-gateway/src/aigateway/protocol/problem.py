"""题目，以及识题接口的响应（ai-protocol.md §3）。"""

from __future__ import annotations

from typing import Literal

from .base import Grade, ProblemType, Subject, Wire


class ProblemOption(Wire):
    key: str
    text: str


class ProblemFigure(Wire):
    id: str
    url: str | None = None
    local_path: str | None = None
    caption: str | None = None


class Problem(Wire):
    """结构化的题目。注意：没有标准答案字段，答案只留在网关内部。"""

    id: str
    subject: Subject = Subject.math
    grade: Grade | None = None
    type: ProblemType = ProblemType.solve
    stem: str
    options: list[ProblemOption] = []
    figures: list[ProblemFigure] = []
    knowledge_point_ids: list[str] = []
    image_path: str | None = None
    bank_hit: bool = False
    # 只有练习题池里 AI 出的题带（ai-protocol.md 4.11「AI 补的题」）："ai" 和 "verified"（网关独立核验过）。
    # 题库题、识别的题都不带，客户端读成题库、没有核验状态
    origin: Literal["bank", "ai"] | None = None
    answer_status: Literal["verified", "corroborated", "reference"] | None = None


class Region(Wire):
    """相对图片宽高的矩形区域，取值 0～1。"""

    x: float
    y: float
    width: float
    height: float


class RecognitionInfo(Wire):
    label: str | None = None
    section: str | None = None
    region: Region | None = None
    confidence: float = 1.0


class RecognizedProblem(Problem):
    recognition: RecognitionInfo | None = None


class PageImage(Wire):
    """网关矫正后的整页图片；有它时 region 相对于它。"""

    url: str
    width: int
    height: int


class RecognitionResponse(Wire):
    problems: list[RecognizedProblem]
    page: PageImage | None = None
