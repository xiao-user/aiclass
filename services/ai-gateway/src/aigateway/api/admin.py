"""管理接口：用量、复核队列、运行状态。只给运维用，凭 ADMIN_TOKEN 访问；没配置令牌就不开放。"""

from __future__ import annotations

import hmac
from typing import TYPE_CHECKING, Annotated, Any

from fastapi import APIRouter, Depends, Header, Query, Request

from .deps import get_container
from .errors import ApiError

if TYPE_CHECKING:
    from ..main import Container


async def require_admin(request: Request, authorization: str | None = Header(default=None)) -> None:
    expected = get_container(request).settings.admin_token
    if not expected:
        raise ApiError(404, "not_found", "not found")
    token = (authorization or "").removeprefix("Bearer ").strip()
    if not hmac.compare_digest(token.encode(), expected.encode()):
        raise ApiError(401, "unauthorized", "invalid or missing token")


router = APIRouter(prefix="/v1/admin", dependencies=[Depends(require_admin)])
ContainerDep = Annotated["Container", Depends(get_container)]


@router.get("/usage")
async def usage(container: ContainerDep) -> dict[str, Any]:
    """今天各客户端、各模型的调用次数和 token。"""
    return container.usage.snapshot()


@router.get("/review")
async def review(container: ContainerDep, limit: Annotated[int, Query(ge=1, le=200)] = 50) -> dict:
    """待人工复核的题：AI 没把握，或和题库答案对不上。最新的在前。"""
    return {"items": container.review.recent(limit)}


@router.get("/status")
async def status(container: ContainerDep) -> dict[str, Any]:
    settings = container.settings
    return {
        "env": settings.app_env,
        "models": container.harness.router.describe(),
        "model_problems": container.harness.router.health.report(),
        "ocr": {
            "mode": settings.ocr_engine,
            "engine": container.engine.name if container.engine else None,
        },
        "bank": container.bank_stats,
        "plans": container.tutor.plans.stats(),
        "practice_hints": container.hints.stats(),
        "usage": container.usage.snapshot(),
    }
