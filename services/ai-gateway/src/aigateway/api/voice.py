from __future__ import annotations

import asyncio
import base64
import io
import wave
from typing import TYPE_CHECKING, Annotated, Literal

import httpx
from fastapi import APIRouter, Depends, Request, Response
from pydantic import BaseModel, Field, ValidationError

from ..media_endpoint import media_origin
from .deps import get_container, rate_limit, rate_limit_heavy, require_auth
from .errors import ApiError

if TYPE_CHECKING:
    from ..main import Container

router = APIRouter(prefix="/v1/voice", dependencies=[Depends(require_auth), Depends(rate_limit)])
ContainerDep = Annotated["Container", Depends(get_container)]
Language = Literal["auto", "zh", "en", "ja", "ko", "yue"]
SAMPLE_RATE = 16_000
MAX_SECONDS = 120
MAX_UPLOAD = 44 + MAX_SECONDS * SAMPLE_RATE * 2


class Transcription(BaseModel):
    text: str = Field(max_length=12_000)


class _MediaReply(Transcription):
    ok: bool


async def _audio(request: Request) -> bytes:
    if request.headers.get("content-type", "").partition(";")[0] != "audio/wav":
        raise ApiError(415, "invalid_input", "需要 WAV 音频")
    raw = bytearray()
    async for chunk in request.stream():
        if len(raw) + len(chunk) > MAX_UPLOAD:
            raise ApiError(413, "invalid_input", "音频超过 120 秒")
        raw.extend(chunk)
    try:
        with wave.open(io.BytesIO(raw), "rb") as reader:
            if (
                reader.getnchannels() != 1
                or reader.getsampwidth() != 2
                or reader.getframerate() != SAMPLE_RATE
                or not 0 < reader.getnframes() <= MAX_SECONDS * SAMPLE_RATE
            ):
                raise ValueError
            pcm = reader.readframes(reader.getnframes())
            if len(pcm) != 2 * reader.getnframes():
                raise ValueError
    except (wave.Error, EOFError, ValueError):
        raise ApiError(422, "invalid_input", "需要 16 kHz、16 位、单声道 PCM WAV") from None
    buffer = io.BytesIO()
    with wave.open(buffer, "wb") as writer:
        writer.setparams((1, 2, SAMPLE_RATE, 0, "NONE", ""))
        writer.writeframes(pcm)
    return buffer.getvalue()


@router.post("/transcriptions", dependencies=[Depends(rate_limit_heavy)])
async def transcribe(
    request: Request, response: Response, container: ContainerDep, language: Language = "auto"
) -> Transcription:
    settings = container.settings
    if not settings.m1_voice_enabled:
        raise ApiError(503, "upstream_unavailable", "语音转写暂未启用")
    audio = await _audio(request)
    try:
        origin = media_origin(settings.m1_ocr_url)
        token = settings.m1_ocr_credential()
        if not token:
            raise ValueError
        async with (
            asyncio.timeout(35),
            httpx.AsyncClient(trust_env=False) as client,
            client.stream(
                "POST",
                f"{origin}/v1/voice/transcribe",
                headers={"Authorization": f"Bearer {token}"},
                json={"audioBase64": base64.b64encode(audio).decode("ascii"), "language": language},
            ) as upstream,
        ):
            upstream.raise_for_status()
            body = bytearray()
            async for chunk in upstream.aiter_bytes(chunk_size=16_384):
                if len(body) + len(chunk) > 65_536:
                    raise ValueError
                body.extend(chunk)
        result = _MediaReply.model_validate_json(body)
        if not result.ok:
            raise ValueError
    except (httpx.HTTPError, TimeoutError, ValidationError, ValueError):
        raise ApiError(503, "upstream_unavailable", "语音转写暂时不可用") from None
    response.headers["Cache-Control"] = "no-store"
    return Transcription(text=result.text.strip())
