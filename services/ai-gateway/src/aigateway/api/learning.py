"""Limited learning-memory lifecycle; no profile claims or arbitrary memory writes."""

from fastapi import APIRouter, Depends, Request, Response

from ..ops.learning_identity import learning_owner
from .deps import get_container, rate_limit, require_auth

router = APIRouter(prefix="/v1/learning", dependencies=[Depends(require_auth), Depends(rate_limit)])


@router.delete("/memory", status_code=204)
async def forget_memory(request: Request) -> Response:
    owner = learning_owner.get()
    if owner is not None:
        get_container(request).tutor.tasks.forget_memory(owner)
    return Response(status_code=204)
