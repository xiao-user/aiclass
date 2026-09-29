"""OpenAI 兼容接口的模型：通义千问、DeepSeek、豆包、智谱、Kimi 等都提供这类接口。"""

from __future__ import annotations

from collections.abc import AsyncIterator
from typing import Any

from openai import AsyncOpenAI

from ...config import ProviderConfig
from .base import ChatRequest, Finished, ModelChunk, TextDelta, ToolCall, ToolCallsReady, Usage


class OpenAICompatibleModel:
    def __init__(self, provider: ProviderConfig, model: str, *, timeout_s: float) -> None:
        self.name = f"{provider.name}:{model}"
        self._model = model
        # 重试由路由层（换备用模型）负责，这里不重试
        self._client = AsyncOpenAI(
            base_url=provider.base_url,
            api_key=provider.api_key,
            timeout=timeout_s,
            max_retries=0,
        )

    async def stream(self, request: ChatRequest) -> AsyncIterator[ModelChunk]:
        kwargs: dict[str, Any] = {
            "model": self._model,
            "messages": [m.to_openai() for m in request.messages],
            "stream": True,
            "stream_options": {"include_usage": True},
            "temperature": request.temperature,
        }
        if request.max_tokens:
            kwargs["max_tokens"] = request.max_tokens
        if request.tools:
            kwargs["tools"] = request.tools
        if request.json_mode:
            kwargs["response_format"] = {"type": "json_object"}

        stream = await self._client.chat.completions.create(**kwargs)
        pending: dict[int, dict[str, str]] = {}
        async for chunk in stream:
            if chunk.usage:
                yield Usage(chunk.usage.prompt_tokens or 0, chunk.usage.completion_tokens or 0)
            for choice in chunk.choices:
                delta = choice.delta
                # 推理模型的思考过程（reasoning_content）不展示给学生，直接忽略
                if delta.content:
                    yield TextDelta(delta.content)
                for call in delta.tool_calls or []:
                    slot = pending.setdefault(call.index, {"id": "", "name": "", "arguments": ""})
                    if call.id:
                        slot["id"] = call.id
                    if call.function and call.function.name:
                        slot["name"] += call.function.name
                    if call.function and call.function.arguments:
                        slot["arguments"] += call.function.arguments
                if choice.finish_reason:
                    if pending:
                        yield ToolCallsReady(
                            [
                                ToolCall(
                                    id=s["id"] or f"call_{i}",
                                    name=s["name"],
                                    arguments=s["arguments"],
                                )
                                for i, s in sorted(pending.items())
                            ]
                        )
                        pending.clear()
                    yield Finished(choice.finish_reason)
