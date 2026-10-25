"""整页识题 SSE 信封（ai-protocol.md 3.1）。"""

from typing import Literal

from .base import Wire
from .problem import PageImage, RecognizedProblem, Region


class RecognitionEvent(Wire):
    recognition_id: str
    seq: int
    event: str


class PageEvent(RecognitionEvent):
    event: Literal["page"] = "page"
    page_revision: int
    page: PageImage | None = None
    width: int
    height: int


class ProblemEvent(RecognitionEvent):
    event: Literal["problem"] = "problem"
    page_revision: int
    item_id: str
    index: int
    problem: RecognizedProblem


class RegionItem(Wire):
    item_id: str
    index: int
    region: Region | None = None


class RegionsEvent(RecognitionEvent):
    event: Literal["regions"] = "regions"
    page_revision: int
    items: list[RegionItem]


class DoneEvent(RecognitionEvent):
    event: Literal["done"] = "done"
    count: int


class ErrorEvent(RecognitionEvent):
    event: Literal["error"] = "error"
    code: Literal["invalid_output", "engine_unavailable", "timeout", "recognition_failed"]
    message: str
    retryable: bool
    stage: Literal["read", "regions", "internal"]
    count: int
