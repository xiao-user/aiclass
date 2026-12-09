from __future__ import annotations

import logging
import re
from hashlib import sha256
from typing import TYPE_CHECKING, Annotated

from fastapi import APIRouter, Depends, Query, Request, Response
from pydantic import ValidationError
from starlette.concurrency import run_in_threadpool

from ..classroom.archive_contract import Archive
from ..ops import client_label, client_role
from ..protocol.classroom import KeysRequest, KeysResponse
from .deps import get_container, rate_limit, require_auth, require_board
from .errors import ApiError, rate_limited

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
    wait = container.practice.charge(client_label.get(), len(body.ids))
    if wait is not None:
        raise rate_limited(wait, "今天取的题够多了，明天再来")
    keys, missing = container.practice.answer_keys(body.ids)
    log.info(
        "classroom keys: client=%s fetched=%d missing=%d",
        client_label.get(),
        len(keys),
        len(missing),
    )
    return KeysResponse(keys=keys, missing=missing).to_wire()


FIGURE_NAME = re.compile(r"([0-9a-f]{64})\.(png|jpg|webp)")
FIGURE_MIME = {"png": "image/png", "jpg": "image/jpeg", "webp": "image/webp"}
ARCHIVE_LIMIT = 64 * 1024 * 1024
FIGURE_LIMIT = 32 * 1024 * 1024


def archive_owner(request: Request) -> str:
    if client_role.get() == "dev" and (
        not request.client or request.client.host not in {"127.0.0.1", "::1"}
    ):
        raise ApiError(403, "forbidden", "练习历史需要大屏授权")
    return client_label.get()


ArchiveOwner = Annotated[str, Depends(archive_owner)]


async def archive_body(request: Request, limit: int) -> bytearray:
    data = bytearray()
    async for chunk in request.stream():
        if len(data) + len(chunk) > limit:
            raise ApiError(413, "invalid_input", "练习归档超过大小限制")
        data.extend(chunk)
    return data


@router.get("/archives")
def list_archives(
    response: Response,
    container: ContainerDep,
    owner: ArchiveOwner,
    offset: Annotated[int, Query(ge=0)] = 0,
) -> dict:
    response.headers["Cache-Control"] = "private, no-store"
    response.headers["X-AIClass-Archive-Capabilities"] = "insert-only"
    try:
        return container.archives.list(owner, offset)
    except ValueError:
        raise ApiError(422, "invalid_input", "课堂历史列表格式无效") from None


@router.get("/archives/{lesson_id}")
def read_archive(
    lesson_id: str, response: Response, container: ContainerDep, owner: ArchiveOwner
) -> dict:
    try:
        result = container.archives.get(owner, lesson_id)
    except ValueError:
        raise ApiError(422, "invalid_input", "这次课堂的练习归档格式无效") from None
    if result is None:
        raise ApiError(404, "not_found", "找不到这次课堂")
    response.headers["Cache-Control"] = "private, no-store"
    return result


@router.put("/archives/{lesson_id}", status_code=204)
async def save_archive(
    lesson_id: str, request: Request, container: ContainerDep, owner: ArchiveOwner
) -> Response:
    try:
        data = await archive_body(request, ARCHIVE_LIMIT)
        archive = await run_in_threadpool(Archive.model_validate_json, data)
    except ValidationError:
        raise ApiError(422, "invalid_input", "练习归档格式无效") from None
    if archive.lessonId != lesson_id or len(archive.exercises) != archive.exerciseCount:
        raise ApiError(422, "invalid_input", "练习归档与课堂不匹配")
    inserted = await run_in_threadpool(
        container.archives.save, owner, archive, request.headers.get("if-none-match") == "*"
    )
    if not inserted:
        raise ApiError(412, "already_exists", "云端已经保存这次课堂")
    return Response(status_code=204)


@router.put("/archive-figures/{name}", status_code=204)
async def save_archive_figure(
    name: str, request: Request, container: ContainerDep, owner: ArchiveOwner
) -> Response:
    match = FIGURE_NAME.fullmatch(name)
    if not match:
        raise ApiError(422, "invalid_input", "图片名称无效")
    data = await archive_body(request, FIGURE_LIMIT)
    if sha256(data).hexdigest() != match[1]:
        raise ApiError(422, "invalid_input", "图片内容与名称不匹配")
    await run_in_threadpool(container.archives.save_figure, owner, name, bytes(data))
    return Response(status_code=204)


@router.get("/archive-figures/{name}")
def read_archive_figure(name: str, container: ContainerDep, owner: ArchiveOwner) -> Response:
    match = FIGURE_NAME.fullmatch(name)
    data = None if not match else container.archives.figure(owner, name)
    if match is None or data is None:
        raise ApiError(404, "not_found", "找不到练习图片")
    return Response(
        data, media_type=FIGURE_MIME[match[2]], headers={"Cache-Control": "private, no-store"}
    )
