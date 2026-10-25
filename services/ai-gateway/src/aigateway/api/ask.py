"""答疑接口（ai-protocol.md 4.12）：事件和讲题相同，走 SSE。"""

from __future__ import annotations

import asyncio
from typing import TYPE_CHECKING, Annotated

from fastapi import APIRouter, Depends, HTTPException, Response
from fastapi.responses import StreamingResponse

from ..ask.agent import ASK_AGENT
from ..ask.selection import READ_SELECTION, SelectionInput, decode_image
from ..harness.models import Tier
from ..ops.learning_identity import task_owner
from ..protocol.ask import ReadSelectionRequest, ReadSelectionResponse, StartAskRequest
from ..protocol.tutor import SendInputRequest
from .deps import get_container, rate_limit, rate_limit_heavy, require_auth, require_budget
from .sse import sse_response

if TYPE_CHECKING:
    from ..main import Container

router = APIRouter(prefix="/v1/ask", dependencies=[Depends(require_auth), Depends(rate_limit)])
ContainerDep = Annotated["Container", Depends(get_container)]


@router.get("/sessions/{session_id}/status")
async def status(session_id: str, container: ContainerDep) -> dict[str, bool]:
    container.ask.manager.maintain()
    agent = container.ask.session(session_id)
    return {"available": agent is not None, "closed": agent.closed if agent else True}


@router.delete("/sessions/{session_id}", status_code=204)
async def delete_session(session_id: str, container: ContainerDep) -> Response:
    container.ask.manager.erase_one(task_owner(), session_id, ASK_AGENT)
    return Response(status_code=204)


@router.post("/selections/read", dependencies=[Depends(rate_limit_heavy), Depends(require_budget)])
async def read_selection(
    body: ReadSelectionRequest, container: ContainerDep
) -> ReadSelectionResponse:
    try:
        image_url = decode_image(body.image_base64)
    except ValueError as error:
        raise HTTPException(422, "invalid selection image") from error
    if not container.harness.available(Tier.vision):
        raise HTTPException(503, "selection vision unavailable")
    try:
        result = await asyncio.wait_for(
            container.harness.run(READ_SELECTION, SelectionInput(image_url, body.source)),
            timeout=25,
        )
    except Exception as error:
        raise HTTPException(503, "selection reading failed") from error
    text = result.text.strip()
    return ReadSelectionResponse(
        text=text if result.readable else "", readable=result.readable and bool(text)
    )


@router.post("/sessions", dependencies=[Depends(rate_limit_heavy), Depends(require_budget)])
async def start_session(body: StartAskRequest, container: ContainerDep) -> StreamingResponse:
    return sse_response(container.ask.start(body), container.settings.heartbeat_s)


@router.post("/sessions/{session_id}/turns")
async def send_input(
    session_id: str, body: SendInputRequest, container: ContainerDep
) -> StreamingResponse:
    return sse_response(
        container.ask.send(session_id, body.input, body.event_id), container.settings.heartbeat_s
    )


@router.post("/sessions/{session_id}/cancel", status_code=204)
async def cancel(session_id: str, container: ContainerDep) -> Response:
    await container.ask.cancel(session_id)
    return Response(status_code=204)
