"""Synthetic audit probes of current behavior, NOT assertions of desired behavior.

Run from services/ai-gateway (no .env or real student database):
PYTHONPATH=src:. .venv/bin/python -m pytest -c pyproject.toml \
  ../../docs/reviews/2026-10-30-tutor-agent-diagnosis/audit.py -q
"""

from __future__ import annotations

import json
import sqlite3
from contextlib import aclosing
from fractions import Fraction
from pathlib import Path

import pytest
from aigateway.config import Settings
from aigateway.harness.models import ScriptedModel
from aigateway.harness.models.base import TextDelta
from aigateway.tutor.turn import _evidence_line
from tests.api.helpers import client_for, completed
from tests.api.test_tutor_agent import agent_of, decide_requests, send, start
from tests.tutor_kit import SHIRT, body, decision, gateway, plan

OUT = Path(__file__).parent / "evidence"
PROBLEM = {**SHIRT, "id": "diagnosis-audit-synthetic", "stem": SHIRT["stem"] + "（单位：元）"}
RAW_MODEL_OUTPUTS = []
ENTRY = {"kind": "number", "value": "102.4", "reportedCorrect": False}


@pytest.fixture(autouse=True)
def capture_raw_outputs(monkeypatch):
    RAW_MODEL_OUTPUTS.clear()
    original = ScriptedModel.stream

    async def recording(self, request):
        record = {"model": self.name, "text": ""}
        RAW_MODEL_OUTPUTS.append(record)
        async with aclosing(original(self, request)) as source:
            async for chunk in source:
                if isinstance(chunk, TextDelta):
                    record["text"] += chunk.text
                yield chunk

    monkeypatch.setattr(ScriptedModel, "stream", recording)


@pytest.fixture
def settings(tmp_path):
    return Settings(_env_file=None, data_dir=tmp_path / "data", ocr_engine="fake")


def save(name, app, model, turns, **extra):
    agent = agent_of(app)
    requests = [
        {
            "messages": [{"role": m.role, "content": m.content} for m in r.messages],
            "temperature": r.temperature,
            "max_tokens": r.max_tokens,
        }
        for r in decide_requests(model)
    ]
    data = {
        "synthetic_only": True,
        "problem": PROBLEM,
        "initial_attempt": ENTRY,
        "requests": requests,
        "raw_model_outputs": RAW_MODEL_OUTPUTS,
        "sse": turns,
        "checkpoint": agent.snapshot(),
        **extra,
    }
    (OUT / f"{name}.json").write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n")


async def test_01_opposing_evidence_can_be_both_support_and_counterevidence(settings):
    """Correctly identifying 80% contradicts m2 ('80% off'), but is accepted as confirmation."""
    app, model, _ = gateway(
        settings,
        plans=[plan(variant=None)],
        solve="160",
        decide=[
            decision("p1"),
            decision(
                "final",
                move="verify",
                diagnosis={
                    "misconception": "m2",
                    "status": "confirmed",
                    "note": "学生以为八折便宜80%",
                    "support_ids": ["answer:1"],
                    "contradict_ids": ["answer:1"],
                },
            ),
        ],
    )
    async with client_for(app) as client:
        turns = [await start(client, body(problem=PROBLEM, attempt=ENTRY))]
        turns.append(await send(client, {"type": "choice", "key": "a"}))
        turns.append(await send(client, {"type": "number", "value": "160"}))
    agent = agent_of(app)
    note = agent.current_diagnosis()[0]
    assert note["status"] == "confirmed"
    assert note["support_ids"] == note["contradict_ids"] == ["answer:1"]
    assert next(e for e in agent.evidence if e.id == "answer:1").verdict == "correct"
    assert completed(turns[-1])["outcome"]["diagnosis"] == "以为八折是便宜了 80%"
    save("01-contradictory-confirmation", app, model, turns)


async def test_02_unrelated_correct_answer_can_mark_discount_misconception_repaired(settings):
    synthetic = plan(variant=None)
    synthetic["steps"][0].update(
        question="计算 2+3 的值。",
        answer={"kind": "number", "value": "5"},
        hints=["用加法计算", "把两个数相加"],
        mistakes=[],
        on_correct="这道计算题做对了。",
    )
    app, model, _ = gateway(
        settings,
        plans=[synthetic],
        solve="160",
        decide=[
            decision(
                "p1",
                diagnosis={
                    "misconception": "m1",
                    "status": "confirmed",
                    "support_ids": ["practice-entry"],
                },
            ),
            decision(
                "final",
                move="verify",
                diagnosis={
                    "misconception": "m1",
                    "status": "repaired",
                    "support_ids": ["answer:1"],
                },
            ),
        ],
    )
    async with client_for(app) as client:
        turns = [await start(client, body(problem=PROBLEM, attempt=ENTRY))]
        turns.append(await send(client, {"type": "number", "value": "5"}))
    agent = agent_of(app)
    evidence = next(e for e in agent.evidence if e.id == "answer:1")
    assert evidence.verdict == "correct" and not evidence.assisted
    assert "2+3" in evidence.question
    assert agent.current_diagnosis()[0]["status"] == "repaired"
    save("02-unrelated-repair", app, model, turns, synthetic_plan=synthetic)


async def test_03_different_new_hypotheses_overwrite_one_another(settings):
    app, model, _ = gateway(
        settings,
        plans=[plan(variant=None)],
        solve="160",
        decide=[
            decision(
                "p1",
                diagnosis={
                    "misconception": "new",
                    "status": "confirmed",
                    "note": "把折扣对象用错了",
                    "support_ids": ["practice-entry"],
                },
            ),
            decision(
                "p2",
                diagnosis={
                    "misconception": "new",
                    "status": "suspected",
                    "note": "把百分数当整数",
                    "support_ids": ["answer:1"],
                },
            ),
        ],
    )
    async with client_for(app) as client:
        turns = [await start(client, body(problem=PROBLEM, attempt=ENTRY))]
        turns.append(await send(client, {"type": "choice", "key": "a"}))
    agent = agent_of(app)
    assert len(agent.diagnosis) == 2
    assert len(agent.current_diagnosis()) == 1
    assert agent.current_diagnosis()[0]["note"] == "把百分数当整数"
    assert agent.diagnosis_text() is None
    before = agent.current_diagnosis()
    agent.restore(agent.snapshot())
    assert agent.current_diagnosis() == before
    save("03-new-hypothesis-collision", app, model, turns)


async def test_04_final_correct_answer_does_not_reassess_diagnosis(settings):
    app, model, _ = gateway(
        settings,
        plans=[plan(variant=None)],
        solve="160",
        decide=[
            decision(
                "final",
                move="verify",
                diagnosis={
                    "misconception": "m1",
                    "status": "confirmed",
                    "support_ids": ["practice-entry"],
                },
            ),
        ],
    )
    async with client_for(app) as client:
        turns = [await start(client, body(problem=PROBLEM, attempt=ENTRY))]
        turns.append(await send(client, {"type": "number", "value": "160"}))
    agent = agent_of(app)
    assert completed(turns[-1])["outcome"]["solved"]
    assert agent.current_diagnosis()[0]["status"] == "confirmed"
    assert agent.current_diagnosis()[0]["support_ids"] == ["practice-entry"]
    assert len(decide_requests(model)) == 1
    save("04-terminal-diagnosis-not-reassessed", app, model, turns)


async def test_05_evidence_rendering_loses_verdict_origin(settings):
    app, model, _ = gateway(
        settings, plans=[plan(variant=None)], solve="160", decide=[decision("p1")]
    )
    async with client_for(app) as client:
        turns = [await start(client, body(problem=PROBLEM, attempt=ENTRY))]
    agent = agent_of(app)
    evidence = agent.evidence[0]
    rendered = {
        s: _evidence_line(evidence.model_copy(update={"source": s}), agent.problem, agent.script)
        for s in ("program", "agent", "check")
    }
    assert len(set(rendered.values())) == 1
    save("05-evidence-provenance-loss", app, model, turns, rendered_by_origin=rendered)


async def test_06_cited_evidence_can_be_missing_from_next_prompt(settings):
    app, model, _ = gateway(
        settings,
        plans=[plan(variant=None)],
        solve="160",
        decide=[
            decision(
                "p1",
                diagnosis={
                    "misconception": "m1",
                    "status": "confirmed",
                    "support_ids": ["practice-entry"],
                },
            ),
            decision("p2"),
        ],
    )
    async with client_for(app) as client:
        turns = [await start(client, body(problem=PROBLEM, attempt=ENTRY))]
        agent = agent_of(app)
        # Isolated boundary fixture: 13 later records, all retained by MAX_EVIDENCE=24.
        # Persist through the normal store because Runner restores its checkpoint on every input.
        seed = agent.evidence[0]
        agent.evidence.extend(
            seed.model_copy(
                update={"id": f"synthetic:{i}", "input": {"type": "number", "value": str(i)}}
            )
            for i in range(13)
        )
        store = app.state.container.tasks.tasks
        store_path = store.path
        with sqlite3.connect(store_path) as db:
            db.execute(
                "UPDATE tasks SET checkpoint=? WHERE task_id=?",
                (json.dumps(agent.snapshot(), ensure_ascii=False), agent.id),
            )
        turns.append(await send(client, {"type": "choice", "key": "a"}))
    text = str(decide_requests(model)[-1].messages[1].content)
    assert "依据 ['practice-entry']" in text
    assert "- practice-entry｜" not in text
    assert any(e.id == "practice-entry" for e in agent_of(app).evidence)
    save(
        "06-dangling-prompt-reference",
        app,
        model,
        turns,
        fixture_note="Synthetic 13-record boundary state was written only to isolated SQLite.",
    )


async def test_07_verified_final_does_not_verify_teaching_checkpoint_answers(settings):
    """Independent arithmetic oracle: 2+3=5; only the plan's intermediate answer is corrupted."""
    synthetic = plan(variant=None)
    synthetic["steps"][0].update(
        question="计算 2+3 的值。",
        answer={"kind": "number", "value": "6"},
        hints=["用加法计算", "把两个数相加"],
        mistakes=[],
        on_correct="做对了。",
    )
    app, model, _ = gateway(
        settings,
        plans=[synthetic],
        solve="160",
        decide=[
            decision("p1"),
            decision("p2"),
        ],
    )
    expected = str(Fraction(2) + Fraction(3))
    assert expected == "5"
    async with client_for(app) as client:
        turns = [await start(client, body(problem=PROBLEM, attempt=ENTRY))]
        turns.append(await send(client, {"type": "number", "value": expected}))
    agent = agent_of(app)
    evidence = next(e for e in agent.evidence if e.id == "answer:1")
    assert agent.script.assessment.status == "verified"
    assert agent.script.answers_trusted
    assert evidence.source == "program" and evidence.verdict == "incorrect"
    assert not agent.ledger.passed("p1")
    save(
        "07-checkpoint-answer-trust",
        app,
        model,
        turns,
        synthetic_plan=synthetic,
        independent_oracle={
            "expression": "2+3",
            "expected": expected,
            "final_expected": str(Fraction(128) / Fraction(8, 10)),
        },
    )
