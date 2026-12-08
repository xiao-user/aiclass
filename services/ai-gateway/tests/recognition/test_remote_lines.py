from functools import partial

import httpx
import numpy as np
import pytest
from pydantic import SecretStr

from aigateway.config import Settings
from aigateway.recognition.engines.base import EngineUnavailableError
from aigateway.recognition.engines.remote_lines import RemoteLineEngine
from aigateway.recognition.layout import TextLine

PAGE = np.full((80, 120, 3), 255, dtype=np.uint8)


def _install_transport(monkeypatch, callback):
    client = partial(httpx.AsyncClient, transport=httpx.MockTransport(callback))
    monkeypatch.setattr(httpx, "AsyncClient", client)


async def test_reads_m1_text_and_maps_polygons_to_page_coordinates(monkeypatch):
    async def respond(request):
        assert str(request.url) == "http://host.docker.internal:18790/v1/ocr/essay"
        assert request.headers["Authorization"] == "Bearer test-token"
        assert b'filename="page.jpg"' in await request.aread()
        return httpx.Response(
            200,
            json={
                "ok": True,
                "width": 120,
                "height": 80,
                "items": [
                    {"poly": [[-1, 12], [115, 10], [123, 28], [9, 29]], "text": " 3x + 2 = 11 "},
                    {"poly": [[0, 3], [0, 3], [0, 3], [0, 3]], "text": "invalid box"},
                ],
            },
        )

    _install_transport(monkeypatch, respond)
    engine = RemoteLineEngine("http://host.docker.internal:18790", "test-token")
    assert await engine.read_lines(PAGE) == [TextLine((0, 10, 120, 29), "3x + 2 = 11")]


@pytest.mark.parametrize(
    "status,payload",
    [
        (503, {}),
        (200, {"ok": True, "width": 60, "height": 40, "items": []}),
        (200, {"ok": True, "width": 120, "height": 80, "items": [{"text": "bad", "poly": []}]}),
    ],
)
async def test_remote_failure_is_reported_to_the_existing_fallback(monkeypatch, status, payload):
    _install_transport(monkeypatch, lambda request: httpx.Response(status, json=payload))
    with pytest.raises(EngineUnavailableError, match="M1 OCR"):
        await RemoteLineEngine("http://127.0.0.1:18790", "test-token").read_lines(PAGE)


@pytest.mark.parametrize(
    "url,token",
    [
        ("http://134.175.143.14:18790", "test-token"),
        ("https://name:password@example.test", "test-token"),
        ("https://example.test", ""),
    ],
)
def test_refuses_to_wire_insecure_or_incomplete_service_config(url, token):
    with pytest.raises(ValueError, match="M1_OCR"):
        RemoteLineEngine(url, token)


def test_ocr_can_use_a_read_only_credential_file(tmp_path):
    path = tmp_path / "ocr-token"
    settings = Settings(_env_file=None, m1_ocr_token=SecretStr("inline"))
    assert settings.m1_ocr_credential() == "inline"
    settings = settings.model_copy(update={"m1_ocr_token_file": path})
    with pytest.raises(ValueError, match="unreadable"):
        settings.m1_ocr_credential()
    path.write_text(" \n", encoding="utf-8")
    with pytest.raises(ValueError, match="empty"):
        settings.m1_ocr_credential()
    path.write_text("file-token\n", encoding="utf-8")
    path.chmod(0o400)
    assert settings.m1_ocr_credential() == "file-token"
