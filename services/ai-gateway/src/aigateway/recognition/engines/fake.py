"""测试与演示用的引擎：返回预设的版面。"""

from __future__ import annotations

import json
from pathlib import Path

import numpy as np

from ..layout import LayoutBlock, PageLayout, TextLine
from .base import PageOrientation, blocks_from_paddle


class FakeLineEngine:
    """返回预设的文字行。"""

    name = "fake-lines"

    def __init__(self, lines: list[TextLine] | None = None) -> None:
        self.lines = lines or []
        self.calls = 0

    async def read_lines(self, image: np.ndarray) -> list[TextLine]:
        self.calls += 1
        return list(self.lines)


class FakeOrientationEngine:
    """返回预设的朝向。"""

    name = "fake-orientation"

    def __init__(self, degrees: int = 0, confidence: float = 0.95) -> None:
        self.found = PageOrientation(degrees, confidence)
        self.calls = 0

    async def read_orientation(self, image: np.ndarray) -> PageOrientation:
        self.calls += 1
        return self.found


class FakeEngine:
    name = "fake"

    def __init__(self, blocks: list[LayoutBlock] | None = None) -> None:
        self.blocks = blocks or []
        self.calls: list[bool] = []

    @classmethod
    def from_paddle_fixture(cls, path: Path) -> FakeEngine:
        data = json.loads(path.read_text("utf-8"))
        return cls(blocks_from_paddle(data["blocks"]))

    async def analyze(self, image: np.ndarray, *, rectify: bool) -> PageLayout:
        self.calls.append(rectify)
        return PageLayout(image=image, blocks=list(self.blocks), engine=self.name)
