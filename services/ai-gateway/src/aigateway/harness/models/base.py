"""模型层的统一接口：所有模型都以"流式对话"的方式调用。"""

from __future__ import annotations

from collections.abc import AsyncIterator
from dataclasses import dataclass, field
from enum import StrEnum
from typing import Any, Literal, Protocol


class Tier(StrEnum):
    """模型档位：技能只声明档位，具体用哪个模型由配置决定（docs/tech/ai-gateway.md 4.2）。"""

    light = "light"
    reasoning = "reasoning"
    vision = "vision"


@dataclass(frozen=True)
class ToolCall:
    id: str
    name: str
    arguments: str  # JSON 字符串


@dataclass
class ChatMessage:
    role: Literal["system", "user", "assistant", "tool"]
    # 字符串，或 OpenAI 格式的多段内容（文字 + 图片）
    content: str | list[dict[str, Any]] | None = None
    tool_calls: list[ToolCall] | None = None
    tool_call_id: str | None = None

    @staticmethod
    def system(text: str) -> ChatMessage:
        return ChatMessage(role="system", content=text)

    @staticmethod
    def user(text: str) -> ChatMessage:
        return ChatMessage(role="user", content=text)

    @staticmethod
    def user_with_image(text: str, image_data_url: str) -> ChatMessage:
        return ChatMessage(
            role="user",
            content=[
                {"type": "image_url", "image_url": {"url": image_data_url}},
                {"type": "text", "text": text},
            ],
        )

    def to_openai(self) -> dict[str, Any]:
        message: dict[str, Any] = {"role": self.role, "content": self.content}
        if self.tool_calls:
            message["tool_calls"] = [
                {
                    "id": call.id,
                    "type": "function",
                    "function": {"name": call.name, "arguments": call.arguments},
                }
                for call in self.tool_calls
            ]
        if self.tool_call_id:
            message["tool_call_id"] = self.tool_call_id
        return message


@dataclass
class ChatRequest:
    messages: list[ChatMessage]
    tools: list[dict[str, Any]] | None = None
    temperature: float = 0.3
    max_tokens: int | None = None
    json_mode: bool = False


# ---- 流式输出的片段 ----


@dataclass(frozen=True)
class TextDelta:
    text: str


@dataclass(frozen=True)
class ToolCallsReady:
    calls: list[ToolCall]


@dataclass(frozen=True)
class Usage:
    prompt_tokens: int
    completion_tokens: int


@dataclass(frozen=True)
class Finished:
    reason: str = "stop"


ModelChunk = TextDelta | ToolCallsReady | Usage | Finished


class ChatModel(Protocol):
    """一个可调用的模型。name 形如 "dashscope:qwen-plus"，用于日志和追踪。"""

    name: str

    def stream(self, request: ChatRequest) -> AsyncIterator[ModelChunk]: ...


class ModelUnavailableError(Exception):
    """该档位没有配置模型，或所有模型都调用失败。"""


@dataclass
class ModelCallStats:
    model: str = ""
    prompt_tokens: int = 0
    completion_tokens: int = 0
    tool_calls: list[str] = field(default_factory=list)
