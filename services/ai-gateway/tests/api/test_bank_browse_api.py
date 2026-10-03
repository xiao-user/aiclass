"""题库浏览（开发环境）：翻页、筛选、搜索；不带答案；生产环境不开放；要令牌的环境照常校验。"""

import json

import pytest

from aigateway.bank import BankRecord
from aigateway.bank.entries import RecordAnswer, RecordFigure, RecordSource
from aigateway.harness.models import ModelRouter
from aigateway.main import create_app
from aigateway.protocol.base import Grade, ProblemType

from .helpers import client_for
from .test_ops_api import TOKENS, bearer, secured

OPTIONS = [{"key": k, "text": f"${n}$"} for k, n in zip("abcd", (1, 2, 3, 4), strict=True)]
ANALYSIS = "解：参考解析，只给备课模型看。"


def record(
    number: int, grade: Grade, kind: ProblemType, stem: str, *, figure: bool = False
) -> BankRecord:
    choice = kind is ProblemType.choice
    return BankRecord(
        id=f"cmm-{number}",
        grade=grade,
        type=kind,
        stem=stem,
        options=OPTIONS if choice else [],
        figures=[RecordFigure(file=f"cmm-{number + 100}.jpg", caption="图1")] if figure else [],
        answer=RecordAnswer(kind="choice" if choice else "number", value="b" if choice else "7"),
        analysis=ANALYSIS,
        source=RecordSource(dataset="test", license="MIT", id=str(number)),
    )


RECORDS = [
    record(1, Grade.grade7, ProblemType.choice, "有理数 $a$ 的相反数是 $-3$，则 $a$ 等于（　　）"),
    record(2, Grade.grade7, ProblemType.fill, "计算：$3+4=$ ____"),
    record(3, Grade.grade8, ProblemType.choice, "如图，在三角形 $ABC$ 中，求 $AC$", figure=True),
    record(4, Grade.grade8, ProblemType.solve, "如图，Triangle 的面积是多少？", figure=True),
    record(5, Grade.grade9, ProblemType.fill, "三角形的内角和是 ____ 度，$180$"),
]


@pytest.fixture
def bank_settings(settings, tmp_path):
    directory = tmp_path / "bank"
    (directory / "figures").mkdir(parents=True)
    for r in RECORDS:
        for f in r.figures:
            (directory / "figures" / f.file).write_bytes(b"\xff\xd8\xff\xd9")
    (directory / "bank.jsonl").write_text(
        "\n".join(json.dumps(r.model_dump(mode="json"), ensure_ascii=False) for r in RECORDS)
        + "\n",
        "utf-8",
    )
    return settings.model_copy(update={"bank_dir": directory})


async def browse(app, **params):
    # 只看测试题库里的（题号都带 cmm-）：默认题库里还有几道教研脚本题
    params.setdefault("q", "cmm-")
    async with client_for(app) as client:
        response = await client.get("/v1/problems/bank", params=params)
    assert response.status_code == 200, response.text
    return response.json()


def ids(page) -> list[str]:
    return [p["id"] for p in page["problems"]]


async def test_browse_pages_through_the_bank_in_order(bank_settings):
    app = create_app(bank_settings, router=ModelRouter({}))
    first = await browse(app, limit=2)
    assert first["total"] == 5 and ids(first) == ["cmm-1", "cmm-2"]
    second = await browse(app, limit=2, offset=2)
    assert ids(second) == ["cmm-3", "cmm-4"]
    last = await browse(app, limit=2, offset=4)
    assert ids(last) == ["cmm-5"] and last["total"] == 5
    assert (await browse(app, offset=50))["problems"] == []


async def test_browse_gives_problems_in_the_recognition_shape_without_answers(bank_settings):
    app = create_app(bank_settings, router=ModelRouter({}))
    page = await browse(app, q="cmm-3")
    problem = page["problems"][0]
    assert problem["bankHit"] is True and problem["grade"] == "grade8"
    assert problem["figures"] == [
        {"id": "fig1", "url": "/v1/problems/figures/cmm-103.jpg", "caption": "图1"}
    ]
    choice = (await browse(app, q="cmm-1"))["problems"][0]
    assert [o["key"] for o in choice["options"]] == ["a", "b", "c", "d"]
    # 产品底线：标准答案和解析不下发
    text = json.dumps(page, ensure_ascii=False) + json.dumps(choice, ensure_ascii=False)
    assert "answer" not in text and "analysis" not in text and "参考解析" not in text


async def test_browse_filters_by_grade_type_and_figures(bank_settings):
    app = create_app(bank_settings, router=ModelRouter({}))
    assert ids(await browse(app, grade="grade8")) == ["cmm-3", "cmm-4"]
    assert ids(await browse(app, type="fill")) == ["cmm-2", "cmm-5"]
    assert ids(await browse(app, figures="true")) == ["cmm-3", "cmm-4"]
    assert ids(await browse(app, figures="false")) == ["cmm-1", "cmm-2", "cmm-5"]
    both = await browse(app, grade="grade8", type="choice", figures="true")
    assert ids(both) == ["cmm-3"] and both["total"] == 1
    assert (await browse(app, grade="grade9", type="choice"))["total"] == 0


async def test_browse_searches_ids_and_words_ignoring_case(bank_settings):
    app = create_app(bank_settings, router=ModelRouter({}))
    assert ids(await browse(app, q="CMM-4")) == ["cmm-4"]
    assert ids(await browse(app, q="三角形")) == ["cmm-3", "cmm-5"]
    assert ids(await browse(app, q="triangle 的面积")) == [
        "cmm-4"
    ]  # 题干里写的是 Triangle：不区分大小写
    assert ids(await browse(app, q="  相反数 ")) == ["cmm-1"]
    assert (await browse(app, q="没有这个词"))["total"] == 0


@pytest.mark.parametrize(
    "params",
    [{"limit": 0}, {"limit": 101}, {"offset": -1}, {"grade": "grade5"}, {"type": "essay"}],
)
async def test_browse_rejects_bad_parameters(bank_settings, params):
    app = create_app(bank_settings, router=ModelRouter({}))
    async with client_for(app) as client:
        assert (await client.get("/v1/problems/bank", params=params)).status_code == 422


async def test_browse_is_closed_in_production(bank_settings):
    prod = secured(bank_settings, app_env="prod")
    app = create_app(prod, router=ModelRouter({}))
    async with client_for(app) as client:
        token = TOKENS.split(":")[1].split(",")[0]
        response = await client.get("/v1/problems/bank", headers=bearer(token))
        assert response.status_code == 404
        # 配图接口不受影响（识题命中题库时客户端要用）
        figure = await client.get("/v1/problems/figures/cmm-103.jpg", headers=bearer(token))
        assert figure.status_code == 200


async def test_browse_needs_a_token_in_token_mode(bank_settings):
    app = create_app(secured(bank_settings), router=ModelRouter({}))
    async with client_for(app) as client:
        assert (await client.get("/v1/problems/bank")).status_code == 401
        token = TOKENS.split(":")[1].split(",")[0]
        ok = await client.get("/v1/problems/bank", params={"q": "cmm-"}, headers=bearer(token))
        assert ok.status_code == 200 and ok.json()["total"] == 5
