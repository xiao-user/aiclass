"""课堂大屏取答案键（ai-protocol.md 4.14）。只给大屏令牌；学生端拿不到这个接口的任何东西。"""

from __future__ import annotations

from typing import Annotated, Literal

from pydantic import Field

from .base import Wire

AnswerStatus = Literal["corroborated", "verified", "reference"]


class KeysRequest(Wire):
    ids: list[Annotated[str, Field(max_length=64)]] = Field(min_length=1, max_length=50)


class AnswerKey(Wire):
    problem_id: str
    kind: Literal["choice", "number", "expression"]
    option: str | None = None
    text: str | None = None
    answer_label: str
    solution: str | None = None
    answer_status: AnswerStatus


class KeysResponse(Wire):
    keys: list[AnswerKey]
    missing: list[str]
