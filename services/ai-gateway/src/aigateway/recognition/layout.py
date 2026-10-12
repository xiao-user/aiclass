"""识别引擎的统一输出：版面区域 + 文字（docs/tech/ai-gateway.md 6.3）。

切题、结构化只依赖这里的模型，与具体用哪个引擎无关。
"""

from __future__ import annotations

from dataclasses import dataclass, field
from typing import Literal

import numpy as np

from ..protocol.base import ProblemType
from .imaging import Box

BlockKind = Literal["title", "text", "formula", "figure", "table", "other"]


@dataclass(frozen=True)
class LayoutBlock:
    kind: BlockKind
    bbox: Box
    # 文字 + 行内公式 $...$；图形区域可能带图里的字母标注
    text: str = ""
    score: float = 1.0


@dataclass(frozen=True)
class TextLine:
    """识别出的一行文字（不分版面、不识别公式），坐标是页面图片上的像素。"""

    bbox: Box
    text: str

    @property
    def top(self) -> float:
        return self.bbox[1]

    @property
    def bottom(self) -> float:
        return self.bbox[3]

    @property
    def center_y(self) -> float:
        return (self.bbox[1] + self.bbox[3]) / 2


@dataclass
class PageLayout:
    """一页的版面。blocks 按阅读顺序排列（引擎负责分栏）。"""

    image: np.ndarray  # 坐标所在的图（引擎可能做过矫正）
    blocks: list[LayoutBlock]
    engine: str
    rectified: bool = False

    @property
    def width(self) -> int:
        return int(self.image.shape[1])

    @property
    def height(self) -> int:
        return int(self.image.shape[0])


@dataclass
class QuestionDraft:
    """切题 + 结构化之后的一道题，坐标是页面图片上的像素。"""

    stem: str
    type: ProblemType = ProblemType.solve
    options: list[tuple[str, str]] = field(default_factory=list)
    label: str | None = None
    section: str | None = None
    bbox: Box | None = None
    figure_boxes: list[Box] = field(default_factory=list)
    confidence: float = 1.0


@dataclass
class Extraction:
    drafts: list[QuestionDraft]
    page: np.ndarray
    rectified: bool
    engine: str
