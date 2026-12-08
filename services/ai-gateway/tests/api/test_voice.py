import base64
import io
import json
import wave
from functools import partial

import httpx
from pydantic import SecretStr

from aigateway.harness.models import ModelRouter
from aigateway.main import create_app

from .helpers import client_for
from .test_ops_api import TOKENS, bearer, secured

PATH = "/v1/voice/transcriptions"
MEDIA_URL = "http://host.docker.internal:18790"


def _wav(rate: int = 16_000) -> bytes:
    buffer = io.BytesIO()
    with wave.open(buffer, "wb") as writer:
        writer.setparams((1, 2, rate, 0, "NONE", ""))
        writer.writeframes(b"\0\0" * 80)
    return buffer.getvalue()


async def test_voice_uses_server_only_media_credential_and_validates_audio(settings, monkeypatch):
    settings = secured(
        settings,
        ocr_engine="fake",
        m1_ocr_url=MEDIA_URL,
        m1_ocr_token=SecretStr("media-test-secret"),
        m1_voice_enabled=True,
    )
    headers = {**bearer(TOKENS.split(",")[0].split(":")[1]), "content-type": "audio/wav"}
    calls = []

    async def respond(request: httpx.Request) -> httpx.Response:
        assert str(request.url) == MEDIA_URL + "/v1/voice/transcribe"
        assert request.headers["authorization"] == "Bearer media-test-secret"
        body = json.loads(await request.aread())
        assert body["language"] == "zh"
        assert base64.b64decode(body["audioBase64"]) == _wav()
        calls.append(request.method)
        if len(calls) == 1:
            return httpx.Response(200, json={"ok": True, "text": " 四 "})
        return httpx.Response(502, json={"detail": "internal failure"})

    app = create_app(settings, router=ModelRouter({}))
    monkeypatch.setattr(
        httpx, "AsyncClient", partial(httpx.AsyncClient, transport=httpx.MockTransport(respond))
    )
    async with client_for(app) as client:
        denied = await client.post(PATH, content=_wav())
        assert denied.status_code == 401
        invalid = await client.post(PATH, content=_wav(rate=8000), headers=headers)
        assert invalid.status_code == 422
        assert not calls
        result = await client.post(PATH + "?language=zh", content=_wav(), headers=headers)
        assert result.json() == {"text": "四"}
        assert result.headers["cache-control"] == "no-store"
        unavailable = await client.post(PATH + "?language=zh", content=_wav(), headers=headers)
        assert unavailable.status_code == 503
        assert "internal failure" not in unavailable.text
