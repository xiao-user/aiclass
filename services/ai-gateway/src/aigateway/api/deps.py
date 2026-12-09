"""请求依赖：取服务容器、校验令牌（学生账号令牌，不是模型密钥）、限流、每日预算。"""

from __future__ import annotations

import base64
import hashlib
import hmac
import json
import time
from typing import TYPE_CHECKING

from fastapi import Header, Request

from ..ops import BudgetExceeded, client_label, client_role
from ..ops.learning_identity import bind_learning_key
from .errors import ApiError, rate_limited

if TYPE_CHECKING:
    from ..main import Container

AUTH_FAILURES_PER_MIN = 20


def get_container(request: Request) -> Container:
    return request.app.state.container


def _client_ip(request: Request, *, trust_proxy: bool) -> str:
    forwarded = request.headers.get("x-forwarded-for", "") if trust_proxy else ""
    if forwarded:
        return forwarded.split(",")[0].strip()
    return request.client.host if request.client else "-"


_JWT_HEADER_B64 = base64.urlsafe_b64encode(b'{"alg":"HS256","typ":"JWT"}').rstrip(b"=").decode()


def _b64url_decode(segment: str) -> bytes:
    padding = "=" * (-len(segment) % 4)
    return base64.urlsafe_b64decode(segment + padding)


def _verify_unified_jwt(token: str, secret: str) -> tuple[str, str] | None:
    if len(secret) < 32:
        return None
    parts = token.split(".")
    if len(parts) != 3 or parts[0] != _JWT_HEADER_B64:
        return None
    signing_input = f"{parts[0]}.{parts[1]}".encode()
    expected = (
        base64.urlsafe_b64encode(hmac.new(secret.encode(), signing_input, hashlib.sha256).digest())
        .rstrip(b"=")
        .decode()
    )
    if not hmac.compare_digest(expected.encode(), parts[2].encode()):
        return None
    try:
        payload = json.loads(_b64url_decode(parts[1]).decode("utf-8"))
    except (ValueError, UnicodeDecodeError):
        return None
    if not isinstance(payload, dict):
        return None
    sub = payload.get("sub")
    role = payload.get("role")
    exp = payload.get("exp")
    if not isinstance(sub, str) or not sub or not isinstance(exp, (int, float)):
        return None
    if exp <= time.time():
        return None
    if role in ("teacher", "admin"):
        return f"jwt:{sub}", "board"
    if role == "student":
        return f"jwt:{sub}", "student"
    return None


def _match_token(token: str, tokens: dict[str, str]) -> str | None:
    """常数时间比较，返回令牌的标签。"""
    found: str | None = None
    for candidate, label in tokens.items():
        if hmac.compare_digest(candidate.encode(), token.encode()):
            found = label
    return found


async def require_auth(request: Request, authorization: str | None = Header(default=None)) -> None:
    container = get_container(request)
    settings = container.settings
    if settings.auth_mode == "dev":
        client_label.set("dev")
        client_role.set("dev")
        _bind_learning(request)
        return
    token = (authorization or "").removeprefix("Bearer ").strip()
    label: str | None = None
    role = "student"
    if token:
        jwt_identity = _verify_unified_jwt(token, settings.aiclass_jwt_secret.get_secret_value())
        if jwt_identity is not None:
            label, role = jwt_identity
        else:
            label = _match_token(token, settings.tokens)
            if label is None:
                label = _match_token(token, settings.board_tokens)
                role = "board"
    if label is None:
        ip = _client_ip(request, trust_proxy=settings.trust_proxy)
        wait = container.limiter.hit(ip, "auth-fail", AUTH_FAILURES_PER_MIN)
        if wait is not None:
            raise rate_limited(wait, "错误次数太多，请稍后再试")
        raise ApiError(401, "unauthorized", "invalid or missing token")
    client_label.set(label)
    client_role.set(role)
    _bind_learning(request)


async def require_board() -> None:
    """只给课堂大屏的令牌（取答案键，ai-protocol.md 4.14）：学生令牌 403；开发模式不校验。要排在 require_auth 后面。"""
    if client_role.get() not in ("board", "dev"):
        raise ApiError(403, "forbidden", "board token required")


async def require_student() -> None:
    if client_role.get() not in ("student", "dev"):
        raise ApiError(403, "forbidden", "student token required")


def _bind_learning(request: Request) -> None:
    try:
        bind_learning_key(request.headers.get("x-learning-key"))
    except ValueError:
        raise ApiError(422, "invalid_input", "invalid learning credential") from None


def _limit(bucket: str, setting: str):
    async def dependency(request: Request) -> None:
        container = get_container(request)
        limit = getattr(container.settings, setting)
        if not limit:
            return
        wait = container.limiter.hit(client_label.get(), bucket, limit)
        if wait is not None:
            raise rate_limited(wait, "请求太频繁，请稍后再试")

    return dependency


rate_limit = _limit("normal", "rate_limit_per_min")
rate_limit_heavy = _limit("heavy", "rate_limit_heavy_per_min")


async def require_budget(request: Request) -> None:
    """今天的 token 预算用完了，就不再接新的识题、讲题。已经开始的讲题照常进行。"""
    container = get_container(request)
    settings = container.settings
    try:
        container.usage.check(
            client_label.get(),
            total_limit=settings.daily_token_budget,
            client_limit=settings.daily_token_budget_per_client,
        )
    except BudgetExceeded as error:
        raise rate_limited(error.retry_after_s, "今天的使用量已达上限，明天再来吧") from error
