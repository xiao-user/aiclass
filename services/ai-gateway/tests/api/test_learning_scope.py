"""学习作用域：带练任务归设备档案的学习凭据所有；“清除学习数据”删除这个作用域在网关上的全部讲题记录。"""

import uuid

import pytest

from aigateway.harness.models import ModelRouter
from aigateway.main import create_app
from aigateway.ops.learning_identity import learning_owner

from ..tutor_kit import body
from .helpers import client_for, completed, parse_sse


@pytest.fixture(autouse=True)
def clear_scope():
    token = learning_owner.set(None)
    yield
    learning_owner.reset(token)


def credential() -> dict[str, str]:
    return {"X-Learning-Key": str(uuid.uuid4())}


async def turn(client, session_id, headers, payload):
    response = await client.post(
        f"/v1/tutor/sessions/{session_id}/turns", json={"input": payload}, headers=headers
    )
    return parse_sse(response.text)


async def test_clearing_learning_data_erases_only_that_scope(settings):
    app = create_app(settings, router=ModelRouter({}))
    mine, theirs = credential(), credential()
    async with client_for(app) as client:
        for key, sid in ((mine, "a"), (theirs, "b")):
            started = await client.post("/v1/tutor/sessions", json=body(sid), headers=key)
            assert completed(parse_sse(started.text))["awaiting"]["kind"] == "choice"
        # 别人的凭据看不到我的会话
        assert (await turn(client, "a", theirs, {"type": "choice", "key": "b"}))[0][1][
            "code"
        ] == "session_not_found"
        cleared = await client.delete("/v1/learning/memory", headers=mine)
        assert cleared.status_code == 204
        gone = await turn(client, "a", mine, {"type": "choice", "key": "b"})
        assert gone[0][1]["code"] == "session_not_found"
        kept = await turn(client, "b", theirs, {"type": "choice", "key": "b"})
        assert completed(kept)["progress"]["done"] == 1
        restore = await client.post(
            "/v1/tutor/sessions/a/restore", json={"problem": body()["problem"]}, headers=mine
        )
        assert restore.status_code == 409


async def test_clearing_without_a_credential_is_a_harmless_no_op(settings):
    app = create_app(settings, router=ModelRouter({}))
    async with client_for(app) as client:
        await client.post("/v1/tutor/sessions", json=body("c"))
        assert (await client.delete("/v1/learning/memory")).status_code == 204
        still = await turn(client, "c", {}, {"type": "choice", "key": "b"})
        assert completed(still)["progress"]["done"] == 1
