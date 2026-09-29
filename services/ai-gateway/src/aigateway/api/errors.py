"""错误响应：{"error": {"code": ..., "message": ...}}（ai-protocol.md §5）。"""

from __future__ import annotations

from fastapi import FastAPI, Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse

from ..recognition.engines.base import EngineUnavailableError
from ..recognition.imaging import InvalidImageError


class ApiError(Exception):
    def __init__(self, status: int, code: str, message: str) -> None:
        super().__init__(message)
        self.status = status
        self.code = code
        self.message = message


def error_body(code: str, message: str) -> dict:
    return {"error": {"code": code, "message": message}}


def install_error_handlers(app: FastAPI) -> None:
    @app.exception_handler(ApiError)
    async def _api_error(_: Request, error: ApiError) -> JSONResponse:
        return JSONResponse(error_body(error.code, error.message), status_code=error.status)

    @app.exception_handler(RequestValidationError)
    async def _invalid(_: Request, error: RequestValidationError) -> JSONResponse:
        return JSONResponse(error_body("invalid_input", str(error.errors())[:500]), status_code=422)

    @app.exception_handler(InvalidImageError)
    async def _bad_image(_: Request, error: InvalidImageError) -> JSONResponse:
        return JSONResponse(error_body("invalid_input", str(error)), status_code=422)

    @app.exception_handler(EngineUnavailableError)
    async def _no_engine(_: Request, error: EngineUnavailableError) -> JSONResponse:
        return JSONResponse(error_body("upstream_unavailable", str(error)), status_code=503)
