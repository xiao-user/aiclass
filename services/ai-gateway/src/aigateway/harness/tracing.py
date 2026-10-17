"""每次技能运行留下一条完整记录：模型、耗时、token、工具调用、策略命中。"""

from __future__ import annotations

import json
import logging
import time
import uuid
from dataclasses import asdict, dataclass, field
from typing import Any

log = logging.getLogger("aigateway.trace")


@dataclass
class Span:
    kind: str  # model / tool / guard / step
    name: str
    started_ms: float
    duration_ms: float = 0.0
    attrs: dict[str, Any] = field(default_factory=dict)


@dataclass
class Trace:
    skill: str
    request_id: str = ""
    session_id: str = ""
    trace_id: str = field(default_factory=lambda: uuid.uuid4().hex[:16])
    spans: list[Span] = field(default_factory=list)
    outcome: str = "ok"
    _start: float = field(default_factory=time.perf_counter, repr=False)

    def span(self, kind: str, name: str, **attrs: Any) -> _SpanTimer:
        return _SpanTimer(self, kind, name, attrs)

    def event(self, kind: str, name: str, **attrs: Any) -> None:
        self.spans.append(Span(kind, name, self._elapsed(), 0.0, attrs))

    def _elapsed(self) -> float:
        return round((time.perf_counter() - self._start) * 1000, 1)

    def finish(self, outcome: str = "ok") -> None:
        self.outcome = outcome
        record = asdict(self)
        record.pop("_start", None)
        record["total_ms"] = self._elapsed()
        log.info(json.dumps(record, ensure_ascii=False, default=str))


def record_usage(span: Span, usage: Any) -> None:
    """把一次模型调用的用量记进它的 span。`tokens` 是 [输入, 输出]（输出含思考）；
    服务商给了才有 `usage`：思考 / 缓存命中 token、首个片段 / 首个正文片段的毫秒数。"""
    span.attrs["tokens"] = [usage.prompt_tokens, usage.completion_tokens]
    detail = {
        key: value
        for key, value in (
            ("reasoning", usage.reasoning_tokens),
            ("cached", usage.cached_tokens),
            ("first_chunk_ms", usage.first_chunk_ms),
            ("first_content_ms", usage.first_content_ms),
        )
        if value is not None
    }
    if detail:
        span.attrs["usage"] = detail


class _SpanTimer:
    def __init__(self, trace: Trace, kind: str, name: str, attrs: dict[str, Any]) -> None:
        self._trace = trace
        self.span = Span(kind, name, trace._elapsed(), 0.0, attrs)

    def __enter__(self) -> Span:
        return self.span

    def __exit__(self, *exc: object) -> None:
        self.span.duration_ms = round(self._trace._elapsed() - self.span.started_ms, 1)
        if exc[0] is not None:
            self.span.attrs["error"] = repr(exc[1])
        self._trace.spans.append(self.span)
