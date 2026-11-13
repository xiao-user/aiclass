"""课堂大屏取答案键（ai-protocol.md 4.14）：只有大屏令牌能取；学生令牌 403；取不到的题号列在 missing。"""

import pytest

from aigateway.harness.models import ModelRouter
from aigateway.main import create_app

from .helpers import client_for
from .test_ops_api import TOKENS, bearer, secured

BOARD = "board-3ban:tok-cccccccccccccccc"


@pytest.fixture
def app(settings):
    return create_app(settings, router=ModelRouter({}))


def bank_ids(app, kind: str, count: int = 2) -> list[str]:
    entries = app.state.container.practice._entries.values()
    return [e.problem.id for e in entries if e.reference and e.reference.kind == kind][:count]


async def test_dev_mode_returns_keys_and_lists_what_it_cannot_find(app):
    choice = bank_ids(app, "choice")
    number = bank_ids(app, "number", 1)
    async with client_for(app) as client:
        response = await client.post(
            "/v1/classroom/keys", json={"ids": [*choice, *number, "no-such"]}
        )
    assert response.status_code == 200
    body = response.json()
    assert body["missing"] == ["no-such"]
    by_id = {k["problemId"]: k for k in body["keys"]}
    assert set(by_id) == {*choice, *number}
    for problem_id in choice:
        key = by_id[problem_id]
        assert key["kind"] == "choice" and key["option"] in "abcdefgh" and key["answerLabel"]
        assert key["answerStatus"] in ("corroborated", "reference")
    assert by_id[number[0]]["text"]


async def test_only_board_tokens_may_fetch_keys(settings):
    app = create_app(secured(settings, auth_board_tokens=BOARD), router=ModelRouter({}))
    ids = bank_ids(app, "choice", 1)
    student = TOKENS.split(",")[0].split(":")[1]
    board = BOARD.split(":")[1]
    async with client_for(app) as client:
        anonymous = await client.post("/v1/classroom/keys", json={"ids": ids})
        as_student = await client.post(
            "/v1/classroom/keys", json={"ids": ids}, headers=bearer(student)
        )
        as_board = await client.post("/v1/classroom/keys", json={"ids": ids}, headers=bearer(board))
        # 大屏令牌也能调取题接口（课前选题）
        problems = await client.post(
            "/v1/practice/problems", json={"ids": ids}, headers=bearer(board)
        )
    assert anonymous.status_code == 401
    assert as_student.status_code == 403
    assert as_student.json()["error"]["code"] == "forbidden"
    assert as_board.status_code == 200 and len(as_board.json()["keys"]) == 1
    assert problems.status_code == 200


async def test_request_size_is_bounded(app):
    async with client_for(app) as client:
        empty = await client.post("/v1/classroom/keys", json={"ids": []})
        too_many = await client.post(
            "/v1/classroom/keys", json={"ids": [f"cmm-{i}" for i in range(51)]}
        )
    assert empty.status_code == 422
    assert too_many.status_code == 422


def test_board_tokens_must_not_reuse_student_tokens(settings):
    student = TOKENS.split(",")[0]
    problems = secured(settings, auth_board_tokens=student).serving_problems()
    assert any("AUTH_BOARD_TOKENS" in problem for problem in problems)
    assert any(
        "短于 16" in p for p in secured(settings, auth_board_tokens="b:short").serving_problems()
    )
