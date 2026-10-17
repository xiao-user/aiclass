"""按预设脚本回复的假模型：测试、离线演示时使用，也记录收到的每一次请求。"""

from __future__ import annotations

import asyncio
from collections.abc import AsyncIterator, Mapping, Sequence
from dataclasses import dataclass, field

from .base import ChatRequest, Finished, ModelChunk, TextDelta, ToolCall, ToolCallsReady, Usage


@dataclass
class ScriptedReply:
    text: str = ""
    tool_calls: list[ToolCall] = field(default_factory=list)
    # 每个片段的字数，模拟流式输出
    chunk_size: int = 4
    fail: Exception | None = None
    # 测试用：这次调用报告的用量（含思考 / 缓存 token、首字时间）；不给就是只有输入输出的默认值
    usage: Usage | None = None


Replies = Sequence[ScriptedReply | str]


class ScriptedModel:
    """replies 可以是一个队列；也可以按系统指令分流：{指令中的关键词: 队列}。
    多个技能并发调用同一个档位时（例如备课和独立解题），分流能保证各拿各的回复。"""

    def __init__(
        self, replies: Replies | Mapping[str, Replies], name: str = "scripted:test"
    ) -> None:
        self.name = name
        routes = replies if isinstance(replies, Mapping) else {"": replies}
        self._queues = {
            key: [r if isinstance(r, ScriptedReply) else ScriptedReply(text=r) for r in queue]
            for key, queue in routes.items()
        }
        self.requests: list[ChatRequest] = []

    def _queue(self, request: ChatRequest) -> list[ScriptedReply]:
        system = next(
            (
                m.content
                for m in request.messages
                if m.role == "system" and isinstance(m.content, str)
            ),
            "",
        )
        for key, queue in self._queues.items():
            if key and key in system:
                return queue
        return self._queues.get("", [])

    async def stream(self, request: ChatRequest) -> AsyncIterator[ModelChunk]:
        self.requests.append(request)
        queue = self._queue(request)
        if not queue:
            raise AssertionError(f"{self.name}: no scripted reply left")
        reply = queue.pop(0)
        if reply.fail:
            raise reply.fail
        if reply.tool_calls:
            yield ToolCallsReady(reply.tool_calls)
            yield Finished("tool_calls")
            return
        for i in range(0, len(reply.text), reply.chunk_size):
            await asyncio.sleep(0)
            yield TextDelta(reply.text[i : i + reply.chunk_size])
        yield reply.usage or Usage(prompt_tokens=10, completion_tokens=len(reply.text))
        yield Finished("stop")
