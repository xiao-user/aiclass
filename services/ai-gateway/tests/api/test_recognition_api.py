"""识题接口：用预设版面（真实 PP-StructureV3 输出）走完整流水线。"""

import json
from pathlib import Path

import cv2
import numpy as np

from aigateway.harness.models import ModelRouter, ScriptedModel, Tier
from aigateway.main import create_app
from aigateway.recognition.engines import FakeEngine, FakeLineEngine, FakeOrientationEngine

from ..recognition.samples import HEIGHT, LINES, MODEL_READ, WIDTH
from .helpers import client_for

FIXTURES = Path(__file__).parents[1] / "fixtures"


def exam_app(settings):
    engine = FakeEngine.from_paddle_fixture(FIXTURES / "paddle_page_exam.json")
    return create_app(settings, router=ModelRouter({}), engine=engine)


async def upload(client, mode="page", data=None):
    image = data if data is not None else (FIXTURES / "page_exam.png").read_bytes()
    return await client.post(
        "/v1/recognitions",
        files={"image": ("page.png", image, "image/png")},
        data={"mode": mode, "grade": "grade7"},
    )


async def test_page_is_split_into_problems_with_regions_and_figures(settings):
    async with client_for(exam_app(settings)) as client:
        response = await upload(client)
        assert response.status_code == 200
        problems = response.json()["problems"]
        assert [p["recognition"]["label"] for p in problems] == list("1234567")

        first = problems[0]
        assert first["type"] == "choice" and len(first["options"]) == 4
        region = first["recognition"]["region"]
        assert 0 < region["x"] < 0.2 and 0 < region["width"] <= 1

        fifth = problems[4]
        assert fifth["bankHit"] is True and fifth["id"] == "demo-discount"

        sixth = problems[5]
        assert len(sixth["figures"]) == 1
        figure = await client.get(sixth["figures"][0]["url"])
        assert figure.status_code == 200 and figure.headers["content-type"] == "image/png"
        assert figure.content[:4] == b"\x89PNG"


async def test_files_endpoint_rejects_unknown_or_malicious_ids(settings):
    async with client_for(exam_app(settings)) as client:
        assert (await client.get("/v1/files/../../etc/passwd")).status_code == 404
        assert (await client.get("/v1/files/fig_0000.png")).status_code == 404


async def test_invalid_image_is_422(settings):
    async with client_for(exam_app(settings)) as client:
        response = await upload(client, data=b"not an image")
    assert response.status_code == 422
    assert response.json()["error"]["code"] == "invalid_input"


async def test_single_mode_does_not_ask_engine_to_rectify(settings):
    app = exam_app(settings)
    async with client_for(app) as client:
        await upload(client, mode="single")
    assert app.state.container.engine.calls == [False]


async def test_vlm_page_regions_are_refined_with_text_lines(settings):
    model = ScriptedModel([json.dumps(MODEL_READ, ensure_ascii=False)], name="test:vision")
    app = create_app(
        settings.model_copy(update={"ocr_engine": "vlm"}),
        router=ModelRouter({Tier.vision: [model]}),
        lines=FakeLineEngine(LINES),
        orientation=FakeOrientationEngine(),
    )
    page = cv2.imencode(".png", np.full((HEIGHT, WIDTH, 3), 255, dtype=np.uint8))[1].tobytes()

    async with client_for(app) as client:
        health = (await client.get("/healthz")).json()
        response = await upload(client, data=page)

    assert health["ocr"]["lines"] == "fake-lines"
    first, second = (p["recognition"]["region"] for p in response.json()["problems"])
    assert first["y"] <= 100 / HEIGHT and first["y"] + first["height"] >= 162 / HEIGHT
    assert second["y"] <= 330 / HEIGHT and second["y"] + second["height"] >= 392 / HEIGHT


async def test_a_sideways_page_comes_back_turned_upright_with_regions_relative_to_it(settings):
    upright = np.full((HEIGHT, WIDTH, 3), 255, dtype=np.uint8)
    upright[:200, :300] = 0
    sideways = cv2.rotate(upright, cv2.ROTATE_90_CLOCKWISE)
    assert sideways.shape[:2] == (WIDTH, HEIGHT)
    model = ScriptedModel([json.dumps(MODEL_READ, ensure_ascii=False)], name="test:vision")
    app = create_app(
        settings.model_copy(update={"ocr_engine": "vlm"}),
        router=ModelRouter({Tier.vision: [model]}),
        lines=FakeLineEngine(LINES),
        orientation=FakeOrientationEngine(90, 0.92),
    )

    async with client_for(app) as client:
        response = await upload(client, data=cv2.imencode(".png", sideways)[1].tobytes())
        body = response.json()
        page = body["page"]
        assert (page["width"], page["height"]) == (WIDTH, HEIGHT)
        file = await client.get(page["url"])

    served = cv2.imdecode(np.frombuffer(file.content, np.uint8), cv2.IMREAD_COLOR)
    assert served.shape[:2] == (HEIGHT, WIDTH)
    assert served[:200, :300].mean() < 40 and served[:200, -300:].mean() > 215
    first, second = (p["recognition"]["region"] for p in body["problems"])
    assert first["y"] <= 100 / HEIGHT and first["y"] + first["height"] >= 162 / HEIGHT
    assert second["y"] <= 330 / HEIGHT and second["y"] + second["height"] >= 392 / HEIGHT


async def test_legacy_wire_bytes_and_prefetch_are_unchanged_except_textbook(
    settings, monkeypatch, tmp_path
):
    from aigateway.protocol.base import Grade, TextbookEdition
    from aigateway.recognition.layout import QuestionDraft

    from ..recognition.test_service import FIRST_STEM, photo, service_for

    monkeypatch.setattr("secrets.token_hex", lambda n: "a" * (2 * n))
    calls = []
    service = service_for(
        tmp_path, [QuestionDraft(FIRST_STEM)], prefetch=lambda *args: calls.append(args)
    )
    app = create_app(settings, router=ModelRouter({}), engine=FakeEngine())
    app.state.container.recognition = service
    expected = (
        '{"problems":[{"id":"prb_aaaaaaaaaaaa","subject":"math","grade":"grade8",'
        '"type":"solve","stem":"解一元一次方程 $2x+1=7$。","options":[],"figures":[],'
        '"knowledgePointIds":["equation"],"bankHit":false,"recognition":{"confidence":1.0}}]}'
    ).encode()
    async with client_for(app) as client:
        for textbook in (None, "bnu"):
            response = await client.post(
                "/v1/recognitions",
                files={"image": ("p.png", photo())},
                data={"grade": "grade8", **({"textbook": textbook} if textbook else {})},
            )
            assert response.status_code == 200 and response.content == expected
        assert len(calls) == 2 and [c[2] for c in calls] == [
            TextbookEdition.pep,
            TextbookEdition.bnu,
        ]
        assert all(c[1] == Grade.grade8 and c[0].knowledge_point_ids == [] for c in calls)
        page = await client.post(
            "/v1/recognitions",
            files={"image": ("p.png", photo())},
            data={"grade": "grade8", "mode": "page"},
        )
        assert page.content == expected and len(calls) == 2
        service._extractor.drafts = []
        empty = await client.post("/v1/recognitions", files={"image": ("p.png", photo())})
        assert empty.content == b'{"problems":[]}'
        invalid = await client.post("/v1/recognitions", files={"image": ("p.png", b"bad")})
        assert invalid.status_code == 422 and invalid.json()["error"]["code"] == "invalid_input"
