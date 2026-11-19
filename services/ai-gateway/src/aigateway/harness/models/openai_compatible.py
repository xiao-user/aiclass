"""OpenAI 兼容接口的模型：通义千问、DeepSeek、豆包、智谱、Kimi 等都提供这类接口。"""

from __future__ import annotations

import logging
import time
from collections.abc import AsyncIterator
from typing import Any

from openai import AsyncOpenAI

from ...config import ProviderConfig
from .base import ChatRequest, Finished, ModelChunk, TextDelta, ToolCall, ToolCallsReady, Usage

log = logging.getLogger(__name__)

THINKING_OFF: dict[str, dict[str, Any]] = {
    "zhipu": {"thinking": {"type": "disabled"}},
    "ark": {"thinking": {"type": "disabled"}},
    "dashscope": {"enable_thinking": False},
}

ALWAYS_THINKING: dict[str, tuple[str, ...]] = {"zhipu": ("glm-5.3",)}

LOWEST_EFFORT: dict[str, str] = {"zhipu": "low"}


class _Firsts:
    """请求发出后，第一个片段（含思考）和第一个正文片段各用了多少毫秒。"""

    def __init__(self) -> None:
        self._began = time.perf_counter()
        self.chunk: float | None = None
        self.content: float | None = None

    def see(self, delta: Any) -> None:
        now = (time.perf_counter() - self._began) * 1000
        if self.chunk is None and (
            delta.content or getattr(delta, "reasoning_content", None) or delta.tool_calls
        ):
            self.chunk = now
        if self.content is None and delta.content:
            self.content = now


def _usage(usage: Any, firsts: _Firsts) -> Usage:
    """服务商报告的用量。思考 token、缓存命中放在 *_details 里，不是每家都有：没有就是 None。"""
    reasoning = getattr(getattr(usage, "completion_tokens_details", None), "reasoning_tokens", None)
    cached = getattr(getattr(usage, "prompt_tokens_details", None), "cached_tokens", None)
    return Usage(
        usage.prompt_tokens or 0,
        usage.completion_tokens or 0,
        reasoning_tokens=reasoning,
        cached_tokens=cached,
        first_chunk_ms=None if firsts.chunk is None else round(firsts.chunk, 1),
        first_content_ms=None if firsts.content is None else round(firsts.content, 1),
    )


class OpenAICompatibleModel:
    def __init__(
        self,
        provider: ProviderConfig,
        model: str,
        *,
        timeout_s: float,
        thinking: bool = True,
        effort: str | None = None,
        accepts_images: bool = False,
    ) -> None:
        self.name = f"{provider.name}:{model}"
        self.accepts_images = accepts_images
        self._model = model
        extra: dict[str, Any] = {}
        if not thinking:
            if model.lower().startswith(ALWAYS_THINKING.get(provider.name, ())):
                effort = LOWEST_EFFORT.get(provider.name)
            else:
                extra |= THINKING_OFF.get(provider.name, {})
        if effort and provider.name in LOWEST_EFFORT:
            extra["reasoning_effort"] = effort
        self._extra_body = extra or None
        self._supports_effort = provider.name in LOWEST_EFFORT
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
        extra_body = dict(self._extra_body or {})
        if request.reasoning_effort and self._supports_effort:
            extra_body["reasoning_effort"] = request.reasoning_effort
        if extra_body:
            kwargs["extra_body"] = extra_body

        firsts = _Firsts()
        stream = await self._client.chat.completions.create(**kwargs)
        try:
            pending: dict[int, dict[str, str]] = {}
            async for chunk in stream:
                for choice in chunk.choices:
                    firsts.see(choice.delta)
                if chunk.usage:
                    yield _usage(chunk.usage, firsts)
                for choice in chunk.choices:
                    delta = choice.delta
                    if delta.content:
                        yield TextDelta(delta.content)
                    for call in delta.tool_calls or []:
                        slot = pending.setdefault(
                            call.index, {"id": "", "name": "", "arguments": ""}
                        )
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
        finally:
            try:
                await stream.close()
            except Exception as error:
                log.debug("closing the model stream failed: %r", error)
