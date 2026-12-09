"""网关日志：一行一个 JSON，带请求号和客户端标签；每个请求记一行；文件 handler 写 JSON 且不重复安装。"""

import json
import logging

import pytest
from fastapi import FastAPI
from fastapi.responses import StreamingResponse

from aigateway.main import create_app
from aigateway.ops import client_label
from aigateway.ops.logs import (
    JsonFormatter,
    RequestLog,
    TextFormatter,
    configure,
    install,
    request_id,
)

from ..api.helpers import client_for


class Lines(logging.Handler):
    """在发出日志的那一刻格式化（请求号、标签这些上下文只在那时候有）。"""

    def __init__(self) -> None:
        super().__init__(logging.INFO)
        self.setFormatter(JsonFormatter())
        self.lines: list[dict] = []

    def emit(self, record: logging.LogRecord) -> None:
        self.lines.append(json.loads(self.format(record)))


@pytest.fixture
def lines():
    handler = Lines()
    logger = logging.getLogger("aigateway")
    previous = logger.level
    logger.addHandler(handler)
    logger.setLevel(logging.INFO)
    yield handler.lines
    logger.removeHandler(handler)
    logger.setLevel(previous)


def demo_app() -> FastAPI:
    app = FastAPI()
    app.add_middleware(RequestLog)

    @app.get("/ok")
    async def ok() -> dict:
        client_label.set("ipad-liu")
        logging.getLogger("aigateway.demo").info("inside", extra={"skill": "tutor.decide"})
        return {"ok": True}

    @app.get("/stream")
    async def stream() -> StreamingResponse:
        async def chunks():
            yield b"data: 1\n\n"
            yield b"data: 2\n\n"

        return StreamingResponse(chunks(), media_type="text/event-stream")

    @app.get("/boom")
    async def boom() -> dict:
        raise RuntimeError("boom")

    return app


def request_line(lines: list[dict]) -> dict:
    (line,) = [line for line in lines if line["logger"] == "aigateway.request"]
    return line


def test_json_lines_carry_the_request_id_client_and_extra_fields():
    record = logging.makeLogRecord(
        {"name": "aigateway.x", "levelname": "INFO", "msg": "hi %s", "args": ("there",), "n": 3}
    )
    tokens = request_id.set("r1"), client_label.set("ipad-liu")
    try:
        entry = json.loads(JsonFormatter().format(record))
    finally:
        request_id.reset(tokens[0])
        client_label.reset(tokens[1])

    assert entry["msg"] == "hi there"
    assert (entry["request_id"], entry["client"], entry["n"]) == ("r1", "ipad-liu", 3)
    assert {"ts", "level", "logger"} <= entry.keys()


def test_text_lines_keep_the_old_shape_with_fields_appended():
    record = logging.makeLogRecord(
        {"name": "aigateway", "levelname": "INFO", "msg": "gateway ready", "env": "dev"}
    )
    line = TextFormatter().format(record)
    assert " INFO aigateway: gateway ready " in line
    assert line.endswith('{"env": "dev"}')


def test_installing_twice_keeps_one_set_of_handlers_and_the_file_gets_json(tmp_path):
    logger = logging.getLogger("aigateway.tests.install")
    logger.propagate = False
    file = tmp_path / "logs" / "gateway.jsonl"
    try:
        for _ in range(2):
            install(logger, level="info", style="text", file=file, keep_days=3)
        assert len(logger.handlers) == 2
        logger.info("written", extra={"n": 1})
        entry = json.loads(file.read_text(encoding="utf-8").splitlines()[-1])
        assert (entry["msg"], entry["n"]) == ("written", 1)
    finally:
        for handler in list(logger.handlers):
            logger.removeHandler(handler)
            handler.close()


def test_logging_already_set_up_by_someone_else_is_left_alone():
    root = logging.getLogger()
    before = (list(root.handlers), root.level)
    assert root.handlers, "pytest 的日志插件应该已经挂上了 handler"

    assert configure(level="DEBUG", style="json", file=None, keep_days=1) is False

    assert (list(root.handlers), root.level) == before


async def test_a_request_id_from_the_client_is_echoed_and_attached_to_its_logs(lines):
    async with client_for(demo_app()) as client:
        response = await client.get(
            "/ok", headers={"X-Request-ID": "pad-7", "X-App-Version": "0.1.0+412.ab12cd34"}
        )

    assert response.headers["x-request-id"] == "pad-7"
    inside = next(line for line in lines if line["msg"] == "inside")
    assert (inside["request_id"], inside["skill"]) == ("pad-7", "tutor.decide")
    line = request_line(lines)
    assert line["request_id"] == "pad-7"
    assert line["client"] == "ipad-liu"
    assert (line["method"], line["path"], line["status"]) == ("GET", "/ok", 200)
    assert line["app"] == "0.1.0+412.ab12cd34"
    assert 0 <= line["first_byte_ms"] <= line["ms"]


async def test_a_missing_or_unsafe_request_id_is_replaced_or_cleaned(lines):
    async with client_for(demo_app()) as client:
        generated = await client.get("/ok")
        cleaned = await client.get("/ok", headers={"X-Request-ID": 'a b"c\\d'})

    assert len(generated.headers["x-request-id"]) == 16
    assert cleaned.headers["x-request-id"] == "abcd"


async def test_a_streamed_response_is_logged_once_when_it_ends(lines):
    async with client_for(demo_app()) as client:
        response = await client.get("/stream")

    assert response.text == "data: 1\n\ndata: 2\n\n"
    line = request_line(lines)
    assert (line["path"], line["status"]) == ("/stream", 200)


async def test_a_crashing_endpoint_is_logged_as_a_500_warning(lines):
    async with client_for(demo_app()) as client:
        with pytest.raises(RuntimeError):
            await client.get("/boom")

    line = request_line(lines)
    assert (line["status"], line["level"]) == (500, "WARNING")


async def test_the_gateway_answers_with_a_request_id(settings):
    async with client_for(create_app(settings)) as client:
        response = await client.get("/healthz")
    assert response.status_code == 200
    assert len(response.headers["x-request-id"]) == 16
