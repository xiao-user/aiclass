"""错误响应：{"error": {"code": ..., "message": ...}}（ai-protocol.md §5）。"""

from __future__ import annotations

import math

from fastapi import FastAPI, Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse

from ..recognition.engines.base import EngineUnavailableError
from ..recognition.imaging import InvalidImageError


class ApiError(Exception):
    def __init__(
        self, status: int, code: str, message: str, headers: dict[str, str] | None = None
    ) -> None:
        super().__init__(message)
        self.status = status
        self.code = code
        self.message = message
        self.headers = headers


def error_body(code: str, message: str) -> dict:
    return {"error": {"code": code, "message": message}}


def rate_limited(wait_s: float, message: str) -> ApiError:
    """429：按 Retry-After 稍后重试（ai-protocol.md §5）。"""
    return ApiError(429, "rate_limited", message, {"Retry-After": str(max(1, math.ceil(wait_s)))})


def install_error_handlers(app: FastAPI) -> None:
    @app.exception_handler(ApiError)
    async def _api_error(_: Request, error: ApiError) -> JSONResponse:
        return JSONResponse(
            error_body(error.code, error.message), status_code=error.status, headers=error.headers
        )

    @app.exception_handler(RequestValidationError)
    async def _invalid(_: Request, error: RequestValidationError) -> JSONResponse:
        return JSONResponse(error_body("invalid_input", str(error.errors())[:500]), status_code=422)

    @app.exception_handler(InvalidImageError)
    async def _bad_image(_: Request, error: InvalidImageError) -> JSONResponse:
        return JSONResponse(error_body("invalid_input", str(error)), status_code=422)

    @app.exception_handler(EngineUnavailableError)
    async def _no_engine(_: Request, error: EngineUnavailableError) -> JSONResponse:
        return JSONResponse(error_body("upstream_unavailable", str(error)), status_code=503)
