"""切题：把一页的版面拆成一道道题（docs/tech/ai-gateway.md 6.4）。

规则引擎，只依赖 PageLayout；以后可以换成训练出来的检测模型，接口不变。
"""

from __future__ import annotations

import re
from dataclasses import dataclass, field, replace
from itertools import pairwise

from .layout import LayoutBlock, PageLayout

_SECTION = re.compile(r"^\s*[一二三四五六七八九十]{1,3}\s*[、.．]")
_QUESTION = re.compile(r"^\s*(?:第\s*)?(\d{1,3})\s*(?:[.．、]|题)(?!\d)")
_EXAMPLE = re.compile(r"^\s*例\s*(\d{1,3})")
_REFERS_FIGURE = re.compile(r"如图|下图|图中|如下图")
_TEXT_KINDS = ("text", "formula", "table")


@dataclass
class QuestionRegion:
    label: str | None
    section: str | None
    blocks: list[LayoutBlock] = field(default_factory=list)
    figures: list[LayoutBlock] = field(default_factory=list)

    @property
    def text(self) -> str:
        return "\n".join(b.text for b in self.blocks)

    @property
    def span(self) -> tuple[float, float]:
        tops = [b.bbox[1] for b in self.blocks]
        bottoms = [b.bbox[3] for b in self.blocks]
        return (min(tops), max(bottoms)) if tops else (0.0, 0.0)


def segment(layout: PageLayout, *, single: bool) -> list[QuestionRegion]:
    regions: list[QuestionRegion] = []
    figures: list[LayoutBlock] = []
    preamble: list[LayoutBlock] = []
    current: QuestionRegion | None = None
    section: str | None = None
    section_changed = False
    last_number = 0

    for block in _split_on_anchors(layout.blocks):
        if block.kind == "figure":
            figures.append(block)
            continue
        if block.kind == "other":
            continue
        text = block.text.strip()
        if not text:
            continue
        if block.kind == "title" or (_SECTION.match(text) and not _QUESTION.match(text)):
            section, section_changed, current = text, True, None
            continue
        anchor = _QUESTION.match(text) or _EXAMPLE.match(text)
        if anchor and _plausible(int(anchor.group(1)), last_number, section_changed):
            current = QuestionRegion(anchor.group(1), section, [block])
            regions.append(current)
            last_number, section_changed = int(anchor.group(1)), False
            continue
        if current is None:
            preamble.append(block)
        elif block.kind in _TEXT_KINDS:
            current.blocks.append(block)

    if not regions and preamble:
        # 没有题号：整张图算一道题（单题模式的常见情况）
        regions = [QuestionRegion(None, section, preamble)]
    elif single and preamble and regions:
        # 单题模式下题号前的文字（例如题目的背景说明）并入第一题
        regions[0].blocks[:0] = preamble

    _attach_figures(regions, figures, layout.height)
    return regions


def _plausible(number: int, last: int, section_changed: bool) -> bool:
    """题号要大致连续：允许漏识别一两道，允许换大题后重新从 1 开始。"""
    if last == 0:
        return number <= 60
    if last < number <= last + 3:
        return True
    return number == 1 and section_changed


def _split_on_anchors(blocks: list[LayoutBlock]) -> list[LayoutBlock]:
    """引擎有时把两道题合进一个区域：按"行首题号"拆开，纵向坐标按行数估算。"""
    result: list[LayoutBlock] = []
    for block in blocks:
        lines = [line for line in block.text.split("\n") if line.strip()]
        starts = [i for i, line in enumerate(lines) if i > 0 and _QUESTION.match(line)]
        if block.kind not in _TEXT_KINDS or not starts:
            result.append(block)
            continue
        x0, y0, x1, y1 = block.bbox
        per_line = (y1 - y0) / len(lines)
        bounds = [0, *starts, len(lines)]
        for start, end in pairwise(bounds):
            result.append(
                replace(
                    block,
                    text="\n".join(lines[start:end]),
                    bbox=(x0, y0 + per_line * start, x1, y0 + per_line * end),
                )
            )
    return result


def _attach_figures(
    regions: list[QuestionRegion], figures: list[LayoutBlock], page_height: int
) -> None:
    """ "如图"的题优先认领附近的图；否则归给纵向重叠最多的题，再否则归给上方最近的题。"""
    if not regions:
        return
    near = max(page_height * 0.25, 1.0)
    for figure in figures:
        top, bottom = figure.bbox[1], figure.bbox[3]

        def gap(region: QuestionRegion, top: float = top, bottom: float = bottom) -> float:
            start, end = region.span
            return max(0.0, start - bottom, top - end)

        def overlap(region: QuestionRegion, top: float = top, bottom: float = bottom) -> float:
            start, end = region.span
            return max(0.0, min(end, bottom) - max(start, top))

        referring = [
            r for r in regions if _REFERS_FIGURE.search(r.text) and not r.figures and gap(r) < near
        ]
        if referring:
            owner = min(referring, key=gap)
        elif any(overlap(r) > 0 for r in regions):
            owner = max(regions, key=overlap)
        else:
            above = [r for r in regions if r.span[1] <= top]
            owner = max(above, key=lambda r: r.span[1]) if above else min(regions, key=gap)
        owner.figures.append(figure)
