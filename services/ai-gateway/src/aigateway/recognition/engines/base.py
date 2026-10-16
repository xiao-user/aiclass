"""识别引擎接口（docs/tech/ai-gateway.md 6.3）。"""

from __future__ import annotations

from dataclasses import dataclass
from typing import Any, Protocol

import numpy as np

from ..layout import BlockKind, LayoutBlock, PageLayout, TextLine


class DocumentEngine(Protocol):
    """版面级引擎：找出区域并识别文字、公式。切题由网关的规则完成。"""

    name: str

    async def analyze(self, image: np.ndarray, *, rectify: bool) -> PageLayout: ...


class LineEngine(Protocol):
    """文字行引擎：只找出每一行文字的位置和内容（不分版面、不识别公式），
    用来校准视觉大模型给的切题框（6.5）。坐标和传入的图是同一个坐标系。"""

    name: str

    async def read_lines(self, image: np.ndarray) -> list[TextLine]: ...


@dataclass(frozen=True)
class PageOrientation:
    """整页现在的朝向：`degrees` 是这张图相对正着的纸**顺时针**转过的角度（0 / 90 / 180 / 270）。"""

    degrees: int
    confidence: float


class OrientationEngine(Protocol):
    """朝向引擎：判断整页是正的、侧着的还是倒着的，读题之前先转正（6.5）。"""

    name: str

    async def read_orientation(self, image: np.ndarray) -> PageOrientation: ...


class EngineUnavailableError(RuntimeError):
    pass


# PP-StructureV3 的版面类别 → 网关的区域类型
_PADDLE_KINDS: dict[str, BlockKind] = {
    "paragraph_title": "title",
    "doc_title": "title",
    "text": "text",
    "abstract": "text",
    "content": "text",
    "reference": "text",
    "reference_content": "text",
    "algorithm": "text",
    "aside_text": "text",
    "figure_title": "text",
    "footnote": "text",
    "formula": "formula",
    "display_formula": "formula",
    "image": "figure",
    "figure": "figure",
    "chart": "figure",
    "table": "table",
}


def blocks_from_paddle(parsing_res_list: list[dict[str, Any]]) -> list[LayoutBlock]:
    blocks: list[LayoutBlock] = []
    for item in parsing_res_list:
        label = item.get("block_label") or item.get("label") or ""
        bbox = item.get("block_bbox") or item.get("bbox")
        content = item.get("block_content") or item.get("content") or ""
        if not bbox:
            continue
        kind = _PADDLE_KINDS.get(label, "other")
        if kind == "formula" and content and not content.strip().startswith("$"):
            content = f"$${content.strip()}$$"
        blocks.append(
            LayoutBlock(kind=kind, bbox=tuple(float(v) for v in bbox[:4]), text=content.strip())
        )
    return blocks
