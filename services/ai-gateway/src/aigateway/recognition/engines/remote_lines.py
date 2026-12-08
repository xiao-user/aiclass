from __future__ import annotations

import asyncio

import httpx
import numpy as np
from pydantic import BaseModel, Field, FiniteFloat, PositiveInt, ValidationError

from ...media_endpoint import media_origin
from ..imaging import encode_jpeg
from ..layout import TextLine
from .base import EngineUnavailableError


class _OCRLine(BaseModel):
    text: str = Field(max_length=4096)
    poly: list[tuple[FiniteFloat, FiniteFloat]] = Field(min_length=4, max_length=4)


class _OCRReply(BaseModel):
    ok: bool
    width: PositiveInt
    height: PositiveInt
    items: list[_OCRLine] = Field(max_length=3000)


class RemoteLineEngine:
    name = "m1-ocr"

    def __init__(self, base_url: str, token: str) -> None:
        if not token.strip():
            raise ValueError("M1_OCR_TOKEN is required with M1_OCR_URL")
        self._endpoint = media_origin(base_url) + "/v1/ocr/essay"
        self._token = token.strip()

    async def read_lines(self, image: np.ndarray) -> list[TextLine]:
        payload = await asyncio.to_thread(encode_jpeg, image)
        if len(payload) > 8 * 1024 * 1024:
            raise EngineUnavailableError("M1 OCR image exceeds its upload limit")
        try:
            async with asyncio.timeout(5), httpx.AsyncClient(trust_env=False) as client:
                async with client.stream(
                    "POST",
                    self._endpoint,
                    headers={"Authorization": f"Bearer {self._token}"},
                    files={"file": ("page.jpg", payload, "image/jpeg")},
                    data={"lang": "ch"},
                ) as response:
                    response.raise_for_status()
                    body = bytearray()
                    async for chunk in response.aiter_bytes(chunk_size=65536):
                        if len(body) + len(chunk) > 2 * 1024 * 1024:
                            raise EngineUnavailableError("M1 OCR response exceeds its size limit")
                        body.extend(chunk)
                result = _OCRReply.model_validate_json(body)
        except (httpx.HTTPError, TimeoutError, ValidationError):
            raise EngineUnavailableError(
                "M1 OCR request failed or returned an invalid response"
            ) from None

        height, width = image.shape[:2]
        if not result.ok or (result.width, result.height) != (width, height):
            raise EngineUnavailableError("M1 OCR returned incompatible image coordinates")
        lines = []
        for item in result.items:
            x, y = zip(*item.poly, strict=True)
            x0, y0 = max(0.0, min(x)), max(0.0, min(y))
            x1, y1 = min(float(width), max(x)), min(float(height), max(y))
            if x0 < x1 and y0 < y1 and item.text.strip():
                lines.append(TextLine((x0, y0, x1, y1), item.text.strip()))
        return lines
