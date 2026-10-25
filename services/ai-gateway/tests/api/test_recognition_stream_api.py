"""直接驱动 ASGI 收发，验证每帧在模型结束前到达；不使用会缓冲整流的 HTTPX transport。"""

import asyncio
import json
from contextlib import asynccontextmanager
from pathlib import Path

import httpx
import pytest
from pydantic import ValidationError

from aigateway.api.sse import encode, with_heartbeat
from aigateway.config import Settings
from aigateway.harness import SkillError
from aigateway.harness.models import ModelRouter, Tier
from aigateway.main import create_app
from aigateway.protocol.base import Grade
from aigateway.protocol.problem import RecognizedProblem
from aigateway.protocol.recognition import DoneEvent
from aigateway.protocol.tutor import TutorContext
from aigateway.recognition.engines import FakeEngine, FakeLineEngine, FakeOrientationEngine
from aigateway.recognition.imaging import decode
from aigateway.recognition.layout import LayoutBlock
from aigateway.tutor.planning import plan_key
from aigateway.tutor.service import TutorService

from ..recognition.test_service import FIRST_STEM, photo
from ..recognition.test_stream import LinesGate, ReadGate, question, take, vlm_service
from .helpers import client_for, parse_sse


@asynccontextmanager
async def asgi_stream(app, *, image=None, data=None, headers=None):
    request = httpx.Request(
        "POST",
        "http://gateway/v1/recognitions/stream",
        files={"image": ("page.png", photo() if image is None else image, "image/png")},
        data=data or {},
        headers=headers,
    )
    body = request.read()
    received = False
    disconnected = asyncio.Event()
    messages = asyncio.Queue()

    async def receive():
        nonlocal received
        if not received:
            received = True
            return {"type": "http.request", "body": body, "more_body": False}
        await disconnected.wait()
        return {"type": "http.disconnect"}

    async def send(message):
        messages.put_nowait(message)

    scope = {
        "type": "http",
        "asgi": {"version": "3.0", "spec_version": "2.3"},
        "http_version": "1.1",
        "method": "POST",
        "scheme": "http",
        "path": "/v1/recognitions/stream",
        "raw_path": b"/v1/recognitions/stream",
        "query_string": b"",
        "root_path": "",
        "headers": [(key.lower(), value) for key, value in request.headers.raw],
        "client": ("127.0.0.1", 123),
        "server": ("gateway", 80),
    }
    task = asyncio.create_task(app(scope, receive, send))
    try:
        start = await take(messages)
        assert start["type"] == "http.response.start"
        yield start, messages
    finally:
        disconnected.set()
        try:
            await asyncio.wait_for(task, 2)
        finally:
            task.cancel()
            await asyncio.gather(task, return_exceptions=True)


async def frame(messages):
    message = await take(messages)
    assert message["type"] == "http.response.body"
    return message["body"]


def streaming_app(settings, model=None, lines=None):
    # 明确注入假文字行/朝向引擎，不让新测试探测并加载真实 PaddleOCR。
    return create_app(
        settings.model_copy(update={"ocr_engine": "vlm"}),
        router=ModelRouter({Tier.vision: [model]} if model else {}),
        engine=FakeEngine(),
        lines=lines or FakeLineEngine(),
        orientation=FakeOrientationEngine(),
    )


async def test_asgi_receives_each_problem_before_the_model_and_lines_finish(settings):
    model, lines = ReadGate([question(), question(1)]), LinesGate()
    app = streaming_app(settings, model, lines)
    async with asgi_stream(app, data={"grade": "grade7", "textbook": "bnu"}) as (start, messages):
        assert start["status"] == 200
        headers = dict(start["headers"])
        assert headers[b"content-type"].startswith(b"text/event-stream")
        assert headers[b"cache-control"] == b"no-cache"
        assert headers[b"x-accel-buffering"] == b"no" and headers[b"x-aigc"] == b"1"
        events = []
        for name in ("page", "problem", "problem"):
            text = (await frame(messages)).decode()
            parsed = parse_sse(text)
            assert len(parsed) == 1 and parsed[0][0] == name == parsed[0][1]["event"]
            events.extend(parsed)
        assert not model.release.is_set() and not lines.closed.is_set()
        model.release.set()
        await asyncio.wait_for(model.closed.wait(), 2)
        lines.release.set()
        for name in ("regions", "done"):
            parsed = parse_sse((await frame(messages)).decode())
            assert parsed[0][0] == name == parsed[0][1]["event"]
            events.extend(parsed)
        assert [data["seq"] for _, data in events] == [1, 2, 3, 4, 5]
        assert events[-1][1]["count"] == 2


@pytest.mark.parametrize(
    ("case", "status"),
    [
        ("auth", 401),
        ("large", 413),
        ("empty", 422),
        ("decode", 422),
        ("single", 422),
        ("textbook", 422),
        ("disabled", 404),
        ("budget", 429),
        ("normal_limit", 429),
        ("heavy_limit", 429),
    ],
)
async def test_http_errors_are_json_before_sse_headers(settings, case, status):
    updates, image, data = {}, photo(), {}
    if case == "auth":
        updates = {"auth_mode": "token", "auth_tokens": "pad:aaaaaaaaaaaaaaaa"}
    elif case == "large":
        image = b"x" * (10 * 1024 * 1024 + 1)
    elif case == "empty":
        image = b""
    elif case == "decode":
        image = b"this is not an image"
    elif case == "single":
        data = {"mode": "single"}
    elif case == "textbook":
        data = {"textbook": "invalid"}
    elif case == "disabled":
        updates = {"recognition_stream": False}
    elif case == "budget":
        updates = {"daily_token_budget": 1}
    elif case == "normal_limit":
        updates = {"rate_limit_per_min": 1}
    elif case == "heavy_limit":
        updates = {"rate_limit_heavy_per_min": 1}
    app = create_app(
        settings.model_copy(update=updates), router=ModelRouter({}), engine=FakeEngine()
    )
    if case == "budget":
        app.state.container.usage.record(tier="light", model="test:m", prompt=1, completion=1, ms=1)
    if case in ("normal_limit", "heavy_limit"):
        assert (
            app.state.container.limiter.hit(
                "dev", "normal" if case == "normal_limit" else "heavy", 1
            )
            is None
        )
    async with asgi_stream(app, image=image, data=data) as (start, messages):
        assert start["status"] == status
        headers = dict(start["headers"])
        assert headers[b"content-type"].startswith(b"application/json")
        body = json.loads(await frame(messages))
        assert "error" in body and "code" in body["error"]
        if status == 429:
            assert int(headers[b"retry-after"]) >= 1


@pytest.mark.parametrize("case", ["heavy_limit", "budget"])
async def test_disabled_stream_answers_404_before_limits_and_budget(settings, case):
    updates = {"recognition_stream": False}
    updates.update({"rate_limit_heavy_per_min": 1} if case == "heavy_limit" else {})
    updates.update({"daily_token_budget": 1} if case == "budget" else {})
    app = create_app(
        settings.model_copy(update=updates), router=ModelRouter({}), engine=FakeEngine()
    )
    if case == "budget":
        app.state.container.usage.record(tier="light", model="test:m", prompt=1, completion=1, ms=1)
    for _ in range(2):  # 第二次也要是 404：第一次没有占掉重度限流的名额
        async with asgi_stream(app) as (start, messages):
            assert start["status"] == 404
            assert json.loads(await frame(messages))["error"]["code"] == "not_found"


async def test_disabled_stream_leaves_legacy_route_available(settings):
    app = create_app(
        settings.model_copy(update={"recognition_stream": False}),
        router=ModelRouter({}),
        engine=FakeEngine(),
    )
    async with client_for(app) as client:
        response = await client.post("/v1/recognitions", files={"image": ("p.png", photo())})
    assert response.status_code == 200 and response.content == b'{"problems":[]}'


@pytest.mark.parametrize("close_on", ["page", "problem", "heartbeat", "done"])
async def test_asgi_disconnect_closes_upstream_even_with_pending_heartbeat_anext(
    settings, close_on
):
    model, lines = ReadGate([question()]), LinesGate()
    app = streaming_app(settings.model_copy(update={"heartbeat_s": 0.001}), model, lines)
    if close_on == "done":
        model.release.set()
        lines.release.set()
    async with asgi_stream(app) as (_, messages):
        while True:
            text = await frame(messages)
            if (close_on == "heartbeat" and text == b": ping\n\n") or text.startswith(
                f"event: {close_on}\n".encode()
            ):
                break
            assert text
    if close_on != "page":
        assert model.closed.is_set() and lines.closed.is_set()
    assert not [
        t for t in asyncio.all_tasks() if t.get_name().startswith("recognition-") and not t.done()
    ]


async def test_heartbeat_does_not_extend_absolute_deadline(settings):
    model = ReadGate([])
    app = streaming_app(settings.model_copy(update={"heartbeat_s": 0.001}), model)
    loop, original = asyncio.get_running_loop(), asyncio.get_running_loop().time
    async with asgi_stream(app) as (_, messages):
        assert parse_sse((await frame(messages)).decode())[0][0] == "page"
        assert await frame(messages) == b": ping\n\n"
        try:
            loop.time = lambda: original() + 100
            while True:
                text = await frame(messages)
                if text != b": ping\n\n":
                    break
            event, data = parse_sse(text.decode())[0]
            assert event == "error" and data["code"] == "timeout" and data["count"] == 0
        finally:
            loop.time = original
    assert model.closed.is_set()


@pytest.mark.parametrize("textbook", [None, "pep", "bnu", "ecnu"])
async def test_new_and_legacy_prefetch_use_real_plan_key_with_frozen_textbook(
    settings, monkeypatch, textbook
):
    calls = []

    def prepare(self, problem, grade, context=None):
        calls.append((problem, grade, context))
        return True

    monkeypatch.setattr(TutorService, "prepare", prepare)
    app = create_app(
        settings,
        router=ModelRouter({}),
        engine=FakeEngine(
            [
                LayoutBlock("text", (10, 10, 180, 50), FIRST_STEM),
            ]
        ),
    )
    data = {"grade": "grade8", **({"textbook": textbook} if textbook else {})}
    async with client_for(app) as client:
        old = await client.post("/v1/recognitions", files={"image": ("p.png", photo())}, data=data)
    assert old.status_code == 200
    async with asgi_stream(app, data=data) as (_, messages):
        while True:
            parsed = parse_sse((await frame(messages)).decode())
            if parsed and parsed[0][0] == "problem":
                new = RecognizedProblem.model_validate(parsed[0][1]["problem"])
            if parsed and parsed[0][0] == "done":
                break
    assert len(calls) == 2
    expected_context = TutorContext(textbook=textbook or "pep")
    final_old = RecognizedProblem.model_validate(old.json()["problems"][0])
    keys = []
    for (problem, grade, context), final in zip(calls, (final_old, new), strict=True):
        assert grade == Grade.grade8 and context == expected_context
        assert context.weak_knowledge_point_ids == []
        warm_key = plan_key(problem, grade, context)
        assert warm_key == plan_key(final, grade, expected_context)
        assert warm_key == plan_key(
            final.model_copy(update={"knowledge_point_ids": ["changed"]}), grade, expected_context
        )
        alternate = TutorContext(textbook="bnu" if textbook in (None, "pep") else "pep")
        assert warm_key != plan_key(final, grade, alternate)
        keys.append(warm_key)
    assert keys[0] == keys[1]


def test_stream_configuration_defaults_and_minimum():
    settings = Settings(_env_file=None)
    assert settings.recognition_stream is True
    assert settings.recognition_deadline_s == 90
    assert settings.recognition_classify_concurrency == 3
    with pytest.raises(ValidationError):
        Settings(_env_file=None, recognition_classify_concurrency=0)


async def test_encoder_accepts_a_structural_event_and_closes_pending_anext():
    class Event:
        event = "custom"

        def to_wire(self):
            return {"event": self.event, "内容": "测试"}

    assert encode(Event()) == 'event: custom\ndata: {"event":"custom","内容":"测试"}\n\n'.encode()
    started, closed = asyncio.Event(), asyncio.Event()

    async def events():
        try:
            started.set()
            await asyncio.Event().wait()
            yield Event()
        finally:
            closed.set()

    stream = with_heartbeat(events(), 0)
    assert await anext(stream) == b": ping\n\n"
    await started.wait()
    await stream.aclose()
    assert closed.is_set()
    assert encode(DoneEvent(recognition_id="rec_x", seq=1, count=0)).startswith(b"event: done\n")


@pytest.mark.parametrize("partial", [False, True])
async def test_s3_fixture_stream_is_generated_by_the_online_encoder(tmp_path, monkeypatch, partial):
    monkeypatch.setattr("secrets.token_hex", lambda n: "a" * (2 * n))
    model = ReadGate([question(), question(1)], tail=SkillError("truncated") if partial else "]}")
    service = vlm_service(tmp_path, model)
    frames = []
    async for event in service.recognize_stream(decode(photo()), grade=Grade.grade7):
        frames.append(encode(event))
        if event.event == "problem" and event.index == 1:
            model.release.set()
    expected = (
        Path(__file__).parents[1]
        / "fixtures"
        / "recognition_stream"
        / ("partial_error.sse" if partial else "success.sse")
    )
    assert b"".join(frames) == expected.read_bytes()
