"""练习接口：题库概况、翻页取题、推题、判分、提示；作答之前不泄露答案；每日取题上限；正式环境可用。"""

import json

import pytest

from aigateway.harness.models import ModelRouter
from aigateway.harness.models.base import Tier
from aigateway.harness.models.scripted import ScriptedModel
from aigateway.main import create_app

from .helpers import client_for
from .test_ops_api import TOKENS, bearer, secured

SECRET_KEYS = ('"analysis"', '"answer"', '"reference"', '"solution"', '"answerLabel"')


@pytest.fixture
def app(settings):
    return create_app(settings, router=ModelRouter({}))


def entries(app):
    return app.state.container.practice._entries


def find(app, predicate):
    return next(e for e in entries(app).values() if predicate(e))


async def test_kps_tell_how_many_problems_each_point_has(app):
    async with client_for(app) as client:
        body = (await client.get("/v1/practice/kps")).json()
    kps = {k["kp"]: k for k in body["kps"]}
    assert len(kps) == 31
    circle = kps["m9a-circle"]
    assert circle["total"] == circle["choice"] + circle["fill"] + circle["solve"]
    assert circle["total"] == circle["d1"] + circle["d2"] + circle["d3"] > 100


async def test_listing_a_point_pages_and_filters_and_never_shows_answers(app):
    async with client_for(app) as client:
        first = (
            await client.get("/v1/practice/problems", params={"kp": "m9a-circle", "limit": 5})
        ).json()
        second = (
            await client.get(
                "/v1/practice/problems", params={"kp": "m9a-circle", "limit": 5, "offset": 5}
            )
        ).json()
        hard = (
            await client.get(
                "/v1/practice/problems",
                params={"kp": "m9a-circle", "type": "choice", "difficulty": 3},
            )
        ).json()
    assert first["total"] > 100 and len(first["problems"]) == 5
    assert not {p["id"] for p in first["problems"]} & {p["id"] for p in second["problems"]}
    assert all(p["bankHit"] for p in first["problems"])
    assert hard["total"] < first["total"] and all(p["type"] == "choice" for p in hard["problems"])
    text = json.dumps(first) + json.dumps(hard)
    assert not any(key in text for key in SECRET_KEYS)


async def test_listing_rejects_bad_parameters(app):
    async with client_for(app) as client:
        for params in (
            {},
            {"kp": "m9a-circle", "limit": 0},
            {"kp": "m9a-circle", "limit": 51},
            {"kp": "m9a-circle", "difficulty": 4},
            {"kp": "m9a-circle", "type": "essay"},
        ):
            assert (await client.get("/v1/practice/problems", params=params)).status_code == 422


async def test_unknown_point_lists_nothing(app):
    async with client_for(app) as client:
        body = (await client.get("/v1/practice/problems", params={"kp": "no-such"})).json()
    assert body == {"total": 0, "problems": []}


async def test_fetching_by_id_skips_unknown_ids_and_has_no_answers(app):
    ids = list(entries(app))[:3]
    async with client_for(app) as client:
        body = (
            await client.post("/v1/practice/problems", json={"ids": [*ids, "nope-1", ids[0]]})
        ).json()
        too_many = await client.post(
            "/v1/practice/problems", json={"ids": [f"x{i}" for i in range(21)]}
        )
        empty = await client.post("/v1/practice/problems", json={"ids": []})
    assert [p["id"] for p in body["problems"]] == ids  # 重复的合并，不存在的跳过
    assert not any(key in json.dumps(body) for key in SECRET_KEYS)
    assert too_many.status_code == 422 and empty.status_code == 422


async def test_recommend_starts_with_a_diagnostic_and_then_follows_the_students_state(app):
    async with client_for(app) as client:
        cold = (await client.post("/v1/practice/recommend", json={"grade": "grade7"})).json()
        warm = (
            await client.post(
                "/v1/practice/recommend",
                json={
                    "grade": "grade8",
                    "mastery": [
                        {"kp": "m8a-fraction", "theta": 0.2, "n": 4},
                        {"kp": "m8a-polynomial-mult", "theta": 1.2, "n": 7},
                    ],
                    "kinds": ["mixed", "challenge"],
                },
            )
        ).json()
    (diag,) = cold["sets"]
    assert diag["kind"] == "diagnostic" and diag["reasons"] == [{"code": "diagnostic"}]
    assert {p["focusKp"][:3] for p in diag["problems"]} <= {"m7a", "m7b"}
    mixed = warm["sets"][0]
    assert mixed["kind"] == "mixed" and mixed["focusKp"] == "m8a-fraction"
    assert mixed["reasons"][0] == {"code": "weak", "kp": "m8a-fraction", "mastery": 55}
    assert 0.5 <= mixed["predictedSuccess"] <= 0.9
    first = mixed["problems"][0]
    assert set(first) == {
        "id",
        "kp",
        "focusKp",
        "difficulty",
        "type",
        "figures",
        "role",
        "predicted",
    }
    # 推题的响应里也没有题干、答案
    assert not any(key in json.dumps(warm) for key in (*SECRET_KEYS, '"stem"'))


async def test_a_new_seed_gives_another_group_and_seen_problems_are_not_repeated(app):
    state = {
        "grade": "grade9",
        "mastery": [
            {"kp": "m9a-quadratic-function", "theta": -0.3, "n": 5},
            {"kp": "m9a-circle", "theta": -0.4, "n": 5},
        ],
    }
    async with client_for(app) as client:
        a = (await client.post("/v1/practice/recommend", json=state)).json()["sets"][0]
        b = (await client.post("/v1/practice/recommend", json={**state, "seed": 1})).json()["sets"][
            0
        ]
        c = (
            await client.post(
                "/v1/practice/recommend", json={**state, "seen": [p["id"] for p in a["problems"]]}
            )
        ).json()["sets"][0]
    assert a["id"] != b["id"]
    assert not {p["id"] for p in a["problems"]} & {p["id"] for p in c["problems"]}


async def test_recommend_rejects_nonsense(app):
    async with client_for(app) as client:
        for body in (
            {"grade": "grade5"},
            {"grade": "grade7", "kinds": []},
            {"grade": "grade7", "kinds": ["everything"]},
            {"grade": "grade7", "size": 2},
            {"grade": "grade7", "size": 13},
            {"grade": "grade7", "mastery": [{"kp": "m7a-rational", "theta": 99, "n": 1}]},
            {"grade": "grade7", "seen": [f"x{i}" for i in range(501)]},
        ):
            assert (await client.post("/v1/practice/recommend", json=body)).status_code == 422, body


async def test_practicing_a_skill_marks_the_set_and_a_skill_without_problems_is_a_plain_chapter_set(
    app,
):
    skill = "m9a-circle.perpendicular-diameter"
    state = {"grade": "grade9", "kinds": ["chapter"], "kp": "m9a-circle", "size": 6}
    async with client_for(app) as client:
        got = (await client.post("/v1/practice/recommend", json={**state, "skill": skill})).json()
        plain = (await client.post("/v1/practice/recommend", json=state)).json()
        unknown = (
            await client.post(
                "/v1/practice/recommend", json={**state, "skill": "m9a-circle.no-such-skill"}
            )
        ).json()
    (pset,) = got["sets"]
    assert pset["skill"] == skill and pset["skillMatched"] == 6 and len(pset["problems"]) == 6
    assert pset["reasons"] == [{"code": "skill", "kp": "m9a-circle", "skill": skill, "mastery": 40}]
    # 题目的字段和以前一样，没有题干、答案
    assert set(pset["problems"][0]) == {
        "id",
        "kp",
        "focusKp",
        "difficulty",
        "type",
        "figures",
        "role",
        "predicted",
    }
    assert not any(key in json.dumps(got) for key in (*SECRET_KEYS, '"stem"'))
    # 整章的组、没有题标着的细则：不带 skill（和别的空字段一样不出现），skillMatched 是 0
    for body in (plain, unknown):
        (whole,) = body["sets"]
        assert "skill" not in whole and whole["skillMatched"] == 0
        assert all(reason["code"] != "skill" for reason in whole["reasons"])
        assert {p["focusKp"] for p in whole["problems"]} == {"m9a-circle"}


async def test_a_skill_is_only_for_chapter_sets(app):
    state = {"grade": "grade9", "kinds": ["mixed"], "skill": "m9a-circle.perpendicular-diameter"}
    async with client_for(app) as client:
        got = (await client.post("/v1/practice/recommend", json=state)).json()
        no_skill = {k: v for k, v in state.items() if k != "skill"}
        plain = (await client.post("/v1/practice/recommend", json=no_skill)).json()
    assert got == plain and all("skill" not in pset for pset in got["sets"])


async def test_recommend_rejects_a_skill_that_is_not_text_or_is_far_too_long(app):
    async with client_for(app) as client:
        for skill in ("x" * 81, 5, ["m9a-circle.chord"]):
            body = {"grade": "grade9", "kinds": ["chapter"], "kp": "m9a-circle", "skill": skill}
            assert (await client.post("/v1/practice/recommend", json=body)).status_code == 422


async def test_nothing_to_recommend_gives_empty_sets(app):
    async with client_for(app) as client:
        body = (
            await client.post(
                "/v1/practice/recommend",
                json={"grade": "grade9", "kinds": ["chapter"], "kp": "nope"},
            )
        ).json()
    assert body == {"sets": []}


# ---------------------------------------------------------------- 判分：作答之后才给答案


async def test_choice_answers_are_judged_and_only_then_revealed(app):
    entry = find(app, lambda e: e.reference.kind == "choice" and e.reference.analysis)
    right = entry.reference.value
    wrong = next(o.key for o in entry.problem.options if o.key != right)
    async with client_for(app) as client:
        ok = (
            await client.post(
                "/v1/practice/check",
                json={
                    "problemId": entry.problem.id,
                    "answer": {"kind": "choice", "value": right.upper()},
                },
            )
        ).json()
        no = (
            await client.post(
                "/v1/practice/check",
                json={"problemId": entry.problem.id, "answer": {"kind": "choice", "value": wrong}},
            )
        ).json()
    assert ok["correct"] is True and no["correct"] is False
    for body in (ok, no):  # 对错都给答案和解析：这一题作答完了
        assert body["answerLabel"].startswith(right.upper() + ".")
        assert body["solution"] == entry.reference.analysis
        assert body["kp"] == entry.problem.knowledge_point_ids and body["difficulty"] in (1, 2, 3)


async def test_number_answers_accept_equivalent_writings(app):
    entry = find(app, lambda e: e.reference.kind == "number" and e.reference.value == "8/3")
    async with client_for(app) as client:
        results = {}
        for given in ("8/3", "2.6666667", "2.67", "abc"):
            response = await client.post(
                "/v1/practice/check",
                json={"problemId": entry.problem.id, "answer": {"kind": "number", "value": given}},
            )
            results[given] = response.json()["correct"]
    assert results == {"8/3": True, "2.6666667": True, "2.67": False, "abc": False}


async def test_expression_answers_are_judged_by_equivalence(app):
    entry = find(app, lambda e: e.reference.kind == "expression")
    async with client_for(app) as client:
        same = await client.post(
            "/v1/practice/check",
            json={
                "problemId": entry.problem.id,
                "answer": {"kind": "expression", "value": entry.reference.value},
            },
        )
        other = await client.post(
            "/v1/practice/check",
            json={
                "problemId": entry.problem.id,
                "answer": {"kind": "expression", "value": "x^99+7"},
            },
        )
    assert same.json()["correct"] is True and other.json()["correct"] is False
    assert same.json()["answerLabel"] == f"${entry.reference.value}$"


async def test_check_rejects_the_wrong_kind_and_unknown_problems(app):
    choice = find(app, lambda e: e.reference.kind == "choice")
    async with client_for(app) as client:
        wrong_kind = await client.post(
            "/v1/practice/check",
            json={"problemId": choice.problem.id, "answer": {"kind": "number", "value": "3"}},
        )
        unknown = await client.post(
            "/v1/practice/check",
            json={"problemId": "nope", "answer": {"kind": "choice", "value": "a"}},
        )
        huge = await client.post(
            "/v1/practice/check",
            json={"problemId": choice.problem.id, "answer": {"kind": "choice", "value": "x" * 300}},
        )
    assert wrong_kind.status_code == 422 and unknown.status_code == 404 and huge.status_code == 422


async def test_the_listing_never_leaks_whatever_the_problem(app):
    async with client_for(app) as client:
        for kp in ("m7a-rational", "m8a-triangle", "m9b-trig", "m9a-circle"):
            body = (await client.get("/v1/practice/problems", params={"kp": kp, "limit": 50})).text
            assert not any(key in body for key in SECRET_KEYS), kp


# ---------------------------------------------------------------- 提示：只引导，不带答案


def hint_app(settings, replies):
    model = ScriptedModel(replies)
    return create_app(settings, router=ModelRouter({Tier.light: [model]})), model


async def test_a_hint_is_generated_for_this_problem_and_has_no_answer(settings):
    app, model = hint_app(settings, ['{"hint": "想想对称轴和顶点的关系。"}'])
    entry = find(app, lambda e: e.reference.kind == "choice" and e.reference.analysis)
    async with client_for(app) as client:
        response = await client.post(
            "/v1/practice/hint", json={"problemId": entry.problem.id, "level": 1}
        )
        again = await client.post("/v1/practice/hint", json={"problemId": entry.problem.id})
    assert response.status_code == 200
    assert response.json() == {"level": 1, "hint": "想想对称轴和顶点的关系。", "ai": True}
    assert again.json() == response.json() and len(model.requests) == 1, "缓存：level 默认 1"
    assert not any(key in response.text for key in SECRET_KEYS)
    # 提示用到了这道题的题干和标准答案（让提示是对的），但标准答案不在响应里
    assert entry.problem.stem in model.requests[0].messages[-1].content


async def test_without_a_model_the_hint_is_a_generic_one_and_not_an_error(app):
    entry = find(app, lambda e: e.reference.kind == "choice")
    async with client_for(app) as client:
        response = await client.post(
            "/v1/practice/hint", json={"problemId": entry.problem.id, "level": 2}
        )
    body = response.json()
    assert response.status_code == 200 and body["ai"] is False and body["level"] == 2
    assert body["hint"] and not any(key in response.text for key in SECRET_KEYS)


async def test_a_hint_that_gives_the_answer_away_never_reaches_the_student(settings):
    app, _ = hint_app(settings, ['{"hint": "答案是 A。"}', '{"hint": "应选 A。"}'])
    entry = find(app, lambda e: e.reference.kind == "choice")
    async with client_for(app) as client:
        body = (await client.post("/v1/practice/hint", json={"problemId": entry.problem.id})).json()
    assert body["ai"] is False and "答案是" not in body["hint"] and "应选" not in body["hint"]


async def test_hint_rejects_unknown_problems_and_nonsense(app):
    entry = find(app, lambda e: True)
    async with client_for(app) as client:
        missing = await client.post("/v1/practice/hint", json={"problemId": "no-such"})
        for body in (
            {},
            {"problemId": entry.problem.id, "level": 3},
            {"problemId": entry.problem.id, "level": 0},
            {"problemId": "x" * 65},
        ):
            assert (await client.post("/v1/practice/hint", json=body)).status_code == 422, body
    assert missing.status_code == 404


async def test_blocked_problems_get_no_hints(settings):
    blocked_file = settings.data_dir / "practice" / "blocked.json"
    blocked_file.parent.mkdir(parents=True)
    probe = create_app(settings, router=ModelRouter({}))
    victim = next(iter(entries(probe)))
    blocked_file.write_text(json.dumps([victim]), "utf-8")
    app = create_app(settings, router=ModelRouter({}))
    async with client_for(app) as client:
        assert (
            await client.post("/v1/practice/hint", json={"problemId": victim})
        ).status_code == 404


async def test_hints_are_counted_for_ops(settings):
    app, _ = hint_app(settings, ['{"hint": "先看看已知条件。"}'])
    entry = find(app, lambda e: e.reference.kind == "choice")
    async with client_for(app) as client:
        await client.post("/v1/practice/hint", json={"problemId": entry.problem.id})
        await client.post("/v1/practice/hint", json={"problemId": entry.problem.id})
    assert app.state.container.hints.stats() == {
        "generated": 1,
        "cache_hits": 1,
        "fallback": 0,
        "leaks_blocked": 0,
        "errors": 0,
    }


# ---------------------------------------------------------------- 上限、鉴权、正式环境


async def test_the_daily_cap_on_fetched_problems_answers_429(settings):
    app = create_app(
        settings.model_copy(update={"practice_daily_problem_cap": 25}), router=ModelRouter({})
    )
    ids = list(entries(app))[:10]
    async with client_for(app) as client:
        assert (await client.post("/v1/practice/problems", json={"ids": ids})).status_code == 200
        assert (await client.post("/v1/practice/problems", json={"ids": ids})).status_code == 200
        blocked = await client.post("/v1/practice/problems", json={"ids": ids})
        listing = await client.get(
            "/v1/practice/problems", params={"kp": "m9a-circle", "limit": 10}
        )
        check = await client.post(  # 判分和推题不占取题的额度
            "/v1/practice/check",
            json={"problemId": ids[0], "answer": {"kind": "choice", "value": "a"}},
        )
        recommend = await client.post("/v1/practice/recommend", json={"grade": "grade7"})
    assert blocked.status_code == 429 and int(blocked.headers["retry-after"]) >= 1
    assert listing.status_code == 429
    assert check.status_code in (200, 422) and recommend.status_code == 200


async def test_practice_needs_a_token_in_token_mode_and_works_in_production(settings):
    app = create_app(secured(settings, app_env="prod"), router=ModelRouter({}))
    token = TOKENS.split(":")[1].split(",")[0]
    async with client_for(app) as client:
        assert (await client.get("/v1/practice/kps")).status_code == 401
        assert (
            await client.post("/v1/practice/hint", json={"problemId": "cmm-1"})
        ).status_code == 401
        assert (
            await client.post("/v1/practice/recommend", json={"grade": "grade7"})
        ).status_code == 401
        ok = await client.get("/v1/practice/kps", headers=bearer(token))
        rec = await client.post(
            "/v1/practice/recommend", json={"grade": "grade7"}, headers=bearer(token)
        )
        # 题库浏览（开发环境专用）在正式环境是关的，练习接口不受影响
        browse = await client.get("/v1/problems/bank", headers=bearer(token))
    assert ok.status_code == 200 and rec.status_code == 200 and browse.status_code == 404


async def test_blocked_problems_are_not_served_or_recommended(settings, tmp_path):
    blocked_file = settings.data_dir / "practice" / "blocked.json"
    blocked_file.parent.mkdir(parents=True)
    probe = create_app(settings, router=ModelRouter({}))
    victim = next(iter(entries(probe)))
    blocked_file.write_text(json.dumps([victim]), "utf-8")
    app = create_app(settings, router=ModelRouter({}))
    assert victim not in entries(app)
    async with client_for(app) as client:
        got = (await client.post("/v1/practice/problems", json={"ids": [victim]})).json()
        check = await client.post(
            "/v1/practice/check",
            json={"problemId": victim, "answer": {"kind": "choice", "value": "a"}},
        )
    assert got == {"problems": []} and check.status_code == 404


# ---------------------------------------------------------------- 逐题推题（AI 精准学第一版，4.11「逐题推题」）


def adaptive_app(settings):
    return create_app(settings.model_copy(update={"practice_policy": "v2"}), router=ModelRouter({}))


async def test_next_is_off_unless_the_policy_is_v2(app):
    async with client_for(app) as client:
        response = await client.post(
            "/v1/practice/next", json={"grade": "grade9", "kp": "m9a-circle", "skill": "x"}
        )
    assert response.status_code == 404


async def test_next_serves_one_problem_without_answers_and_its_check_calibrates(settings):
    app = adaptive_app(settings)
    practice = app.state.container.practice
    skill = practice.supported_skills("grade9")[0]
    kp = skill.split(".")[0]
    async with client_for(app) as client:
        body = (
            await client.post(
                "/v1/practice/next",
                json={"grade": "grade9", "kp": kp, "skill": skill, "seen": [], "done": []},
            )
        ).json()
        assert body["action"] == "item" and body["selection"].startswith("s-")
        assert body["reason"] == {"code": "skill", "kp": kp, "skill": skill}
        problem = body["problem"]
        assert skill in problem["skills"] and problem["focusKp"] == kp
        assert 0.45 <= problem["predicted"] <= 0.9 and isinstance(problem["b"], float)
        assert not any(key in json.dumps(body) for key in SECRET_KEYS)

        entry = entries(app)[problem["id"]]
        kind = "choice" if entry.reference.kind == "choice" else "number"
        before = practice._calibration.b(problem["id"], problem["difficulty"])
        check = await client.post(
            "/v1/practice/check",
            json={
                "problemId": problem["id"],
                "answer": {"kind": kind, "value": entry.reference.value},
                "predicted": problem["predicted"],
                "selection": body["selection"],
                "hinted": False,
                "fast": False,
                "first": True,
                "durationMs": 41000,
            },
        )
        assert check.status_code == 200
    after = practice._calibration.b(problem["id"], problem["difficulty"])
    if check.json()["correct"]:
        assert after < before
    else:
        assert after > before

    folder = settings.data_dir / "practice"
    row = json.loads((folder / "responses.jsonl").read_text("utf-8").splitlines()[-1])
    assert row["sel"] == body["selection"] and row["cal"] is True and row["first"] is True
    assert row["ms"] == 41000 and isinstance(row["theta"], float)
    selection = json.loads((folder / "selections.jsonl").read_text("utf-8").splitlines()[-1])
    assert selection["sel"] == body["selection"] and selection["chosen"] == problem["id"]
    assert selection["cands"] and "client" not in selection

    # 网关重启：从判分记录重放，得到同样的难度
    again = adaptive_app(settings).state.container.practice
    assert again._calibration.b(problem["id"], problem["difficulty"]) == after


async def test_hinted_fast_or_unknown_selections_are_logged_but_do_not_calibrate(settings):
    app = adaptive_app(settings)
    practice = app.state.container.practice
    skill = practice.supported_skills("grade9")[0]
    kp = skill.split(".")[0]
    async with client_for(app) as client:
        for extra in ({"hinted": True}, {"fast": True}, {"selection": "s-unknown"}):
            body = (
                await client.post(
                    "/v1/practice/next", json={"grade": "grade9", "kp": kp, "skill": skill}
                )
            ).json()
            problem = body["problem"]
            entry = entries(app)[problem["id"]]
            kind = "choice" if entry.reference.kind == "choice" else "number"
            payload = {
                "problemId": problem["id"],
                "answer": {"kind": kind, "value": entry.reference.value},
                "selection": body["selection"],
                **extra,
            }
            assert (await client.post("/v1/practice/check", json=payload)).status_code == 200
            assert practice._calibration.count(problem["id"]) == 0
    rows = (settings.data_dir / "practice" / "responses.jsonl").read_text("utf-8").splitlines()
    assert not any(json.loads(r).get("cal") for r in rows)


async def test_next_says_unsupported_for_a_skill_it_cannot_serve_and_rejects_nonsense(settings):
    app = adaptive_app(settings)
    async with client_for(app) as client:
        other = (
            await client.post(
                "/v1/practice/next",
                json={
                    "grade": "grade9",
                    "kp": "m9a-circle",
                    "skill": "m7a-rational.opposite-number",
                },
            )
        ).json()
        assert other == {"action": "unsupported"}
        for payload in (
            {"grade": "grade9", "kp": "m9a-circle"},
            {"grade": "grade9", "kp": "m9a-circle", "skill": "x", "size": 20},
            {"grade": "grade9", "kp": "m9a-circle", "skill": "x", "seen": ["a"] * 3001},
            {
                "grade": "grade9",
                "kp": "m9a-circle",
                "skill": "x",
                "skills": [{"id": "x", "theta": 9, "n": 0}],
            },
        ):
            assert (await client.post("/v1/practice/next", json=payload)).status_code == 422
