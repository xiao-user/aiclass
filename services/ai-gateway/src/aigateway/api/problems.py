"""题目相关接口：备课预热（ai-protocol.md §2）。"""

from __future__ import annotations

from typing import TYPE_CHECKING, Annotated

from fastapi import APIRouter, Depends, Response
from fastapi.responses import FileResponse

from ..protocol.base import Wire
from ..protocol.problem import Problem
from ..protocol.tutor import TutorContext
from .deps import get_container, rate_limit, rate_limit_heavy, require_auth, require_budget
from .errors import ApiError

if TYPE_CHECKING:
    from ..main import Container

router = APIRouter(prefix="/v1/problems", dependencies=[Depends(require_auth), Depends(rate_limit)])
ContainerDep = Annotated["Container", Depends(get_container)]


class PrepareRequest(Wire):
    problem: Problem
    context: TutorContext = TutorContext()


@router.post(
    "/prepare", status_code=202, dependencies=[Depends(rate_limit_heavy), Depends(require_budget)]
)
async def prepare(body: PrepareRequest, container: ContainerDep) -> Response:
    """学生选中一道题、还没点"开始讲题"时先备课：开始讲题时课通常已经备好，不用等。
    立即返回 202；题库脚本题、没有配置模型时什么也不做。"""
    container.tutor.prepare(body.problem, body.context.grade)
    return Response(status_code=202)


@router.get("/figures/{name}")
async def get_figure(name: str, container: ContainerDep) -> FileResponse:
    """题库里的题目配图（导入题库时一起存下来的，长期有效；识题裁出的图走 /v1/files）。"""
    path = container.figures.bank_path(name)
    if path is None:
        raise ApiError(404, "not_found", "figure not found")
    media = "image/png" if path.suffix == ".png" else "image/jpeg"
    return FileResponse(
        path, media_type=media, headers={"Cache-Control": "private, max-age=604800"}
    )
