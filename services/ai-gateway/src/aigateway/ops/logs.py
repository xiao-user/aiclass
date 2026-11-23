"""网关日志：每行一个 JSON（时间、级别、来源、请求号、客户端标签和附加字段），可选同时写进按天轮转的文件。

每个 HTTP 请求结束时记一行 `request`：方法、路径、状态码、总耗时、首字节耗时、客户端版本（X-App-Version）。
请求号取客户端带来的 X-Request-ID（没有就生成），响应头里带回去；请求里起的后台任务继承它，
所以一次讲题的模型调用记录（`aigateway.trace`）和那次请求能对上。
"""

from __future__ import annotations

import json
import logging
import re
import time
import uuid
from contextvars import ContextVar
from datetime import datetime
from logging.handlers import TimedRotatingFileHandler
from pathlib import Path
from typing import Any

from starlette.types import ASGIApp, Message, Receive, Scope, Send

from .context import client_label

request_id: ContextVar[str] = ContextVar("request_id", default="-")

TEXT_FORMAT = "%(asctime)s %(levelname)s %(name)s: %(message)s"
_RECORD_ATTRIBUTES = frozenset(vars(logging.makeLogRecord({}))) | {"message", "asctime"}
_OURS = "_aigateway_handler"
_HEADER_VALUE = re.compile(r"[^A-Za-z0-9._:+@/-]")

log = logging.getLogger("aigateway.request")


def extra_fields(record: logging.LogRecord) -> dict[str, Any]:
    return {
        key: value
        for key, value in vars(record).items()
        if key not in _RECORD_ATTRIBUTES and not key.startswith("_")
    }


def _context_fields() -> dict[str, str]:
    fields = {}
    if (current := request_id.get()) != "-":
        fields["request_id"] = current
    if (label := client_label.get()) != "-":
        fields["client"] = label
    return fields


class JsonFormatter(logging.Formatter):
    def format(self, record: logging.LogRecord) -> str:
        entry: dict[str, Any] = {
            "ts": datetime.fromtimestamp(record.created).isoformat(timespec="milliseconds"),
            "level": record.levelname,
            "logger": record.name,
            "msg": record.getMessage(),
            **_context_fields(),
            **extra_fields(record),
        }
        if record.exc_info:
            entry["exc"] = self.formatException(record.exc_info)
        return json.dumps(entry, ensure_ascii=False, default=str)


class TextFormatter(logging.Formatter):
    """给人在终端里看：老格式，附加字段用 JSON 跟在后面。"""

    def __init__(self) -> None:
        super().__init__(TEXT_FORMAT)

    def format(self, record: logging.LogRecord) -> str:
        line = super().format(record)
        fields = {**_context_fields(), **extra_fields(record)}
        return f"{line} {json.dumps(fields, ensure_ascii=False, default=str)}" if fields else line


def install(
    root: logging.Logger,
    *,
    level: str,
    style: str,
    file: Path | None,
    keep_days: int,
) -> None:
    """给 root 换上网关的 handler（重复调用只留最新一套），文件 handler 总是写 JSON。"""
    for handler in [h for h in root.handlers if getattr(h, _OURS, False)]:
        root.removeHandler(handler)
        handler.close()
    console = logging.StreamHandler()
    console.setFormatter(JsonFormatter() if style == "json" else TextFormatter())
    handlers: list[logging.Handler] = [console]
    if file is not None:
        file.parent.mkdir(parents=True, exist_ok=True)
        rotating = TimedRotatingFileHandler(
            file, when="midnight", backupCount=keep_days, encoding="utf-8"
        )
        rotating.setFormatter(JsonFormatter())
        handlers.append(rotating)
    for handler in handlers:
        setattr(handler, _OURS, True)
        root.addHandler(handler)
    root.setLevel(level.upper())


def configure(*, level: str, style: str, file: Path | None, keep_days: int) -> bool:
    """像 logging.basicConfig 一样：别人（测试框架）已经配过 root 就不动。返回配没配。"""
    root = logging.getLogger()
    if any(not getattr(handler, _OURS, False) for handler in root.handlers):
        return False
    install(root, level=level, style=style, file=file, keep_days=keep_days)
    formatter = root.handlers[0].formatter
    for name in ("uvicorn", "uvicorn.error"):
        for handler in logging.getLogger(name).handlers:
            handler.setFormatter(formatter)
    logging.getLogger("uvicorn.access").disabled = True
    return True


def _header(scope: Scope, name: bytes) -> str | None:
    for key, value in scope.get("headers") or ():
        if key == name:
            cleaned = _HEADER_VALUE.sub("", value.decode("latin-1"))[:64]
            return cleaned or None
    return None


class RequestLog:
    """纯 ASGI 中间件（不缓冲流式响应）：定请求号、在响应头里带回、请求结束记一行。"""

    def __init__(self, app: ASGIApp) -> None:
        self.app = app

    async def __call__(self, scope: Scope, receive: Receive, send: Send) -> None:
        if scope["type"] != "http":
            await self.app(scope, receive, send)
            return
        current = _header(scope, b"x-request-id") or uuid.uuid4().hex[:16]
        token = request_id.set(current)
        started = time.perf_counter()
        status = 500
        first_byte_ms: float | None = None

        async def send_with_id(message: Message) -> None:
            nonlocal status, first_byte_ms
            if message["type"] == "http.response.start":
                status = message["status"]
                first_byte_ms = round((time.perf_counter() - started) * 1000, 1)
                message = {
                    **message,
                    "headers": [*message.get("headers", []), (b"x-request-id", current.encode())],
                }
            await send(message)

        try:
            await self.app(scope, receive, send_with_id)
        finally:
            fields: dict[str, Any] = {
                "method": scope["method"],
                "path": scope["path"],
                "status": status,
                "ms": round((time.perf_counter() - started) * 1000, 1),
                "first_byte_ms": first_byte_ms,
            }
            if build := _header(scope, b"x-app-version"):
                fields["app"] = build
            log.log(logging.WARNING if status >= 500 else logging.INFO, "request", extra=fields)
            request_id.reset(token)
