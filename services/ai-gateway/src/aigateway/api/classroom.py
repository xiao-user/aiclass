"""课堂大屏的接口（ai-protocol.md 4.14）：取答案键。只接受大屏令牌（AUTH_BOARD_TOKENS），学生令牌 403。"""

from __future__ import annotations

import logging
from typing import TYPE_CHECKING, Annotated

from fastapi import APIRouter, Depends

from ..ops import client_label
from ..protocol.classroom import KeysRequest, KeysResponse
from .deps import get_container, rate_limit, require_auth, require_board
from .errors import rate_limited

if TYPE_CHECKING:
    from ..main import Container

log = logging.getLogger(__name__)

router = APIRouter(
    prefix="/v1/classroom",
    dependencies=[Depends(require_auth), Depends(require_board), Depends(rate_limit)],
)
ContainerDep = Annotated["Container", Depends(get_container)]


@router.post("/keys")
async def answer_keys(body: KeysRequest, container: ContainerDep) -> dict:
    # 和取题一样算进每天的上限：大屏令牌万一泄露，也不能一下把整个题库的答案翻走
    wait = container.practice.charge(client_label.get(), len(body.ids))
    if wait is not None:
        raise rate_limited(wait, "今天取的题够多了，明天再来")
    keys, missing = container.practice.answer_keys(body.ids)
    # 每次取用记一条（谁、几道），不记答案本身
    log.info(
        "classroom keys: client=%s fetched=%d missing=%d",
        client_label.get(),
        len(keys),
        len(missing),
    )
    return KeysResponse(keys=keys, missing=missing).to_wire()
