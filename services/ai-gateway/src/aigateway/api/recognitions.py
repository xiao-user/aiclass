"""识题接口与识题产生的文件（ai-protocol.md §3）。"""

from __future__ import annotations

import time
from typing import TYPE_CHECKING, Annotated, Any, Literal

from fastapi import APIRouter, Depends, File, Form, UploadFile
from fastapi.responses import FileResponse, StreamingResponse

from ..protocol.base import Grade, TextbookEdition
from ..recognition.imaging import decode
from .deps import get_container, rate_limit, rate_limit_heavy, require_auth, require_budget
from .errors import ApiError
from .sse import sse_response

if TYPE_CHECKING:
    from ..main import Container

router = APIRouter(prefix="/v1", dependencies=[Depends(require_auth), Depends(rate_limit)])
ContainerDep = Annotated["Container", Depends(get_container)]

MAX_UPLOAD_BYTES = 10 * 1024 * 1024


async def require_stream_enabled(container: ContainerDep) -> None:
    # 排在限流和预算之前：关掉的接口只答 404，不占用重度限流名额，也不被预算错误盖住
    if not container.settings.recognition_stream:
        raise ApiError(404, "not_found", "recognition streaming is disabled")


@router.post("/recognitions", dependencies=[Depends(rate_limit_heavy), Depends(require_budget)])
async def recognize(
    image: Annotated[UploadFile, File()],
    container: ContainerDep,
    mode: Annotated[Literal["single", "page"], Form()] = "single",
    grade: Annotated[Grade | None, Form()] = None,
    textbook: Annotated[TextbookEdition, Form()] = TextbookEdition.pep,
) -> dict[str, Any]:
    data = await image.read(MAX_UPLOAD_BYTES + 1)
    if len(data) > MAX_UPLOAD_BYTES:
        raise ApiError(413, "invalid_input", "image too large")
    if not data:
        raise ApiError(422, "invalid_input", "empty image")
    response = await container.recognition.recognize(
        data, mode=mode, grade=grade, textbook=textbook
    )
    return response.to_wire()


@router.post(
    "/recognitions/stream",
    dependencies=[
        Depends(require_stream_enabled),
        Depends(rate_limit_heavy),
        Depends(require_budget),
    ],
)
async def recognize_stream(
    image: Annotated[UploadFile, File()],
    container: ContainerDep,
    mode: Annotated[Literal["page"], Form()] = "page",
    grade: Annotated[Grade | None, Form()] = None,
    textbook: Annotated[TextbookEdition, Form()] = TextbookEdition.pep,
) -> StreamingResponse:
    started = time.perf_counter()
    data = await image.read(MAX_UPLOAD_BYTES + 1)
    if len(data) > MAX_UPLOAD_BYTES:
        raise ApiError(413, "invalid_input", "image too large")
    if not data:
        raise ApiError(422, "invalid_input", "empty image")
    # 必须在 StreamingResponse 发出响应头前完成解码。
    decoded = decode(data)
    return sse_response(
        container.recognition.recognize_stream(
            decoded, grade=grade, textbook=textbook, started=started
        ),
        container.settings.heartbeat_s,
    )


@router.get("/files/{file_id}")
async def get_file(file_id: str, container: ContainerDep) -> FileResponse:
    path = container.files.path(file_id)
    if path is None:
        raise ApiError(404, "not_found", "file not found or expired")
    media = "image/png" if path.suffix == ".png" else "image/jpeg"
    return FileResponse(path, media_type=media, headers={"Cache-Control": "private, max-age=86400"})
