import json
from hashlib import sha256
from pathlib import Path

from httpx import ASGITransport, AsyncClient

from aigateway.classroom.archive_contract import archive_schema
from aigateway.classroom.archives import Archives
from aigateway.harness.models import ModelRouter
from aigateway.main import create_app

from .helpers import client_for
from .test_classroom_api import BOARD
from .test_ops_api import TOKENS, bearer, secured

ROOT = "/v1/classroom/archives"
BOARD_ROOT = Path(__file__).resolve().parents[4] / "apps/board"
ARCHIVE = json.loads((BOARD_ROOT / "test/fixtures/legacy-exercise-archive.json").read_bytes())
LESSON = f"{ROOT}/{ARCHIVE['lessonId']}"
OTHER_BOARD = "board-other:tok-dddddddddddddddd"


async def test_archives_survive_new_app_and_retries(settings):
    settings = secured(settings, auth_board_tokens=f"{BOARD},{OTHER_BOARD}")
    author = bearer(BOARD.split(":")[1])
    other = bearer(OTHER_BOARD.split(":")[1])
    student = bearer(TOKENS.split(",")[0].split(":")[1])
    image = b"\x89PNG\r\n\x1a\n"
    name = f"{sha256(image).hexdigest()}.png"
    figure_path = f"/v1/classroom/archive-figures/{name}"
    archive = ARCHIVE
    app = create_app(settings, router=ModelRouter({}))
    async with client_for(app) as client:
        assert (await client.get(ROOT)).status_code == 401
        assert (await client.get(ROOT, headers=student)).status_code == 403
        assert (await client.put(LESSON, json=archive, headers=student)).status_code == 403
        assert (
            await client.put(figure_path, content=b"modified", headers=author)
        ).status_code == 422
        assert (await client.put(figure_path, content=image, headers=author)).status_code == 204
        insert = {**author, "If-None-Match": "*"}
        assert (await client.put(LESSON, json=archive, headers=insert)).status_code == 204
        assert (
            await client.put(
                LESSON,
                json={**archive, "title": "旧数据覆盖", "revision": archive["revision"] + 100},
                headers=insert,
            )
        ).status_code == 412
        current = (await client.get(ROOT, headers=author)).json()["lessons"][0]
        assert current["revision"] == archive["revision"]
        assert current["title"] == archive.get("title")
        for payload in (
            archive,
            archive,
            {**archive, "revision": 4, "exercises": [{**archive["exercises"][0], "submitted": 0}]},
        ):
            assert (await client.put(LESSON, json=payload, headers=author)).status_code == 204
        assert (
            await client.put(LESSON, json={**archive, "joinToken": "secret"}, headers=author)
        ).status_code == 422

        bad_item = {**archive["items"][0], "figureUrls": [12]}
        for payload in ({**archive, "items": [bad_item]}, {**archive, "schemaVersion": 2}):
            assert (await client.put(LESSON, json=payload, headers=author)).status_code == 422

    app = create_app(settings, router=ModelRouter({}))
    async with client_for(app) as client:
        page = (await client.get(ROOT, headers=author)).json()
        assert [entry["revision"] for entry in page["lessons"]] == [archive["revision"]]
        assert not page["more"]
        report = (await client.get(LESSON, headers=author)).json()
        assert report["schemaVersion"] == 1
        assert report["exercises"] == archive["exercises"]
        assert report["items"] == archive["items"]
        assert (await client.get(figure_path, headers=author)).content == image
        assert (await client.get(ROOT, headers=other)).json()["lessons"] == []
        assert (await client.get(LESSON, headers=other)).status_code == 404
        assert (await client.get(figure_path, headers=other)).status_code == 404


async def test_dev_archives_are_local_only(settings):
    app = create_app(settings, router=ModelRouter({}))
    transport = ASGITransport(app=app, client=("192.0.2.1", 9999))
    async with AsyncClient(transport=transport, base_url="http://gateway") as client:
        assert (await client.get(ROOT)).status_code == 403


def test_reads_a_snapshot_already_persisted_by_the_old_gateway(settings):
    path = settings.data_dir / "classroom" / "exercises.sqlite3"
    store = Archives(path)
    summary = {
        k: v for k, v in ARCHIVE.items() if k not in {"exercises", "items", "events", "figures"}
    }
    with store.connect() as db:
        db.execute(
            "INSERT INTO lesson VALUES (?, ?, ?, ?, ?, ?)",
            (
                "local",
                ARCHIVE["lessonId"],
                ARCHIVE["startedAt"],
                ARCHIVE["revision"],
                json.dumps(summary),
                json.dumps(ARCHIVE),
            ),
        )
    detail = store.get("local", ARCHIVE["lessonId"])
    assert detail == {
        "schemaVersion": 1,
        **{key: ARCHIVE[key] for key in ("lessonId", "exercises", "items")},
    }
    with store.connect() as db:
        assert "schemaVersion" not in db.execute("SELECT payload FROM lesson").fetchone()[0]


def test_board_archive_schema_matches_gateway():
    checked_in = BOARD_ROOT / "src/main/gateway/archive-v1.schema.json"
    assert json.loads(checked_in.read_bytes()) == archive_schema()
