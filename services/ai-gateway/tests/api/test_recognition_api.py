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

        # 第 5 题与题库里的示例题是同一道：用题库的题干和 ID，讲题时用教研脚本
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
    # 模型把题 1 的框估偏了（偏下 6% 页高）；文字行引擎读到的位置是准的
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
    # 区域是相对页面的 0～1：题 1 的文字在 100～162 / 1400，框拉回去包住它
    assert first["y"] <= 100 / HEIGHT and first["y"] + first["height"] >= 162 / HEIGHT
    assert second["y"] <= 330 / HEIGHT and second["y"] + second["height"] >= 392 / HEIGHT


async def test_a_sideways_page_comes_back_turned_upright_with_regions_relative_to_it(settings):
    # 平板横着拍竖着的纸：页面图里字是侧的。网关先把它转正再读，并把转正的页面图交给客户端，
    # 题的区域是相对这张图的（客户端显示和裁图都以它为准）
    upright = np.full((HEIGHT, WIDTH, 3), 255, dtype=np.uint8)
    upright[:200, :300] = 0  # 左上角一块黑：转没转对看得出来
    sideways = cv2.rotate(upright, cv2.ROTATE_90_CLOCKWISE)  # 顺时针转了 90°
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
        assert (page["width"], page["height"]) == (WIDTH, HEIGHT)  # 转正后的尺寸，不是上传的
        file = await client.get(page["url"])

    served = cv2.imdecode(np.frombuffer(file.content, np.uint8), cv2.IMREAD_COLOR)
    assert served.shape[:2] == (HEIGHT, WIDTH)
    assert served[:200, :300].mean() < 40 and served[:200, -300:].mean() > 215  # 黑块在左上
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
        # 旧整页模式仍不预热；请求、响应均没有新增字段。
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
