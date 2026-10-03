"""客户端自检：令牌对不对、网关连不连得上（设置页的"测试连接"用，不调用模型）。"""

from __future__ import annotations

from fastapi import APIRouter, Depends

from ..ops import client_label
from .deps import rate_limit, require_auth

router = APIRouter(prefix="/v1", dependencies=[Depends(require_auth), Depends(rate_limit)])


@router.get("/whoami")
async def whoami() -> dict[str, str]:
    """返回这个令牌的标签（例如 ipad-liu）；令牌无效时是 401。"""
    return {"client": client_label.get()}
