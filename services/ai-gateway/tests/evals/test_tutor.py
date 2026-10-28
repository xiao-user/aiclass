"""The evaluation driver must catch failures instead of manufacturing learner answers."""

import asyncio
import json

from aigateway.evals.tutor import (
    DEFAULT_CASES,
    Scenario,
    collect,
    evaluate_tutor,
    isolated_settings,
    load_scenarios,
    markdown_report,
    summarize,
)
from aigateway.harness.models import ModelRouter, ScriptedModel, Tier
from aigateway.main import create_app
from aigateway.protocol.blocks import TextBlock
from aigateway.protocol.tutor import BlockCompleted, StatusEvent, TurnCompleted


def app_and_case(settings, *, wrong="64"):
    proposal = json.dumps({"move": "verify", "resource_id": "s4", "reason": "verify original"})
    model = ScriptedModel({"一对一带一个学生": [proposal] * 10})
    app = create_app(settings, router=ModelRouter({Tier.light: [model]}))
    case = Scenario.model_validate(
        {
            "id": "complete",
            "problem": {"id": "demo-discount", "stem": "discount"},
            "initial_attempt": {"kind": "number", "value": "64", "reportedCorrect": False},
            "wrong_final": {"type": "number", "value": wrong},
            "final": {"type": "number", "value": "120"},
        }
    )
    return app, case


async def test_evaluator_checks_fixed_answers_replay_and_model_free_restart(settings):
    app, case = app_and_case(settings)
    rows = await evaluate_tutor(app, [case])
    result = rows[0]
    assert result["failures"] == []
    assert result["verified_completion"] and result["replay_equal"]
    assert result["restart_replay_equal"]
    wrong = next(t for t in result["turns"] if t["event"] == "wrong-final")
    assert wrong["input"]["value"] == "64"
    assert not wrong["completed"].get("outcome")
    assert "PASS" in markdown_report(rows)


async def test_premature_completion_is_a_reported_failure_not_a_pass(settings):
    app, case = app_and_case(settings, wrong="120")
    row = (await evaluate_tutor(app, [case]))[0]
    assert "premature_original_completion:wrong-final" in row["failures"]
    assert "FAIL" in markdown_report([row])


async def test_status_is_not_counted_as_first_content():
    async def events():
        yield StatusEvent(turn_id="pending", text="preparing")
        await asyncio.sleep(0.02)
        yield BlockCompleted(turn_id="t1", block=TextBlock(id="b1", markdown="actual content"))
        yield TurnCompleted(turn_id="t1", phase="strategy", awaiting={}, hint={})

    row = await collect(events(), 1)
    assert row["first_content_seconds"] >= 0.015


def test_summary_times_hint_turns_apart_and_counts_hints_by_source():
    def turn(event, seconds, kind):
        return {"event": event, "first_content_seconds": seconds, "input": {"type": kind}}

    row = {
        "failures": [],
        "leak_candidates": [],
        "turns": [
            turn("interaction-1", 10.0, "text"),
            turn("interaction-2", 2.0, "hint_request"),
            turn("interaction-3", 0.0, "hint_request"),
        ],
        "hints": [
            {"source": "model", "reason": None},
            {"source": "fallback", "reason": "new_numbers"},
            {"source": "written", "reason": "level"},
        ],
    }
    summary = summarize([row])
    assert (
        summary["first_content_seconds"]["interaction"]["count"] == 1
    )  # 以前的数字不被提示回合拉低
    assert summary["first_content_seconds"]["hint"]["count"] == 2
    assert summary["hints"] == {"model": 1, "fallback": 1, "written": 1}
    assert summary["hint_reasons"] == {"fallback:new_numbers": 1, "written:level": 1}


def test_summary_counts_wrapups_by_source_and_decision():
    def row(wrapup):
        return {"failures": [], "leak_candidates": [], "turns": [], "wrapup": wrapup}

    model = {"source": "model", "variant": "offer", "error_cause": "method"}
    summary = summarize(
        [
            row(model),
            row({**model, "variant": "skip"}),
            row({"source": "fallback", "reason": "error: SkillError"}),
            row(None),
        ]
    )
    assert summary["wrapup"] == {"model": 2, "fallback": 1}
    assert summary["wrapup_decisions"] == {"offer/method": 1, "skip/method": 1}


def test_fixture_environment_isolated_and_uses_only_self_authored_records(settings, tmp_path):
    cases = load_scenarios(DEFAULT_CASES)
    isolated = isolated_settings(
        settings, cases, tmp_path / "eval", DEFAULT_CASES.parent / "figures"
    )
    assert isolated.data_dir != settings.data_dir
    assert isolated.content_dir != settings.content_dir
    records = (isolated.bank_dir / "synthetic.jsonl").read_text().splitlines()
    assert len(records) == sum(c.reference is not None for c in cases)
    assert all(
        json.loads(line)["source"]["dataset"] == "self-authored-tutor-eval" for line in records
    )
    assert (isolated.bank_dir / "figures/self-triangle.png").is_file()
    assert json.loads((isolated.content_dir / "demo_tutor_scripts.json").read_text()) == {
        "problems": []
    }
    # 隔离环境要真能建出应用（缺教材文件时 create_app 会直接失败，评测就起不来）
    assert create_app(isolated, router=ModelRouter({})) is not None


def test_summary_counts_the_answer_mode_of_each_next_question():
    def turn(awaiting):
        return {
            "event": "interaction-1",
            "first_content_seconds": 1.0,
            "completed": {"awaiting": awaiting},
        }

    row = {
        "failures": [],
        "leak_candidates": [],
        "turns": [
            turn({"kind": "choice", "choices": []}),
            turn({"kind": "choice", "choices": []}),
            turn({"kind": "number"}),
            turn({"kind": "text"}),
            turn({"kind": "none"}),  # 没有下一问：不算
            {"event": "start", "first_content_seconds": 1.0},  # 没记录 completed 的旧数据：不算
        ],
    }
    assert summarize([row])["ask_kinds"] == {"choice": 2, "number": 1, "text": 1}
