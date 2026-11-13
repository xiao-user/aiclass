"""不出新题的三件修补（docs/tech/ai-item-generation.md 1.6）：kp 标错的题按标签归章、没有解析的题难度按中间算、
推题缺口日志。细则练习放宽带图上限的测试在 test_policy.py。"""

import json
import logging

import pytest

from aigateway.bank import BankEntry, Reference
from aigateway.content import KnowledgePoint
from aigateway.harness.models import ModelRouter
from aigateway.main import create_app
from aigateway.practice import SkillTag
from aigateway.practice.policy import Graph
from aigateway.practice.service import practice_difficulty, practice_kps
from aigateway.protocol.base import Grade, ProblemType
from aigateway.protocol.problem import Problem

from ..api.helpers import client_for

GRAPH = Graph(
    [
        KnowledgePoint("m8b-pythagorean", "勾股定理", "grade8"),
        KnowledgePoint("m9b-trig", "锐角三角函数", "grade9"),
        KnowledgePoint("m9b-projection", "投影与视图", "grade9"),
    ]
)


def test_a_problem_whose_chapter_label_is_wrong_moves_to_the_chapter_of_its_tag():
    tag = SkillTag("m9b-trig.sine", ("m8b-pythagorean.theorem", "m9b-trig.cosine"))
    # 题库说是投影与视图，标签说主要考锐角三角函数：core 的章在前，后面是 uses 的其他章，不重复
    assert practice_kps(["m9b-projection"], tag, GRAPH) == ("m9b-trig", "m8b-pythagorean")


def test_a_correct_label_or_no_tag_keeps_the_banks_chapters():
    tag = SkillTag("m9b-trig.sine", ("m8b-pythagorean.theorem",))
    assert practice_kps(["m9b-trig", "m9b-projection"], tag, GRAPH) == (
        "m9b-trig",
        "m9b-projection",
    )
    assert practice_kps(["m9b-projection", "no-such-point"], None, GRAPH) == ("m9b-projection",)


def test_a_tag_whose_chapter_is_not_in_the_graph_changes_nothing():
    tag = SkillTag("m6x-unknown.skill", ())
    assert practice_kps(["m9b-projection"], tag, GRAPH) == ("m9b-projection",)


def entry(analysis: str | None, difficulty: int | None) -> BankEntry:
    return BankEntry(
        problem=Problem(id="p", grade=Grade.grade8, type=ProblemType.fill, stem="计算 $2+3$"),
        reference=Reference(kind="number", value="5", analysis=analysis),
        difficulty=difficulty,
    )


def test_without_an_analysis_the_difficulty_is_unknown_and_counts_as_the_middle():
    assert practice_difficulty(entry(None, 1)) == 2
    assert practice_difficulty(entry("   ", 1)) == 2


def test_with_an_analysis_the_banks_difficulty_stays():
    assert practice_difficulty(entry("2+3=5", 1)) == 1
    assert practice_difficulty(entry("很长的解析" * 100, 3)) == 3
    assert practice_difficulty(entry("有解析但没有难度", None)) == 2


# ---------------------------------------------------------------- 用真实题库：接口里看得到


@pytest.fixture
def app(settings):
    return create_app(settings, router=ModelRouter({}))


def practice(app):
    return app.state.container.practice


def any_answer(entry: BankEntry) -> dict:
    return (
        {"kind": "choice", "value": "a"}
        if entry.reference.kind == "choice"
        else {"kind": "number", "value": "0"}
    )


async def test_a_rehomed_problem_is_fetched_and_checked_with_its_tagged_chapter(app):
    service = practice(app)
    # 210 道 kp 标错的题，大部分在练习里（少数因为没有标准答案等原因不在）
    assert len(service._rehomed) >= 150
    problem_id, kps = next(iter(service._rehomed.items()))
    banked = service.entry(problem_id).problem.knowledge_point_ids
    assert kps[0] not in banked
    async with client_for(app) as client:
        fetched = (await client.post("/v1/practice/problems", json={"ids": [problem_id]})).json()
        checked = (
            await client.post(
                "/v1/practice/check",
                json={"problemId": problem_id, "answer": any_answer(service.entry(problem_id))},
            )
        ).json()
    assert fetched["problems"][0]["knowledgePointIds"] == list(kps)
    assert checked["kp"] == list(kps)


async def test_a_problem_without_an_analysis_is_checked_as_middle_difficulty(app):
    service = practice(app)
    problem_id, found = next(
        (pid, e)
        for pid, e in service._entries.items()
        if not e.reference.analysis and e.difficulty == 1
    )
    async with client_for(app) as client:
        checked = (
            await client.post(
                "/v1/practice/check", json={"problemId": problem_id, "answer": any_answer(found)}
            )
        ).json()
        stats = {k["kp"]: k for k in (await client.get("/v1/practice/kps")).json()["kps"]}
    assert checked["difficulty"] == 2
    # 全等三角形 118 道"1 档"里 116 道没有解析：按中间算以后 1 档只剩个位数
    congruent = stats["m8a-congruent"]
    assert (
        congruent["d1"] < 10
        and congruent["d1"] + congruent["d2"] + congruent["d3"] == congruent["total"]
    )


async def test_every_recommendation_leaves_one_gap_line_without_personal_data(app, caplog):
    body = {
        "grade": "grade8",
        "mastery": [{"kp": "m8a-congruent", "theta": -0.5, "n": 4}],
        "kinds": ["chapter"],
        "kp": "m8a-congruent",
        "skill": "m8a-congruent.sss",
        "seen": [],
    }
    with caplog.at_level(logging.INFO, logger="aigateway.practice.service"):
        async with client_for(app) as client:
            sets = (await client.post("/v1/practice/recommend", json=body)).json()["sets"]
    lines = [r.getMessage() for r in caplog.records if r.getMessage().startswith("practice_gaps ")]
    assert len(lines) == 1
    record = json.loads(lines[0].removeprefix("practice_gaps "))
    assert record["kinds"] == ["chapter"] and record["skill"] == "m8a-congruent.sss"
    assert record["missing"] == 0 and len(record["sets"]) == len(sets) == 1
    row = record["sets"][0]
    assert row["got"] == len(sets[0]["problems"]) and row["wanted"] == 6
    assert row["matched"] == sets[0]["skillMatched"] and 0 <= row["off"] <= row["got"]
    # 不记学情（θ）、不记题号
    assert "theta" not in lines[0] and not any(p["id"] in lines[0] for p in sets[0]["problems"])


async def test_reporting_a_problem_answers_204_and_checks_its_input(app):
    problem_id = next(iter(practice(app)._entries))
    async with client_for(app) as client:
        ok = await client.post(
            "/v1/practice/report", json={"problemId": problem_id, "reason": "wrong_answer"}
        )
        unknown = await client.post(
            "/v1/practice/report", json={"problemId": "nope-1", "reason": "other"}
        )
        bad_reason = await client.post(
            "/v1/practice/report", json={"problemId": problem_id, "reason": "boring"}
        )
    assert ok.status_code == 204 and ok.content == b""
    assert unknown.status_code == 404 and bad_reason.status_code == 422
    # 举报记在网关数据目录里（测试的 data_dir 是临时目录）
    reports = app.state.container.settings.data_dir / "practice" / "reports.jsonl"
    assert problem_id in reports.read_text("utf-8")
