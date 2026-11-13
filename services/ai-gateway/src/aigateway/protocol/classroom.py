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
    # choice：小写的选项 key；number / expression：标准答案的原样写法
    option: str | None = None
    text: str | None = None
    answer_label: str
    solution: str | None = None
    # corroborated：数据集自己的解析写了同样的结论；reference：没法印证，要老师确认（verified 以后接上运行时核验）
    answer_status: AnswerStatus


class KeysResponse(Wire):
    keys: list[AnswerKey]
    # 题号不存在、被屏蔽、或者没有标准答案的
    missing: list[str]
