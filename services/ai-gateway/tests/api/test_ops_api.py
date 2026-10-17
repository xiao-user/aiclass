"""接口层的运营功能：令牌标签、限流、每日预算、管理接口、正式环境配置检查、备课预热。"""

import asyncio
import json

import pytest

from aigateway.bank import BankEntry, Reference
from aigateway.harness.models import ModelRouter, ScriptedModel, Tier
from aigateway.main import create_app
from aigateway.protocol.problem import Problem, ProblemOption
from aigateway.recognition.engines import FakeEngine
from aigateway.recognition.layout import LayoutBlock

from ..tutor_kit import body as start_body_kit
from ..tutor_kit import gateway
from .helpers import blocks, client_for, completed, parse_sse
from .test_recognition_api import FIXTURES, upload

SHIRT = {"id": "prb_new", "stem": "一件衣服原价 200 元，打八折后售价是多少元？"}
PLAN = {
    "final_answer": "售价是 160 元",
    "answers": [{"kind": "number", "value": "160", "unit": "元"}],
    "misconceptions": [],
    "steps": [
        {
            "phase": "strategy",
            "question": "打八折，就是把原价乘以多少？",
            "answer": {
                "kind": "choice",
                "value": "a",
                "choices": [{"key": "a", "text": "0.8"}, {"key": "b", "text": "0.2"}],
            },
            "hints": ["想想「八折」是原价的几成。", "八折就是原价的 80%。"],
            "on_correct": "对，八折就是乘以 0.8。",
        }
    ],
    "final_hints": ["用原价乘以 0.8。", "$200 \\times 0.8$ 等于多少？"],
    "summary_title": "打折问题",
    "method_points": ["打几折就是乘以零点几"],
}


def start_body(session_id="s1", problem=None):
    return start_body_kit(session_id, problem)


def generative_app(settings):
    app, _, _ = gateway(settings, plans=[PLAN], solve="160", light=False)
    return app


TOKENS = "ipad-liu:tok-aaaaaaaaaaaaaaaa,pad-test:tok-bbbbbbbbbbbbbbbb"


def secured(settings, **update):
    values = {"auth_mode": "token", "auth_tokens": TOKENS} | update
    return settings.model_copy(update=values)


def bearer(token: str) -> dict[str, str]:
    return {"Authorization": f"Bearer {token}"}


def start_with(client, token, session_id="s1"):
    return client.post("/v1/tutor/sessions", json=start_body(session_id), headers=bearer(token))


# ---------------------------------------------------------------- 令牌与限流


def test_tokens_may_carry_a_label(settings):
    config = secured(settings, auth_tokens="ipad-liu:tok-aaaaaaaaaaaaaaaa,tok-plain-1234567890")
    assert config.tokens["tok-aaaaaaaaaaaaaaaa"] == "ipad-liu"
    assert config.tokens["tok-plain-1234567890"].startswith(
        "client-"
    )  # 没写标签：用哈希，不暴露令牌


async def test_whoami_checks_the_token_without_calling_a_model(settings):
    app = create_app(secured(settings), router=ModelRouter({}))
    async with client_for(app) as client:
        assert (await client.get("/v1/whoami")).status_code == 401
        ok = await client.get("/v1/whoami", headers=bearer("tok-aaaaaaaaaaaaaaaa"))
        assert ok.status_code == 200 and ok.json() == {"client": "ipad-liu"}
    dev = create_app(settings, router=ModelRouter({}))
    async with client_for(dev) as client:
        assert (await client.get("/v1/whoami")).json() == {"client": "dev"}


async def test_heavy_endpoints_are_limited_per_client(settings):
    app = create_app(secured(settings, rate_limit_heavy_per_min=2), router=ModelRouter({}))
    async with client_for(app) as client:
        assert (await start_with(client, "tok-aaaaaaaaaaaaaaaa", "s1")).status_code == 200
        assert (await start_with(client, "tok-aaaaaaaaaaaaaaaa", "s2")).status_code == 200
        limited = await start_with(client, "tok-aaaaaaaaaaaaaaaa", "s3")
        assert limited.status_code == 429
        assert limited.json()["error"]["code"] == "rate_limited"
        assert int(limited.headers["retry-after"]) >= 1
        # 别的客户端不受影响；已经开始的会话继续讲不受限
        assert (await start_with(client, "tok-bbbbbbbbbbbbbbbb", "s4")).status_code == 200
        response = await client.post(
            "/v1/tutor/sessions/s1/turns",
            json={"input": {"type": "choice", "key": "b"}},
            headers=bearer("tok-aaaaaaaaaaaaaaaa"),
        )
        assert response.status_code == 200


async def test_normal_endpoints_have_their_own_limit(settings):
    app = create_app(secured(settings, rate_limit_per_min=3), router=ModelRouter({}))
    async with client_for(app) as client:
        await start_with(client, "tok-aaaaaaaaaaaaaaaa")
        statuses = [
            (
                await client.post(
                    "/v1/tutor/sessions/s1/cancel", headers=bearer("tok-aaaaaaaaaaaaaaaa")
                )
            ).status_code
            for _ in range(3)
        ]
    assert statuses == [204, 204, 429]  # 开始讲题也算一次


async def test_wrong_tokens_are_not_unlimited_guesses(settings):
    app = create_app(secured(settings), router=ModelRouter({}))
    async with client_for(app) as client:
        codes = [
            (
                await client.post("/v1/tutor/sessions", json=start_body(), headers=bearer("guess"))
            ).status_code
            for _ in range(22)
        ]
    assert codes[:20] == [401] * 20 and codes[20:] == [429, 429]


async def test_forwarded_address_is_only_trusted_behind_a_proxy(settings):
    async def attempts(trust: bool) -> list[int]:
        app = create_app(secured(settings, trust_proxy=trust), router=ModelRouter({}))
        async with client_for(app) as client:
            return [
                (
                    await client.post(
                        "/v1/tutor/sessions",
                        json=start_body(),
                        headers=bearer("guess") | {"X-Forwarded-For": f"10.0.0.{i}"},
                    )
                ).status_code
                for i in range(22)
            ]

    assert (await attempts(False))[-1] == 429  # 直连：伪造地址躲不开
    assert (await attempts(True))[-1] == 401  # 代理后面：按各自的真实地址算


# ---------------------------------------------------------------- 每日预算


async def test_budget_stops_new_sessions_but_not_running_ones(settings):
    app = create_app(secured(settings, daily_token_budget=100), router=ModelRouter({}))
    async with client_for(app) as client:
        assert (await start_with(client, "tok-aaaaaaaaaaaaaaaa", "s1")).status_code == 200
        app.state.container.usage.record(
            tier="light", model="test:m", prompt=80, completion=40, ms=1
        )
        refused = await start_with(client, "tok-aaaaaaaaaaaaaaaa", "s2")
        assert refused.status_code == 429 and "上限" in refused.json()["error"]["message"]
        assert int(refused.headers["retry-after"]) > 0
        running = await client.post(
            "/v1/tutor/sessions/s1/turns",
            json={"input": {"type": "choice", "key": "b"}},
            headers=bearer("tok-aaaaaaaaaaaaaaaa"),
        )
        assert running.status_code == 200


async def test_per_client_budget_only_stops_that_client(settings):
    app = create_app(secured(settings, daily_token_budget_per_client=100), router=ModelRouter({}))
    async with client_for(app) as client:
        token = None
        from aigateway.ops import client_label

        token = client_label.set("ipad-liu")
        try:
            app.state.container.usage.record(
                tier="light", model="test:m", prompt=80, completion=40, ms=1
            )
        finally:
            client_label.reset(token)
        assert (await start_with(client, "tok-aaaaaaaaaaaaaaaa", "s1")).status_code == 429
        assert (await start_with(client, "tok-bbbbbbbbbbbbbbbb", "s2")).status_code == 200


# ---------------------------------------------------------------- 管理接口


async def test_admin_endpoints_need_their_own_token(settings):
    closed = create_app(secured(settings), router=ModelRouter({}))
    async with client_for(closed) as client:
        assert (await client.get("/v1/admin/usage", headers=bearer("anything"))).status_code == 404

    app = create_app(
        secured(settings, admin_token="admin-zzzzzzzzzzzzzzzz"), router=ModelRouter({})
    )
    async with client_for(app) as client:
        assert (await client.get("/v1/admin/usage")).status_code == 401
        # 学生令牌进不了管理接口
        assert (
            await client.get("/v1/admin/usage", headers=bearer("tok-aaaaaaaaaaaaaaaa"))
        ).status_code == 401
        admin = bearer("admin-zzzzzzzzzzzzzzzz")
        usage = await client.get("/v1/admin/usage", headers=admin)
        assert usage.status_code == 200 and usage.json()["tokens"] == 0
        app.state.container.review.add("solutions_disagree", stem="某题")
        review = await client.get("/v1/admin/review", headers=admin)
        assert review.json()["items"][0]["kind"] == "solutions_disagree"
        status = (await client.get("/v1/admin/status", headers=admin)).json()
        assert status["bank"]["total"] >= 3 and "plans" in status


# ---------------------------------------------------------------- 正式环境配置


def test_prod_refuses_to_start_without_tokens(settings):
    for bad in (
        {"app_env": "prod"},  # 没开令牌校验
        {"app_env": "prod", "auth_mode": "token"},  # 开了但没有令牌
        {"app_env": "prod", "auth_mode": "token", "auth_tokens": "short"},  # 令牌太短
        {
            "app_env": "prod",
            "auth_mode": "token",
            "auth_tokens": TOKENS,
            "admin_token": "tok-aaaaaaaaaaaaaaaa",
        },
    ):
        with pytest.raises(RuntimeError, match="正式环境"):
            create_app(settings.model_copy(update=bad), router=ModelRouter({}))


async def test_prod_health_check_does_not_reveal_configuration(settings):
    app = create_app(
        settings.model_copy(
            update={"app_env": "prod", "auth_mode": "token", "auth_tokens": TOKENS}
        ),
        router=ModelRouter({}),
    )
    async with client_for(app) as client:
        assert (await client.get("/healthz")).json() == {"status": "ok"}
    dev = create_app(settings, router=ModelRouter({}))
    async with client_for(dev) as client:
        assert "models" in (await client.get("/healthz")).json()


# ---------------------------------------------------------------- 备课预热


def prepare_body(problem=SHIRT):
    return {"problem": problem, "context": {"grade": "grade7"}}


async def test_prepare_endpoint_plans_ahead_so_the_lesson_starts_ready(settings):
    app = generative_app(settings)
    reasoning = app.state.container.harness.router._tiers[Tier.reasoning][0]
    async with client_for(app) as client:
        response = await client.post("/v1/problems/prepare", json=prepare_body())
        assert response.status_code == 202
        await asyncio.gather(*app.state.container.tutor.plans._inflight.values())
        opening = parse_sse(
            (await client.post("/v1/tutor/sessions", json=start_body(problem=SHIRT))).text
        )
        assert completed(opening)["awaiting"]["kind"] == "choice"
        session = app.state.container.tutor.session("s1")
        assert session.plan_task.done()  # 开始讲题时课已经备好
    assert [b["markdown"] for b in blocks(opening)][-1] == "打八折，就是把原价乘以多少？"
    assert len(reasoning.requests) == 2  # 备课 + 独立求解，各一次；开始讲题没有重复备课


async def test_prepare_does_nothing_for_scripted_problems_or_offline(settings):
    app = generative_app(settings)
    async with client_for(app) as client:
        demo = {
            "id": "demo-discount",
            "stem": "某商店将进价为 80 元的商品按标价的八折出售，仍可获利 $20\\%$。求该商品的标价是多少元？",
        }
        assert (
            await client.post("/v1/problems/prepare", json=prepare_body(demo))
        ).status_code == 202
    assert app.state.container.tutor.plans.stats()["in_flight"] == 0
    offline = create_app(settings, router=ModelRouter({}))
    async with client_for(offline) as client:
        assert (await client.post("/v1/problems/prepare", json=prepare_body())).status_code == 202
    assert offline.state.container.tutor.plans.stats()["in_flight"] == 0


def single_problem_app(settings, **update):
    engine = FakeEngine(
        [LayoutBlock("text", (100, 100, 1100, 200), "一件衣服原价 200 元，打八折后售价是多少元？")]
    )
    reasoning = ScriptedModel(
        {
            "教研分析": [json.dumps(PLAN, ensure_ascii=False)],
            "独立解出": [json.dumps({"final_answer": "160", "final_value": "160"})],
        },
        name="test:reasoning",
    )
    return create_app(
        settings.model_copy(update={"ocr_engine": "paddle", **update}),
        router=ModelRouter({Tier.reasoning: [reasoning]}),
        engine=engine,
    )


async def recognize(client, mode="single", grade="grade7"):
    data = {"mode": mode, **({"grade": grade} if grade else {})}
    return await client.post(
        "/v1/recognitions",
        files={"image": ("p.png", (FIXTURES / "page_exam.png").read_bytes(), "image/png")},
        data=data,
    )


async def test_recognizing_one_problem_starts_planning_it(settings):
    app = single_problem_app(settings)
    plans = app.state.container.tutor.plans
    async with client_for(app) as client:
        response = await recognize(client)
        assert len(response.json()["problems"]) == 1
        assert plans.stats()["in_flight"] == 1  # 学生确认题目的时间里，课已经在备了
        await asyncio.gather(*plans._inflight.values())
        problem = response.json()["problems"][0]
        opening = await client.post(
            "/v1/tutor/sessions",
            json=start_body(problem={"id": problem["id"], "stem": problem["stem"]}),
        )
        assert opening.status_code == 200
    assert plans.stats()["hits"] == 1  # 讲题直接用上预热的结果


async def test_recognition_does_not_prefetch_when_it_would_be_a_guess(settings):
    plans = None
    for update, mode, grade in (
        ({}, "single", None),  # 不知道年级：备出来的课可能用不上
        ({"prepare_plan_on_recognition": False}, "single", "grade7"),
    ):
        app = single_problem_app(settings, **update)
        plans = app.state.container.tutor.plans
        async with client_for(app) as client:
            assert (await recognize(client, mode, grade)).status_code == 200
        assert plans.stats()["in_flight"] == 0
    # 整页有好几道题：不全部预热
    exam = create_app(
        settings.model_copy(update={"ocr_engine": "paddle"}),
        router=ModelRouter({Tier.reasoning: [ScriptedModel([], name="t:r")]}),
        engine=FakeEngine.from_paddle_fixture(FIXTURES / "paddle_page_exam.json"),
    )
    async with client_for(exam) as client:
        assert (await upload(client, mode="page")).status_code == 200
    assert exam.state.container.tutor.plans.stats()["in_flight"] == 0


# ---------------------------------------------------------------- 题库里只有标准答案的题

CHOICE_STEMS = "一件衣服原价 200 元，打八折后售价是（　　）元"


def reference_app(settings, plan_choice_key: str, solve_key: str = "b"):
    """题库里有标准答案（b）的选择题。plan_choice_key：备课写的答案；solve_key：独立核对求出的答案。"""
    plan = json.loads(json.dumps(PLAN))
    plan["answers"] = [{"kind": "choice", "value": plan_choice_key}]
    solved = {"final_answer": "答案", "final_value": solve_key}
    reasoning = ScriptedModel(
        {
            "教研分析": [json.dumps(plan, ensure_ascii=False)],
            "独立解出": [json.dumps(solved, ensure_ascii=False)],
        },
        name="test:reasoning",
    )
    app = create_app(settings, router=ModelRouter({Tier.reasoning: [reasoning]}))
    entry = BankEntry(
        problem=Problem(
            id="bank-1",
            grade="grade7",
            type="choice",
            stem=CHOICE_STEMS,
            options=[ProblemOption(key="a", text="$120$"), ProblemOption(key="b", text="$160$")],
            knowledge_point_ids=["m7a-linear-eq-app"],
        ),
        reference=Reference("choice", "b", "八折即乘 0.8。"),
    )
    from aigateway.bank import LocalQuestionBank

    app.state.container.tutor.bank = LocalQuestionBank([entry])
    return app, reasoning


CHOICE_PROBLEM = {
    "id": "prb_x",
    "type": "choice",
    "stem": CHOICE_STEMS,
    "options": [{"key": "a", "text": "$120$"}, {"key": "b", "text": "$160$"}],
}


async def test_bank_problem_without_script_is_planned_against_its_reference(settings):
    app, reasoning = reference_app(settings, "b")
    async with client_for(app) as client:
        await client.post("/v1/tutor/sessions", json=start_body(problem=CHOICE_PROBLEM))
    session = app.state.container.tutor.session("s1")
    assert session.source == "generated" and session.reference.value == "b"
    assert session.problem.knowledge_point_ids == ["m7a-linear-eq-app"]
    assert not session.script.uncertain
    # 备课之外，后台还有一次独立核对（不带标准答案、不拖慢讲题）；两边一致，复核队列里没有记录
    await app.state.container.tutor.plans.settle()
    assert len(reasoning.requests) == 2
    assert app.state.container.review.recent() == []
    assert app.state.container.tutor.plans.stats()["reference_checks"] == {"checked": 1}


async def test_bank_reference_that_an_independent_solve_disputes_goes_to_review_only(settings):
    # 标准答案是 b，独立求解（提示里没有标准答案）得到 a；备课被要求和标准答案一致，所以写的是 b
    app, _ = reference_app(settings, "b", solve_key="a")
    async with client_for(app) as client:
        understood = parse_sse(
            (await client.post("/v1/tutor/sessions", json=start_body(problem=CHOICE_PROBLEM))).text
        )
    await app.state.container.tutor.plans.settle()
    # 学生那边：没有"没把握"的提醒（单次独立求解自己也会错，直接提醒虚惊太多）
    assert not app.state.container.tutor.session("s1").script.uncertain
    assert not any("不太有把握" in b["markdown"] for b in blocks(understood))
    item = app.state.container.review.recent()[0]
    assert item["kind"] == "reference_suspect"
    assert (item["reference"], item["solve"], item["plan"]) == ("b", "a", "b")
    assert app.state.container.tutor.plans.stats()["reference_checks"] == {
        "checked": 1,
        "suspect": 1,
    }


async def test_plan_disagreeing_with_the_reference_tells_the_student(settings):
    app, _ = reference_app(settings, "a")
    async with client_for(app) as client:
        understood = parse_sse(
            (await client.post("/v1/tutor/sessions", json=start_body(problem=CHOICE_PROBLEM))).text
        )
    assert app.state.container.tutor.session("s1").script.uncertain
    assert any("不太有把握" in b["markdown"] for b in blocks(understood))
    assert app.state.container.review.recent()[0]["kind"] == "reference_mismatch"


async def test_status_and_healthz_show_which_model_is_failing_and_why(settings):
    router = ModelRouter({Tier.light: [ScriptedModel(["好"], name="zhipu:glm-5.3-flash")]})
    router.health.failed("zhipu:glm-5.3-flash", "Error code: 429 - 余额不足或无可用资源包,请充值。")
    config = settings.model_copy(update={"admin_token": "adm-cccccccccccccccc"})
    app = create_app(config, router=router)
    async with client_for(app) as client:
        status = await client.get("/v1/admin/status", headers=bearer("adm-cccccccccccccccc"))
        problem = status.json()["model_problems"]["zhipu:glm-5.3-flash"]
        assert problem["billing"] is True and "余额不足" in problem["last_error"]
        health = (await client.get("/healthz")).json()
        assert health["model_problems"]["zhipu:glm-5.3-flash"]["billing"] is True
    prod = create_app(secured(settings, app_env="prod"), router=router)
    async with client_for(prod) as client:
        assert (await client.get("/healthz")).json() == {"status": "ok"}  # 正式环境不暴露
