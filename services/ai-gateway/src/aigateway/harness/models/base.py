"""模型层的统一接口：所有模型都以"流式对话"的方式调用。"""

from __future__ import annotations

from collections.abc import AsyncIterator, Sequence
from dataclasses import dataclass, field, replace
from enum import StrEnum
from typing import Any, Literal, Protocol


class Tier(StrEnum):
    """模型档位：技能只声明档位，具体用哪个模型由配置决定（docs/tech/ai-gateway.md 4.2）。"""

    light = "light"
    reasoning = "reasoning"
    vision = "vision"
    # 第二意见：独立解题，核对备课得到的答案。要比备课更仔细（推理程度更高）；没配置时用 reasoning 档
    verify = "verify"
    # 别的科目按需出题的独立求解（practice/ondemand.py）：要比出题的模型强；没配置时用 verify 档，再没有用 reasoning 档
    solve = "solve"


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
        return ChatMessage.user_with_images(text, [image_data_url])

    @staticmethod
    def user_with_images(text: str, image_data_urls: Sequence[str]) -> ChatMessage:
        """图在前、文字在后；没有图就是一条普通的文字消息。"""
        if not image_data_urls:
            return ChatMessage.user(text)
        return ChatMessage(
            role="user",
            content=[
                *({"type": "image_url", "image_url": {"url": url}} for url in image_data_urls),
                {"type": "text", "text": text},
            ],
        )

    @property
    def has_images(self) -> bool:
        return isinstance(self.content, list) and any(
            part.get("type") == "image_url" for part in self.content
        )

    def without_images(self, note: str) -> ChatMessage:
        """去掉图片、保留文字（给不能看图的模型用）；note 说明这里原来有图，免得模型以为题目不完整。"""
        if not isinstance(self.content, list):
            return self
        texts = [p.get("text", "") for p in self.content if p.get("type") == "text"]
        dropped = sum(1 for p in self.content if p.get("type") == "image_url")
        if not dropped:
            return self
        return ChatMessage(
            role=self.role,
            content="\n".join([*texts, note]),
            tool_calls=self.tool_calls,
            tool_call_id=self.tool_call_id,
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
    reasoning_effort: str | None = None

    @property
    def has_images(self) -> bool:
        return any(m.has_images for m in self.messages)

    def without_images(self, note: str) -> ChatRequest:
        return replace(self, messages=[m.without_images(note) for m in self.messages])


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
    # 服务商给了才有，没给是 None。completion_tokens 里包含思考的 token，单独列出来才看得出一次等待是
    # 在"想"还是在"写"；cached_tokens 是输入里命中缓存的部分（0 = 报告了、但没命中）。
    reasoning_tokens: int | None = None
    cached_tokens: int | None = None
    # 从发出请求到收到第一个片段（含思考片段）/ 第一个正文片段，毫秒：排队 + 预填充 + 开始输出
    first_chunk_ms: float | None = None
    first_content_ms: float | None = None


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
