"""Learning-scope lifecycle: clearing it erases every task record under it (tutoring and Q&A)."""

from fastapi import APIRouter, Depends, Request, Response

from ..ops.learning_identity import learning_owner
from .deps import get_container, rate_limit, require_auth

router = APIRouter(prefix="/v1/learning", dependencies=[Depends(require_auth), Depends(rate_limit)])


@router.delete("/memory", status_code=204)
async def forget_memory(request: Request) -> Response:
    owner = learning_owner.get()
    if owner is not None:
        # 讲题和答疑共用一个 TaskManager：清掉这个作用域下的全部任务
        get_container(request).tasks.erase(owner)
    return Response(status_code=204)
