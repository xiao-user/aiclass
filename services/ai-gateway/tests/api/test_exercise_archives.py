from hashlib import sha256

from httpx import ASGITransport, AsyncClient

from aigateway.harness.models import ModelRouter
from aigateway.main import create_app

from .helpers import client_for
from .test_classroom_api import BOARD
from .test_ops_api import TOKENS, bearer, secured

ROOT = "/v1/classroom/archives"
LESSON = f"{ROOT}/les_history"
OTHER_BOARD = "board-other:tok-dddddddddddddddd"


async def test_archives_survive_new_app_and_retries(settings):
    settings = secured(settings, auth_board_tokens=f"{BOARD},{OTHER_BOARD}")
    author = bearer(BOARD.split(":")[1])
    other = bearer(OTHER_BOARD.split(":")[1])
    student = bearer(TOKENS.split(",")[0].split(":")[1])
    image = b"\x89PNG\r\n\x1a\nimage"
    name = f"{sha256(image).hexdigest()}.png"
    figure_path = f"/v1/classroom/archive-figures/{name}"
    archive = {
        "lessonId": "les_history",
        "className": "一班",
        "startedAt": 100,
        "endedAt": 200,
        "revision": 5,
        "exerciseCount": 1,
        "exercises": [{"submitted": 2}],
        "items": [{"figureUrls": [f"/files/{name}"]}],
        "events": [{"t": "answer.accepted"}],
        "figures": [f"/files/{name}"],
    }
    app = create_app(settings, router=ModelRouter({}))
    async with client_for(app) as client:
        assert (await client.get(ROOT)).status_code == 401
        assert (await client.get(ROOT, headers=student)).status_code == 403
        assert (await client.put(LESSON, json=archive, headers=student)).status_code == 403
        assert (
            await client.put(figure_path, content=b"modified", headers=author)
        ).status_code == 422
        assert (await client.put(figure_path, content=image, headers=author)).status_code == 204
        for payload in (
            archive,
            archive,
            {**archive, "revision": 4, "exercises": [{"submitted": 0}]},
        ):
            assert (await client.put(LESSON, json=payload, headers=author)).status_code == 204
        assert (
            await client.put(LESSON, json={**archive, "joinToken": "secret"}, headers=author)
        ).status_code == 422

    app = create_app(settings, router=ModelRouter({}))
    async with client_for(app) as client:
        page = (await client.get(ROOT, headers=author)).json()
        assert [entry["revision"] for entry in page["lessons"]] == [5]
        assert not page["more"]
        report = (await client.get(LESSON, headers=author)).json()
        assert report["exercises"] == [{"submitted": 2}]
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
