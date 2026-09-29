"""请求依赖：取服务容器、校验令牌（学生账号令牌，不是模型密钥）。"""

from __future__ import annotations

from typing import TYPE_CHECKING

from fastapi import Header, Request

from .errors import ApiError

if TYPE_CHECKING:
    from ..main import Container


def get_container(request: Request) -> Container:
    return request.app.state.container


async def require_auth(request: Request, authorization: str | None = Header(default=None)) -> None:
    settings = get_container(request).settings
    if settings.auth_mode == "dev":
        return
    token = (authorization or "").removeprefix("Bearer ").strip()
    if not token or token not in settings.token_set:
        raise ApiError(401, "unauthorized", "invalid or missing token")
