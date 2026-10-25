"""SSE 输出（ai-protocol.md §1、4.3）：event 行是事件名，data 行是 JSON；空闲时每隔一段时间发心跳。

客户端断开时 Starlette 会取消这个生成器：先取消正在等待的事件，再关闭上游生成器，
让讲题服务的 finally（释放会话锁等）正常执行。
"""

from __future__ import annotations

import asyncio
import contextlib
import json
from collections.abc import AsyncIterator
from typing import Any, Protocol

from fastapi.responses import StreamingResponse


class SseEvent(Protocol):
    event: str

    def to_wire(self) -> dict[str, Any]: ...


HEADERS = {
    "Cache-Control": "no-cache",
    "X-Accel-Buffering": "no",  # 关闭 Nginx 缓冲，逐条推送
    "X-AIGC": "1",  # AI 生成内容的隐式标识
}


def encode(event: SseEvent) -> bytes:
    data = json.dumps(event.to_wire(), ensure_ascii=False, separators=(",", ":"))
    return f"event: {event.event}\ndata: {data}\n\n".encode()


async def with_heartbeat(
    events: AsyncIterator[SseEvent], heartbeat_s: float
) -> AsyncIterator[bytes]:
    iterator = aiter(events)
    pending: asyncio.Future[SseEvent] | None = None
    try:
        while True:
            if pending is None:
                pending = asyncio.ensure_future(anext(iterator))
            done, _ = await asyncio.wait({pending}, timeout=heartbeat_s)
            if not done:
                yield b": ping\n\n"
                continue
            finished, pending = pending, None
            try:
                event = finished.result()
            except StopAsyncIteration:
                break
            yield encode(event)
    finally:
        if pending is not None and not pending.done():
            pending.cancel()
            with contextlib.suppress(asyncio.CancelledError, StopAsyncIteration):
                await pending
        close = getattr(iterator, "aclose", None)
        if close is not None:
            with contextlib.suppress(RuntimeError):
                await close()


def sse_response(events: AsyncIterator[SseEvent], heartbeat_s: float) -> StreamingResponse:
    return StreamingResponse(
        with_heartbeat(events, heartbeat_s), media_type="text/event-stream", headers=HEADERS
    )
