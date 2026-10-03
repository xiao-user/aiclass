"""识题接口与识题产生的文件（ai-protocol.md §3）。"""

from __future__ import annotations

from typing import TYPE_CHECKING, Annotated, Any, Literal

from fastapi import APIRouter, Depends, File, Form, UploadFile
from fastapi.responses import FileResponse

from ..protocol.base import Grade
from .deps import get_container, rate_limit, rate_limit_heavy, require_auth, require_budget
from .errors import ApiError

if TYPE_CHECKING:
    from ..main import Container

router = APIRouter(prefix="/v1", dependencies=[Depends(require_auth), Depends(rate_limit)])
ContainerDep = Annotated["Container", Depends(get_container)]

MAX_UPLOAD_BYTES = 10 * 1024 * 1024


@router.post("/recognitions", dependencies=[Depends(rate_limit_heavy), Depends(require_budget)])
async def recognize(
    image: Annotated[UploadFile, File()],
    container: ContainerDep,
    mode: Annotated[Literal["single", "page"], Form()] = "single",
    grade: Annotated[Grade | None, Form()] = None,
) -> dict[str, Any]:
    data = await image.read(MAX_UPLOAD_BYTES + 1)
    if len(data) > MAX_UPLOAD_BYTES:
        raise ApiError(413, "invalid_input", "image too large")
    if not data:
        raise ApiError(422, "invalid_input", "empty image")
    response = await container.recognition.recognize(data, mode=mode, grade=grade)
    return response.to_wire()


@router.get("/files/{file_id}")
async def get_file(file_id: str, container: ContainerDep) -> FileResponse:
    path = container.files.path(file_id)
    if path is None:
        raise ApiError(404, "not_found", "file not found or expired")
    media = "image/png" if path.suffix == ".png" else "image/jpeg"
    return FileResponse(path, media_type=media, headers={"Cache-Control": "private, max-age=86400"})
