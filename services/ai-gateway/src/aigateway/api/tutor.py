"""讲题接口（ai-protocol.md §4）。"""

from __future__ import annotations

from typing import TYPE_CHECKING, Annotated

from fastapi import APIRouter, Depends, HTTPException, Response
from fastapi.responses import StreamingResponse

from ..ops.learning_identity import task_owner
from ..protocol.tutor import RestoreSessionRequest, SendInputRequest, StartSessionRequest
from ..tutor.agent import TUTOR_AGENT
from .deps import get_container, rate_limit, rate_limit_heavy, require_auth, require_budget
from .sse import sse_response

if TYPE_CHECKING:
    from ..main import Container

router = APIRouter(
    prefix="/v1/tutor/sessions", dependencies=[Depends(require_auth), Depends(rate_limit)]
)
ContainerDep = Annotated["Container", Depends(get_container)]


@router.get("/{session_id}/status")
async def status(session_id: str, container: ContainerDep) -> dict[str, bool]:
    container.tutor.manager.maintain()
    agent = container.tutor.session(session_id)
    return {"available": agent is not None, "closed": agent.ledger.completed if agent else True}


@router.delete("/{session_id}", status_code=204)
async def delete_session(session_id: str, container: ContainerDep) -> Response:
    container.tutor.manager.erase_one(task_owner(), session_id, TUTOR_AGENT)
    return Response(status_code=204)


@router.post("", dependencies=[Depends(rate_limit_heavy), Depends(require_budget)])
async def start_session(body: StartSessionRequest, container: ContainerDep) -> StreamingResponse:
    return sse_response(container.tutor.start(body), container.settings.heartbeat_s)


@router.post("/{session_id}/turns")
async def send_input(
    session_id: str, body: SendInputRequest, container: ContainerDep
) -> StreamingResponse:
    return sse_response(
        container.tutor.send(session_id, body.input, body.event_id), container.settings.heartbeat_s
    )


@router.post("/{session_id}/cancel", status_code=204)
async def cancel(session_id: str, container: ContainerDep) -> Response:
    await container.tutor.cancel(session_id)
    return Response(status_code=204)


@router.post("/{session_id}/restore", status_code=204)
async def restore(
    session_id: str, body: RestoreSessionRequest, container: ContainerDep
) -> Response:
    """确认网关还有这个会话（ai-protocol.md 4.8）。没有就 409：不再按客户端的历史重放重建，
    请求体里的历史照收但不用（客户端对恢复失败本来就只是忽略，下一次发送会收到 session_not_found）。"""
    if not container.tutor.restore(session_id):
        raise HTTPException(status_code=409, detail="网关上没有这个会话的记录，请重新开始讲题。")
    return Response(status_code=204)
