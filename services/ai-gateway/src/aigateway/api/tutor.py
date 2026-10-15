"""讲题接口（ai-protocol.md §4）。"""

from __future__ import annotations

from typing import TYPE_CHECKING, Annotated

from fastapi import APIRouter, Depends, HTTPException, Response
from fastapi.responses import StreamingResponse

from ..protocol.tutor import RestoreSessionRequest, SendInputRequest, StartSessionRequest
from .deps import get_container, rate_limit, rate_limit_heavy, require_auth, require_budget
from .sse import sse_response

if TYPE_CHECKING:
    from ..main import Container

router = APIRouter(
    prefix="/v1/tutor/sessions", dependencies=[Depends(require_auth), Depends(rate_limit)]
)
ContainerDep = Annotated["Container", Depends(get_container)]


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
    try:
        await container.tutor.restore(session_id, body)
    except ValueError as error:
        raise HTTPException(status_code=409, detail=str(error)) from error
    return Response(status_code=204)
