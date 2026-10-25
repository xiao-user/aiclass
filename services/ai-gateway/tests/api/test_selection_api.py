import asyncio
import base64
import json
import random
import struct
from io import BytesIO

import pytest
from PIL import Image

from aigateway.ask.selection import decode_image
from aigateway.harness.models import ModelRouter, ScriptedModel, Tier
from aigateway.harness.models.base import Finished, TextDelta, Usage
from aigateway.main import create_app

from .helpers import client_for


def png():
    out = BytesIO()
    Image.new("RGB", (32, 32), "white").save(out, format="PNG")
    return base64.b64encode(out.getvalue()).decode()


@pytest.mark.parametrize("value", ["not base64", base64.b64encode(b"not an image").decode()])
def test_non_images_are_rejected(value):
    with pytest.raises(ValueError):
        decode_image(value)


@pytest.mark.asyncio
async def test_selection_is_read_by_vision_without_solving(settings):
    model = ScriptedModel([json.dumps({"text": "x + 3", "readable": True})])
    app = create_app(settings, router=ModelRouter({Tier.vision: [model]}))
    async with client_for(app) as client:
        response = await client.post(
            "/v1/ask/selections/read", json={"imageBase64": png(), "source": "/practice/session"}
        )
    assert response.status_code == 200
    assert response.json() == {"text": "x + 3", "readable": True}
    assert model.requests[0].has_images
    assert not model.requests[0].tools
    assert "不解答" in model.requests[0].messages[0].content
    assert "$...$" in str(model.requests[0].messages)
    assert "$$...$$" in str(model.requests[0].messages)


@pytest.mark.asyncio
async def test_unreadable_selection_does_not_invent_content(settings):
    model = ScriptedModel([json.dumps({"text": "uncertain", "readable": False})])
    app = create_app(settings, router=ModelRouter({Tier.vision: [model]}))
    async with client_for(app) as client:
        response = await client.post("/v1/ask/selections/read", json={"imageBase64": png()})
    assert response.json() == {"text": "", "readable": False}


@pytest.mark.asyncio
async def test_missing_vision_returns_failure_instead_of_fake_reading(settings):
    app = create_app(settings, router=ModelRouter({}))
    async with client_for(app) as client:
        response = await client.post("/v1/ask/selections/read", json={"imageBase64": png()})
    assert response.status_code == 503


def png_bytes() -> bytes:
    out = BytesIO()
    Image.new("RGB", (64, 64), "white").save(out, format="PNG")
    return out.getvalue()


def chunks(data: bytes):
    """PNG 的数据块：(起点, 长度, 类型)。"""
    pos = 8
    while pos < len(data):
        size = struct.unpack(">I", data[pos : pos + 4])[0]
        yield pos, size, data[pos + 4 : pos + 8]
        pos += 12 + size


def flip_idat_checksum(data: bytes) -> bytes:
    """只改 IDAT 块的校验和，别的都不动（传输中错一位的典型样子）。"""
    out = bytearray(data)
    for pos, size, kind in chunks(data):
        if kind == b"IDAT":
            out[pos + 8 + size] ^= 0x01
            break
    return bytes(out)


def drop_idat(data: bytes) -> bytes:
    out = bytearray(data[:8])
    for pos, size, kind in chunks(data):
        if kind != b"IDAT":
            out += data[pos : pos + 12 + size]
    return bytes(out)


DAMAGED = {
    "checksum-flipped": flip_idat_checksum(png_bytes()),
    "idat-missing": drop_idat(png_bytes()),
}


@pytest.mark.parametrize("name", DAMAGED)
def test_damaged_png_is_an_invalid_image_not_a_crash(name):
    """Pillow 对损坏的文件会抛 SyntaxError、IndexError……：一律是 ValueError，接口才返回 422。"""
    with pytest.raises(ValueError):
        decode_image(base64.b64encode(DAMAGED[name]).decode())


@pytest.mark.parametrize("name", DAMAGED)
@pytest.mark.asyncio
async def test_damaged_png_gets_422_and_never_reaches_the_model(settings, name):
    model = ScriptedModel([json.dumps({"text": "x", "readable": True})])
    app = create_app(settings, router=ModelRouter({Tier.vision: [model]}))
    async with client_for(app) as client:
        response = await client.post(
            "/v1/ask/selections/read",
            json={"imageBase64": base64.b64encode(DAMAGED[name]).decode(), "source": "/x"},
        )
    assert response.status_code == 422
    assert not model.requests


def test_randomly_damaged_images_only_ever_raise_value_error():
    """固定种子的小模糊测试：随机翻位、插入、清零之后，解码要么放行要么 ValueError，不能是别的异常。"""
    rng = random.Random(20261024)
    base = png_bytes()
    rejected = 0
    for _ in range(300):
        data = bytearray(base)
        kind = rng.choice(["flip", "insert", "zero"])
        at = rng.randrange(len(data))
        if kind == "flip":
            data[at] ^= 1 << rng.randrange(8)
        elif kind == "insert":
            data[at:at] = bytes(rng.randrange(256) for _ in range(rng.randrange(1, 9)))
        else:
            end = min(len(data), at + rng.randrange(1, 17))
            data[at:end] = bytes(end - at)
        try:
            assert decode_image(base64.b64encode(bytes(data)).decode()).startswith("data:image/")
        except ValueError:
            rejected += 1
    assert rejected > 0, "测试没有真的损坏到文件"


class SlowVision:
    """读图要很久的假视觉模型，只用于超时测试。"""

    name = "slow:test"

    def __init__(self, seconds: float) -> None:
        self.seconds = seconds
        self.requests = []

    async def stream(self, request):
        self.requests.append(request)
        await asyncio.sleep(self.seconds)
        yield TextDelta(json.dumps({"text": "x + 3", "readable": True}))
        yield Usage(prompt_tokens=1, completion_tokens=1)
        yield Finished("stop")


@pytest.mark.asyncio
async def test_a_stuck_reading_gives_up_with_503(settings, monkeypatch):
    """读图最多等 25 秒：模型卡住时客户端拿到失败，不会一直挂着（测试里把 25 秒缩短后验证）。"""
    real_wait_for = asyncio.wait_for

    def short(awaitable, timeout=None):
        return real_wait_for(awaitable, 0.05 if timeout == 25 else timeout)

    monkeypatch.setattr(asyncio, "wait_for", short)
    slow = SlowVision(2)
    app = create_app(settings, router=ModelRouter({Tier.vision: [slow]}))
    async with client_for(app) as client:
        response = await client.post("/v1/ask/selections/read", json={"imageBase64": png()})
    assert response.status_code == 503
    assert slow.requests, "请求确实到了模型这一步，不是被别的原因拒绝的"
