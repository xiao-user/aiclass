"""练习接口：推题（含逐题推题）、取题、判分、提示、别的科目按需出题（ai-protocol.md 4.11）。正式环境可用；题目和提示的响应里没有答案和解析。"""

from __future__ import annotations

from typing import TYPE_CHECKING, Annotated

from fastapi import APIRouter, Depends, Query, Response

from ..ops import client_label
from ..practice import UnknownProblem, WrongAnswerKind
from ..protocol.base import ProblemType
from ..protocol.practice import (
    CheckRequest,
    GenerateRequest,
    HintRequest,
    KpStatsResponse,
    NextRequest,
    ProblemListResponse,
    ProblemsRequest,
    ProblemsResponse,
    RecommendRequest,
    RecommendResponse,
    ReportRequest,
)
from .deps import get_container, rate_limit, require_auth
from .errors import ApiError, rate_limited

if TYPE_CHECKING:
    from ..main import Container

router = APIRouter(prefix="/v1/practice", dependencies=[Depends(require_auth), Depends(rate_limit)])
ContainerDep = Annotated["Container", Depends(get_container)]


@router.get("/kps")
async def kp_stats(container: ContainerDep) -> dict:
    return KpStatsResponse(kps=container.practice.kp_stats()).to_wire()


@router.get("/problems")
async def list_problems(
    container: ContainerDep,
    kp: Annotated[str, Query(max_length=64)],
    problem_type: Annotated[ProblemType | None, Query(alias="type")] = None,
    difficulty: Annotated[int | None, Query(ge=1, le=3)] = None,
    offset: Annotated[int, Query(ge=0)] = 0,
    limit: Annotated[int, Query(ge=1, le=50)] = 30,
) -> dict:
    _charge(container, limit)
    total, problems = container.practice.list_problems(
        kp, problem_type=problem_type, difficulty=difficulty, offset=offset, limit=limit
    )
    return ProblemListResponse(total=total, problems=problems).to_wire()


@router.post("/problems")
async def get_problems(body: ProblemsRequest, container: ContainerDep) -> dict:
    _charge(container, len(body.ids))
    return ProblemsResponse(problems=container.practice.get_problems(body.ids)).to_wire()


@router.post("/recommend")
async def recommend(body: RecommendRequest, container: ContainerDep) -> dict:
    return RecommendResponse(sets=container.practice.recommend(body)).to_wire()


@router.post("/generate")
async def generate(body: GenerateRequest, container: ContainerDep) -> dict:
    """别的科目没题时按需出题（ai-protocol.md 4.11「别的科目：没题时 AI 出题」）：看没做过的题够不够，
    不够就排进出题队列，马上返回；不返回题目内容。"""
    return container.generator.status(body).to_wire()


@router.post("/next")
async def next_problem(body: NextRequest, container: ContainerDep) -> dict:
    """逐题推题（ai-protocol.md 4.11「逐题推题」）：只有 PRACTICE_POLICY=v2 才开。"""
    if container.settings.practice_policy != "v2":
        raise ApiError(404, "not_found", "adaptive practice is off")
    return container.practice.next(body).to_wire()


@router.post("/check")
async def check(body: CheckRequest, container: ContainerDep) -> dict:
    try:
        return container.practice.check(body).to_wire()
    except UnknownProblem:
        raise ApiError(404, "not_found", "problem not found") from None
    except WrongAnswerKind:
        raise ApiError(422, "invalid_input", "answer kind does not fit this problem") from None


@router.post("/report", status_code=204)
async def report(body: ReportRequest, container: ContainerDep) -> Response:
    """学生觉得这道题有问题（ai-protocol.md 4.11）：记下来；不同的令牌报两次就下架。"""
    try:
        result = container.practice.report(body.problem_id, body.reason)
    except UnknownProblem:
        raise ApiError(404, "not_found", "problem not found") from None
    if not result.accepted:
        raise rate_limited(result.retry_after_s or 60.0, "今天报的题够多了，明天再来")
    return Response(status_code=204)


@router.post("/hint")
async def hint(body: HintRequest, container: ContainerDep) -> dict:
    try:
        response = await container.hints.hint(
            body.problem_id, body.level, client=client_label.get()
        )
    except UnknownProblem:
        raise ApiError(404, "not_found", "problem not found") from None
    return response.to_wire()


def _charge(container: Container, count: int) -> None:
    """取题正文有每天的上限，防止整个题库被翻走。"""
    wait = container.practice.charge(client_label.get(), count)
    if wait is not None:
        raise rate_limited(wait, "今天取的题够多了，明天再来")
