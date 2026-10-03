"""题库配图：下发接口、识题命中题库时用题库的图、讲题时把图交给模型。"""

import io
import json

import numpy as np
import pytest
from PIL import Image

from aigateway.bank import BankEntry, BankRecord, LocalQuestionBank, Reference, SourceInfo
from aigateway.bank.entries import RecordAnswer, RecordFigure, RecordSource
from aigateway.harness import Harness
from aigateway.harness.models import ModelRouter, ScriptedModel, Tier
from aigateway.harness.tools import MATH_TOOLS, ToolRegistry
from aigateway.main import create_app
from aigateway.protocol.base import Grade, ProblemType
from aigateway.protocol.problem import Problem, ProblemFigure
from aigateway.recognition.files import FileStore
from aigateway.recognition.layout import QuestionDraft
from aigateway.recognition.service import RecognitionService

from .helpers import client_for, completed, parse_sse
from .test_ops_api import TOKENS, bearer, secured
from .test_tutor_api import PLAN

STEM = (
    "如图，在 $\\triangle ABC$ 中，$\\angle C=90^{\\circ}$，$AB=10$，$BC=6$，则 $AC$ 的长为（　　）"
)


def jpeg(width: int = 120, height: int = 90) -> bytes:
    out = io.BytesIO()
    Image.new("RGB", (width, height), "white").save(out, "JPEG")
    return out.getvalue()


def write_bank(directory) -> None:
    """一道带配图的题库题：题库文件 + figures/ 下的图片。"""
    (directory / "figures").mkdir(parents=True)
    (directory / "figures" / "cmm-5810.jpg").write_bytes(jpeg())
    record = BankRecord(
        id="cmm-4130",
        grade=Grade.grade8,
        type=ProblemType.choice,
        stem=STEM,
        options=[
            {"key": k, "text": t} for k, t in zip("abcd", ("$6$", "$7$", "$8$", "$9$"), strict=True)
        ],
        figures=[RecordFigure(file="cmm-5810.jpg", caption="图1")],
        answer=RecordAnswer(kind="choice", value="c"),
        analysis="勾股定理：$AC=\\sqrt{10^{2}-6^{2}}=8$。",
        source=RecordSource(dataset="test", license="MIT", id="4130"),
    )
    (directory / "bank.jsonl").write_text(
        json.dumps(record.model_dump(mode="json"), ensure_ascii=False) + "\n", "utf-8"
    )


@pytest.fixture
def figure_settings(settings, tmp_path):
    bank_dir = tmp_path / "bank"
    write_bank(bank_dir)
    return settings.model_copy(update={"bank_dir": bank_dir})


async def test_bank_figures_are_served_with_the_image_type(figure_settings):
    app = create_app(figure_settings, router=ModelRouter({}))
    async with client_for(app) as client:
        ok = await client.get("/v1/problems/figures/cmm-5810.jpg")
        assert ok.status_code == 200 and ok.headers["content-type"] == "image/jpeg"
        assert ok.content == jpeg() and "max-age" in ok.headers["cache-control"]
        assert (await client.get("/v1/problems/figures/cmm-1.jpg")).status_code == 404
        # 路径穿越：既不能读到别的文件，也不能读到题库目录下的题库文件
        for name in ("..%2Fbank.jsonl", "%2e%2e%2fbank.jsonl", "bank.jsonl", ".jpg"):
            assert (await client.get(f"/v1/problems/figures/{name}")).status_code == 404


async def test_figures_need_a_token_in_token_mode(figure_settings):
    app = create_app(secured(figure_settings), router=ModelRouter({}))
    async with client_for(app) as client:
        assert (await client.get("/v1/problems/figures/cmm-5810.jpg")).status_code == 401
        ok = await client.get(
            "/v1/problems/figures/cmm-5810.jpg", headers=bearer(TOKENS.split(":")[1].split(",")[0])
        )
        assert ok.status_code == 200


def test_the_bank_gives_the_problem_its_figure_addresses(figure_settings):
    app = create_app(figure_settings, router=ModelRouter({}))
    bank = app.state.container.tutor._bank
    entry = bank.by_id("cmm-4130")
    assert [(f.id, f.url, f.caption) for f in entry.problem.figures] == [
        ("fig1", "/v1/problems/figures/cmm-5810.jpg", "图1")
    ]
    assert app.state.container.bank_stats["with_figures"] == 1


def test_bank_hit_uses_the_banks_figures_not_the_photos_crops(tmp_path):
    entry = BankEntry(
        problem=Problem(
            id="cmm-4130",
            grade=Grade.grade8,
            type=ProblemType.solve,
            stem=STEM,
            figures=[ProblemFigure(id="fig1", url="/v1/problems/figures/cmm-5810.jpg")],
        ),
        reference=Reference("number", "8"),
        source=SourceInfo("test", "MIT", "4130"),
    )
    service = RecognitionService(
        extractor=None,  # type: ignore[arg-type]
        bank=LocalQuestionBank([entry]),
        files=FileStore(tmp_path / "files"),
        harness=Harness(ModelRouter({}), ToolRegistry(MATH_TOOLS)),
        knowledge=[],
    )
    page = np.full((200, 200, 3), 255, np.uint8)
    photo = QuestionDraft(stem=STEM, figure_boxes=[(10, 10, 80, 80)], bbox=(0, 0, 200, 200))
    hit = service._to_problem(photo, page, Grade.grade8, [])
    assert hit.bank_hit and [f.url for f in hit.figures] == ["/v1/problems/figures/cmm-5810.jpg"]
    # 没命中题库：照片裁出来的图
    other = service._to_problem(
        QuestionDraft(stem="完全不同的一道题 $x+1=3$，求 $x$", figure_boxes=[(10, 10, 80, 80)]),
        page,
        Grade.grade8,
        [],
    )
    assert not other.bank_hit and other.figures[0].url.startswith("/v1/files/")


async def test_session_on_a_bank_problem_shows_the_model_its_figure(figure_settings):
    model = ScriptedModel(
        {
            "讲题脚本": [json.dumps(PLAN, ensure_ascii=False)],
            "独立解出": [],
        },
        name="test:reasoning",
    )
    app = create_app(figure_settings, router=ModelRouter({Tier.reasoning: [model]}))
    # 客户端交来的题只有题号（图片没下载成功之类）：网关以题库的为准，模型照样能看到图
    body = {
        "sessionId": "s1",
        "problem": {"id": "cmm-4130", "stem": STEM},
        "context": {"grade": "grade8", "textbook": "pep", "hintStrictness": "standard"},
    }
    async with client_for(app) as client:
        response = await client.post("/v1/tutor/sessions", json=body)
        assert completed(parse_sse(response.text))["awaiting"]["kind"] in ("choice", "text")
        await client.post(
            "/v1/tutor/sessions/s1/turns",
            json={"input": {"type": "text", "text": "已知直角三角形"}},
        )
    plan_request = next(r for r in model.requests if "讲题脚本" in r.messages[0].content)
    assert any(m.has_images for m in plan_request.messages)
