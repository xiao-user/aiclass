"""请求依赖：取服务容器、校验令牌（学生账号令牌，不是模型密钥）、限流、每日预算。"""

from __future__ import annotations

import hmac
from typing import TYPE_CHECKING

from fastapi import Header, Request

from ..ops import BudgetExceeded, client_label, client_role
from ..ops.learning_identity import bind_learning_key
from .errors import ApiError, rate_limited

if TYPE_CHECKING:
    from ..main import Container

# 同一个地址一分钟内最多试这么多次错误的令牌（防暴力猜测）
AUTH_FAILURES_PER_MIN = 20


def get_container(request: Request) -> Container:
    return request.app.state.container


def _client_ip(request: Request, *, trust_proxy: bool) -> str:
    # 只有网关前面确实有反向代理（Caddy）时才信 X-Forwarded-For，否则谁都能伪造来躲开限流
    forwarded = request.headers.get("x-forwarded-for", "") if trust_proxy else ""
    if forwarded:
        return forwarded.split(",")[0].strip()
    return request.client.host if request.client else "-"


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
    label = _match_token(token, settings.tokens) if token else None
    role = "student"
    if label is None and token:
        # 课堂大屏的令牌（ai-protocol.md 4.14）：也能调学生的接口（取题），另外能取答案键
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


# 普通接口、要调用模型的接口（识题、开始讲题、备课预热）各自限额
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
