"""答疑协议：开始请求和学情快照（ai-protocol.md 4.12）。学生输入、事件、内容块和讲题相同。"""

from __future__ import annotations

from typing import Annotated

from pydantic import Field, field_validator

from .base import ErrorCause, Grade, TextbookEdition, Wire
from .tutor import ConversationMessage, KnowledgeState

# 章级知识点有 31 个：快照最多一个章一条
MAX_CHAPTERS = 31


class MistakeSummary(Wire):
    """错题本里一个章级知识点还没掌握的错题：几道、错因各几道。没有题目文字。"""

    knowledge_point_id: str = Field(min_length=1, max_length=80)
    count: int = Field(ge=1, le=9999)
    causes: dict[ErrorCause, Annotated[int, Field(ge=0, le=9999)]] = Field(default_factory=dict)


class AskSelection(Wire):
    text: str = Field(min_length=1, max_length=2000)
    context_text: str = Field(default="", max_length=6000)
    source: str = Field(default="", max_length=120)


class ReadSelectionRequest(Wire):
    image_base64: str = Field(min_length=1, max_length=2_800_000)
    source: str = Field(default="", max_length=120)


class ReadSelectionResponse(Wire):
    text: str = Field(default="", max_length=2000)
    readable: bool


class AskContext(Wire):
    grade: Grade = Grade.grade7
    textbook: TextbookEdition = TextbookEdition.pep
    # 只列有作答证据的章级知识点（带客户端算的状态）
    knowledge_states: list[KnowledgeState] = Field(default_factory=list, max_length=MAX_CHAPTERS)
    mistakes: list[MistakeSummary] = Field(default_factory=list, max_length=MAX_CHAPTERS)
    selection: AskSelection | None = None
    conversation: list[ConversationMessage] = Field(default_factory=list, max_length=12)
    material: str = Field(default="", max_length=6000)


class StartAskRequest(Wire):
    session_id: str = Field(min_length=1, max_length=200)
    question: str = Field(min_length=1, max_length=4000)
    context: AskContext = AskContext()

    @field_validator("question")
    @classmethod
    def _not_blank(cls, value: str) -> str:
        value = value.strip()
        if not value:
            raise ValueError("question is blank")
        return value
