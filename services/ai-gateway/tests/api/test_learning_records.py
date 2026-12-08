from datetime import UTC, datetime, timedelta

from aigateway.harness.models import ModelRouter
from aigateway.main import create_app

from .helpers import client_for
from .test_ops_api import bearer, secured

ROOT = "/v1/learning/records"
STUDENT = "student-liu"
TOKEN_A = "tok-learning-aaaaaaaa"
TOKEN_B = "tok-learning-bbbbbbbb"
OTHER = "tok-learning-cccccccc"
BOARD = "tok-learning-boardddd"


def change(
    *,
    kind: str = "practiceRecord",
    record_id: str = "practice-1",
    value: str = "independent",
    minutes: int = 0,
    deleted: bool = False,
) -> dict:
    body = {
        "kind": kind,
        "id": record_id,
        "updatedAt": (datetime.now(UTC) + timedelta(minutes=minutes)).isoformat(),
        "deleted": deleted,
    }
    if not deleted:
        body["payload"] = {"id": record_id, "outcome": value}
    return body


async def test_same_student_label_restores_across_device_tokens(settings):
    settings = secured(
        settings,
        auth_tokens=f"{STUDENT}:{TOKEN_A},{STUDENT}:{TOKEN_B},student-other:{OTHER}",
        auth_board_tokens=f"board:{BOARD}",
    )
    app = create_app(settings, router=ModelRouter({}))
    async with client_for(app) as client:
        assert (await client.get(ROOT)).status_code == 401
        assert (await client.get(ROOT, headers=bearer(BOARD))).status_code == 403
        uploaded = await client.post(
            ROOT,
            json={"generation": 0, "records": [change()]},
            headers=bearer(TOKEN_A),
        )
        assert uploaded.status_code == 200
        assert uploaded.json()["accountId"] == STUDENT
        assert uploaded.json()["generation"] == 0
        assert uploaded.json()["accepted"] == 1

        restored = await client.get(ROOT, headers=bearer(TOKEN_B))
        assert restored.status_code == 200
        body = restored.json()
        assert body["accountId"] == STUDENT
        assert body["generation"] == 0
        assert body["records"][0]["payload"]["outcome"] == "independent"
        assert body["cursor"] == body["records"][0]["serverSeq"]
        assert (await client.get(ROOT, headers=bearer(OTHER))).json()["records"] == []

    restarted = create_app(settings, router=ModelRouter({}))
    async with client_for(restarted) as client:
        body = (await client.get(ROOT, headers=bearer(TOKEN_B))).json()
    assert body["records"][0]["id"] == "practice-1"


async def test_last_write_wins_and_deletes_leave_tombstones(settings):
    settings = secured(settings, auth_tokens=f"{STUDENT}:{TOKEN_A},{STUDENT}:{TOKEN_B}")
    app = create_app(settings, router=ModelRouter({}))
    async with client_for(app) as client:
        first = change(value="wrong", minutes=-2)
        assert (
            await client.post(
                ROOT,
                json={"generation": 0, "records": [first]},
                headers=bearer(TOKEN_A),
            )
        ).json()["accepted"] == 1

        stale = change(value="independent", minutes=-3)
        response = await client.post(
            ROOT,
            json={"generation": 0, "records": [stale]},
            headers=bearer(TOKEN_B),
        )
        assert response.json()["accepted"] == 0
        assert response.json()["authoritative"][0]["payload"]["outcome"] == "wrong"

        newer = change(value="independent", minutes=1)
        response = await client.post(
            ROOT,
            json={"generation": 0, "records": [newer]},
            headers=bearer(TOKEN_B),
        )
        assert response.json()["accepted"] == 1
        assert response.json()["authoritative"][0]["payload"]["outcome"] == "independent"

        deleted = change(minutes=2, deleted=True)
        response = await client.post(
            ROOT,
            json={"generation": 0, "records": [deleted]},
            headers=bearer(TOKEN_A),
        )
        assert response.json()["accepted"] == 1
        assert response.json()["authoritative"][0]["deleted"] is True
        page = (await client.get(ROOT, headers=bearer(TOKEN_A))).json()
        assert page["records"][0]["deleted"] is True
        assert page["records"][0]["payload"] is None


async def test_cursor_pages_and_validation_are_bounded(settings):
    settings = secured(settings, auth_tokens=f"{STUDENT}:{TOKEN_A}")
    app = create_app(settings, router=ModelRouter({}))
    async with client_for(app) as client:
        records = [change(record_id=f"practice-{n}", minutes=n) for n in range(3)]
        await client.post(
            ROOT,
            json={"generation": 0, "records": records},
            headers=bearer(TOKEN_A),
        )
        first = (await client.get(f"{ROOT}?limit=2", headers=bearer(TOKEN_A))).json()
        assert len(first["records"]) == 2 and first["hasMore"] is True
        second = (
            await client.get(
                f"{ROOT}?after={first['cursor']}&limit=2",
                headers=bearer(TOKEN_A),
            )
        ).json()
        assert len(second["records"]) == 1 and second["hasMore"] is False
        assert {item["id"] for item in [*first["records"], *second["records"]]} == {
            "practice-0",
            "practice-1",
            "practice-2",
        }

        future = change(minutes=20)
        assert (
            await client.post(
                ROOT,
                json={"generation": 0, "records": [future]},
                headers=bearer(TOKEN_A),
            )
        ).status_code == 422
        no_payload = {**change(), "payload": None}
        assert (
            await client.post(
                ROOT,
                json={"generation": 0, "records": [no_payload]},
                headers=bearer(TOKEN_A),
            )
        ).status_code == 422


async def test_account_wipe_only_affects_the_authenticated_student(settings):
    settings = secured(
        settings,
        auth_tokens=f"{STUDENT}:{TOKEN_A},student-other:{OTHER}",
    )
    app = create_app(settings, router=ModelRouter({}))
    async with client_for(app) as client:
        for token, record_id in ((TOKEN_A, "mine"), (OTHER, "theirs")):
            await client.post(
                ROOT,
                json={"generation": 0, "records": [change(record_id=record_id)]},
                headers=bearer(token),
            )
        assert (await client.delete(ROOT, headers=bearer(TOKEN_A))).status_code == 204
        assert (await client.get(ROOT, headers=bearer(TOKEN_A))).json()["records"] == []
        assert (await client.get(ROOT, headers=bearer(TOKEN_A))).json()["generation"] == 1
        assert (await client.get(ROOT, headers=bearer(OTHER))).json()["records"][0][
            "id"
        ] == "theirs"


async def test_wipe_advances_generation_and_rejects_stale_offline_uploads(settings):
    settings = secured(settings, auth_tokens=f"{STUDENT}:{TOKEN_A},{STUDENT}:{TOKEN_B}")
    app = create_app(settings, router=ModelRouter({}))
    async with client_for(app) as client:
        await client.post(
            ROOT,
            json={"generation": 0, "records": [change()]},
            headers=bearer(TOKEN_A),
        )
        assert (await client.delete(ROOT, headers=bearer(TOKEN_A))).status_code == 204

        stale = await client.post(
            ROOT,
            json={"generation": 0, "records": [change(value="stale")]},
            headers=bearer(TOKEN_B),
        )
        assert stale.status_code == 409

        current = await client.get(ROOT, headers=bearer(TOKEN_B))
        assert current.json()["generation"] == 1
        assert current.json()["records"] == []

        fresh = await client.post(
            ROOT,
            json={"generation": 1, "records": [change(value="fresh")]},
            headers=bearer(TOKEN_B),
        )
        assert fresh.status_code == 200
        assert fresh.json()["accepted"] == 1


async def test_clear_retry_and_credential_switch_cannot_delete_new_or_other_records(settings):
    settings = secured(
        settings,
        auth_tokens=f"{STUDENT}:{TOKEN_A},{STUDENT}:{TOKEN_B},student-other:{OTHER}",
    )
    app = create_app(settings, router=ModelRouter({}))
    request = {"accountId": STUDENT, "generation": 0}
    async with client_for(app) as client:
        for owner, token in ((STUDENT, TOKEN_A), ("student-other", OTHER)):
            response = await client.post(
                ROOT,
                json={"accountId": owner, "generation": 0, "records": [change(record_id=owner)]},
                headers=bearer(token),
            )
            assert response.status_code == 200

        wrong_account = await client.post(f"{ROOT}/clear", json=request, headers=bearer(OTHER))
        assert wrong_account.status_code == 409
        wrong_push = await client.post(
            ROOT,
            json={**request, "records": [change(record_id="wrong-account")]},
            headers=bearer(OTHER),
        )
        assert wrong_push.status_code == 409
        assert [
            row["id"] for row in (await client.get(ROOT, headers=bearer(OTHER))).json()["records"]
        ] == ["student-other"]

        future = await client.post(
            f"{ROOT}/clear", json={**request, "generation": 1}, headers=bearer(TOKEN_A)
        )
        assert future.status_code == 409
        cleared = await client.post(f"{ROOT}/clear", json=request, headers=bearer(TOKEN_A))
        assert cleared.json() == {"generation": 1}
        fresh = await client.post(
            ROOT,
            json={**request, "generation": 1, "records": [change(record_id="after-clear")]},
            headers=bearer(TOKEN_B),
        )
        assert fresh.status_code == 200
        retry = await client.post(f"{ROOT}/clear", json=request, headers=bearer(TOKEN_A))
        assert retry.json() == {"generation": 1}
        restored = (await client.get(ROOT, headers=bearer(TOKEN_B))).json()
        assert [row["id"] for row in restored["records"]] == ["after-clear"]
