"""Offline architecture probes. Does not modify production modules or live data.

Run from repository root:
  services/ai-gateway/.venv/bin/python docs/reviews/2026-10-30-agent-harness-loop/audit.py

Assertions characterize BOTH failures and guarantees; see each probe's contract.
The report distinguishes a successfully reproduced defect from a product pass.
"""

from __future__ import annotations

import argparse
import asyncio
import json
import logging
import sqlite3
import sys
import tempfile
from collections import Counter
from contextlib import aclosing
from dataclasses import asdict
from fractions import Fraction
from importlib.metadata import version
from pathlib import Path

SCRIPT = Path(__file__).resolve()
ROOT = SCRIPT.parents[3]
SERVICE = ROOT / "services/ai-gateway"
sys.path[:0] = [str(SERVICE / "src"), str(SERVICE)]

from aigateway.config import Settings
from aigateway.education.guards import AnswerLeakGuard, GuardContext, ProtectedAnswer
from aigateway.harness import Harness, Skill
from aigateway.harness.agent import (
    AgentDefinition,
    BudgetLimits,
    Emit,
    Finish,
    Reserve,
    ResultRejected,
)
from aigateway.harness.manager import TaskManager
from aigateway.harness.models import ChatMessage, ModelRouter, ScriptedModel, ScriptedReply, Tier
from aigateway.harness.models.base import ToolCall
from aigateway.harness.tasks import TaskConflict
from aigateway.harness.tools import MATH_TOOLS, ToolRegistry
from pydantic import BaseModel
from tests.api.helpers import blocks, client_for, completed
from tests.api.test_tutor_agent import agent_of, decide_requests, send, start
from tests.tutor_kit import ABS, ABS_PLAN, SHIRT, SHIRT_PLAN, body, decision, gateway, plan

_original_scripted_stream = ScriptedModel.stream


async def recorded_scripted_stream(self, request):
    # Snapshot on entry: Harness.run mutates its message list between tool/repair calls.
    # Reading ScriptedModel.requests only after execution would misrepresent earlier requests.
    if not hasattr(self, "audit_streams"):
        self.audit_streams = []
    record = {"request": asdict(request), "chunks": []}
    self.audit_streams.append(record)
    try:
        async with aclosing(_original_scripted_stream(self, request)) as stream:
            async for chunk in stream:
                record["chunks"].append({"type": type(chunk).__name__, **asdict(chunk)})
                yield chunk
    except BaseException as error:
        record["error"] = f"{type(error).__name__}: {error}"
        raise


ScriptedModel.stream = recorded_scripted_stream


def requests_of(model):
    return [entry["request"] for entry in getattr(model, "audit_streams", [])]


def save(path, value):
    path.write_text(json.dumps(value, ensure_ascii=False, indent=2, default=str) + "\n")


def database(path):
    with sqlite3.connect(path) as db:
        db.row_factory = sqlite3.Row
        return {
            table: [dict(row) for row in db.execute(f"SELECT * FROM {table}")]
            for table in ("tasks", "runs", "task_budgets")
        }


def settings(directory):
    return Settings(
        _env_file=None,
        data_dir=directory,
        app_env="dev",
        auth_mode="dev",
        ocr_engine="fake",
        model_light="",
        model_reasoning="",
        model_vision="",
        model_verify="",
        plan_verify_bank=False,
    )


def project_diagnosis(notes):
    """Independent candidate semantics: latest state per hypothesis wins."""
    latest = {}
    for note in notes:
        latest[note["misconception"]] = note
    return [key for key, note in latest.items() if note["status"] in ("confirmed", "repaired")]


async def teaching_case(folder, name, problem, lesson, decisions, inputs=(), attempt=None):
    directory = folder / name
    directory.mkdir()
    app, model, reasoning = gateway(
        settings(directory),
        plans=[lesson],
        solve=lesson["answers"][0]["value"],
        decide=decisions,
        wrapups=[{"message": "", "variant": "offer"}],
    )
    traces = []
    async with client_for(app) as client:
        events = await start(client, body(problem=problem, attempt=attempt))
        traces.append(
            {
                "request": body(problem=problem, attempt=attempt),
                "events": events,
                "checkpoint": agent_of(app).snapshot(),
            }
        )
        for index, value in enumerate(inputs):
            events = await send(client, value, event_id=f"e{index + 1}")
            traces.append(
                {
                    "request": {"input": value, "eventId": f"e{index + 1}"},
                    "events": events,
                    "checkpoint": agent_of(app).snapshot(),
                }
            )
    requests = requests_of(model)
    raw = {
        "problem": problem,
        "lesson": lesson,
        "scripted_outputs": decisions,
        "model_requests": requests,
        "preparation_requests": requests_of(reasoning),
        "model_streams": model.audit_streams,
        "preparation_streams": reasoning.audit_streams,
        "turns": traces,
        "database": database(directory / "harness.sqlite3"),
    }
    save(folder / f"{name}.json", raw)
    return agent_of(app), traces, model


async def teaching_probes(folder):
    results = []
    clean_abs = plan(ABS_PLAN, variant=None)
    entry = {"kind": "choice", "value": "a", "reportedCorrect": False}
    agent, traces, _ = await teaching_case(
        folder,
        "T1_diagnosis_retraction",
        ABS,
        clean_abs,
        [
            decision("p2", diagnosis={"misconception": "m1", "status": "confirmed"}),
            decision(
                "final", move="verify", diagnosis={"misconception": "m1", "status": "ruled_out"}
            ),
        ],
        [{"type": "number", "value": "5"}, {"type": "choice", "key": "b"}],
        entry,
    )
    outcome = completed(traces[-1]["events"])["outcome"]
    expected = project_diagnosis(agent.diagnosis)
    assert expected == [] and agent.misconception_found() == "m1" and outcome["diagnosis"]
    results.append(
        {
            "id": "T1",
            "classification": "reproduced_defect",
            "contract": "A ruled-out hypothesis must not be exported as confirmed diagnosis",
            "expected": expected,
            "actual": outcome["diagnosis"],
        }
    )

    agent, traces, model = await teaching_case(
        folder,
        "T2_rejected_diagnosis",
        ABS,
        clean_abs,
        [
            decision("unknown", diagnosis={"misconception": "m1", "status": "confirmed"}),
            decision("p2"),
        ],
    )
    assert [d["source"] for d in agent.decisions] == ["rejected", "model"]
    assert agent.diagnosis and agent.diagnosis[-1]["status"] == "confirmed" and not agent.evidence
    retry_prompt = str(decide_requests(model)[1].messages[1].content)
    assert "m1，confirmed" in retry_prompt
    results.append(
        {
            "id": "T2",
            "classification": "reproduced_defect",
            "contract": "A rejected teaching proposal must not silently commit its diagnosis",
            "expected": "no confirmed diagnosis without an admitted proposal/evidence",
            "actual": agent.diagnosis,
            "retry_context_contaminated": True,
        }
    )

    message = "先用折扣关系：用折后价除以折扣，就能得到标价。"
    evidence = {}
    for move in ("socratic", "explain"):
        agent, traces, _ = await teaching_case(
            folder,
            f"T3_help_{move}",
            SHIRT,
            plan(SHIRT_PLAN, variant=None),
            [decision("final", move=move, message=message)],
            [{"type": "number", "value": "160"}],
        )
        evidence[move] = completed(traces[-1]["events"])["outcome"]
        assert message in [b.get("markdown") for b in blocks(traces[0]["events"])]
    assert Fraction(128) / Fraction(4, 5) == 160
    assert evidence["socratic"]["hintsUsed"] == 0 and evidence["explain"]["hintsUsed"] == 1
    results.append(
        {
            "id": "T3",
            "classification": "reproduced_defect",
            "contract": "Identical delivered instruction must have identical assistance evidence",
            "only_changed_variable": "move",
            "actual": evidence,
            "client_mapping": "zero hints+zero wrong => independent; one L1 => helped",
        }
    )

    agent, traces, _ = await teaching_case(
        folder,
        "T4_passed_checkpoint",
        SHIRT,
        plan(SHIRT_PLAN, variant=None),
        [decision("p1")] * 4,
        [{"type": "choice", "key": "a"}] * 3,
    )
    assert agent.ledger.passed("p1") and agent.ledger.current == "p1" and not agent.ledger.solved
    assert len([e for e in agent.evidence if e.verdict == "correct"]) == 3
    results.append(
        {
            "id": "T4",
            "classification": "reproduced_missing_guard",
            "contract": "Do not re-ask an already passed checkpoint without an explicit reason",
            "actual": {
                "current": agent.ledger.current,
                "passed": True,
                "correct_answers": len(agent.evidence),
                "solved": agent.ledger.solved,
            },
        }
    )

    bad = {
        "phase": "solve",
        "question": "$2+2$ 等于多少？",
        "answer": {"kind": "number", "value": "5"},
        "hints": ["把两份数量合起来", "逐个计数"],
        "on_correct": "对了。",
    }
    agent, traces, _ = await teaching_case(
        folder,
        "T5_bad_math",
        ABS,
        clean_abs,
        [decision(question=bad), decision("adaptive-1")],
        [{"type": "number", "value": "4"}],
    )
    assert 2 + 2 == 4 and agent.evidence[-1].verdict == "incorrect"
    results.append(
        {
            "id": "T5",
            "classification": "reproduced_capability_gap",
            "contract": "A generated item answer is not mathematical ground truth",
            "independent_answer": 4,
            "accepted_model_answer": 5,
            "student_verdict": agent.evidence[-1].verdict,
            "limitation": "Synthetic injection proves admission behavior, not model error incidence",
        }
    )

    guard = AnswerLeakGuard()
    a = guard.check(
        "答案是 160。",
        GuardContext(protected=[ProtectedAnswer("final", ("160",))], public_text="八折后卖128元"),
    )
    b = guard.check(
        "答案是 2。",
        GuardContext(
            protected=[ProtectedAnswer("final", ("2",))],
            public_text="一个数除以2等于1，这个数是多少？",
        ),
    )
    c = guard.check(
        "答案是 B。", GuardContext(protected=[ProtectedAnswer("final", ("b",))], public_text="")
    )
    assert a.action != "allow" and b.action == c.action == "allow"
    results.append(
        {
            "id": "T6",
            "classification": "reproduced_guard_boundary",
            "contract": "Literal answer matching is not semantic answer protection",
            "actual": {
                "new_numeric_answer": a.action,
                "answer_already_in_stem": b.action,
                "single_choice_letter": c.action,
            },
        }
    )

    # The independent second opinion fails; a wrong but structurally valid lesson survives.
    directory = folder / "T7_missing_verification"
    directory.mkdir()
    wrong_plan = plan(
        SHIRT_PLAN,
        variant=None,
        final_answer="标价是159元",
        answers=[{"kind": "number", "value": "159", "unit": "元"}],
    )
    app, model, reasoning = gateway(
        settings(directory),
        plans=[wrong_plan],
        solve=None,
        decide=[decision("final", move="verify")],
        wrapups=[{"message": "", "variant": "offer"}],
    )
    async with client_for(app) as client:
        opening = await start(client, body(problem=SHIRT))
        done = await send(client, {"type": "number", "value": "159"}, event_id="e1")
    agent = agent_of(app)
    actual = completed(done)["outcome"]
    assert Fraction(128) / Fraction(4, 5) == 160
    assert not agent.script.uncertain and actual["solved"] and actual["evidenceEligible"]
    save(
        folder / "T7_missing_verification.json",
        {
            "problem": SHIRT,
            "scripted_outputs": [wrong_plan],
            "independent_answer": 160,
            "opening": opening,
            "done": done,
            "checkpoint": agent.snapshot(),
            "model_requests": requests_of(model),
            "preparation_requests": requests_of(reasoning),
            "model_streams": model.audit_streams,
            "preparation_streams": reasoning.audit_streams,
            "database": database(directory / "harness.sqlite3"),
        },
    )
    results.append(
        {
            "id": "T7",
            "classification": "reproduced_trust_gap",
            "contract": "No second opinion is not a verified mathematical answer",
            "independent_answer": 160,
            "accepted_answer": 159,
            "actual": {"uncertain": agent.script.uncertain, "outcome": actual},
            "limitation": "Synthetic solver failure plus wrong plan; not an observed model error rate",
        }
    )
    from aigateway.ops.context import client_label
    from aigateway.protocol.tutor import HintRequestInput, NumberInput

    directory = folder / "T8_cancelled_help"
    directory.mkdir()
    lesson = plan(SHIRT_PLAN, variant=None)
    app, model, reasoning = gateway(
        settings(directory),
        plans=[lesson],
        solve="160",
        decide=[decision("final", move="verify")],
        wrapups=[{"message": "", "variant": "offer"}],
    )
    async with client_for(app) as client:
        opening = await start(client, body(problem=SHIRT))
    service = app.state.container.tutor
    token = client_label.set("dev")
    try:
        shown = []
        async with aclosing(service.send("s1", HintRequestInput(), "help")) as stream:
            async for event in stream:
                shown.append((event.event, event.to_wire()))
                if event.event == "block_completed" and event.block.type == "hint":
                    await service.cancel("s1")
        after_cancel = agent_of(app).snapshot()
        done = []
        async with aclosing(service.send("s1", NumberInput(value="160"), "answer")) as stream:
            async for event in stream:
                done.append((event.event, event.to_wire()))
        outcome = completed(done)["outcome"]
        assert any(b["type"] == "hint" for b in blocks(shown))
        assert not any(name == "turn_completed" for name, _ in shown)
        assert after_cancel["ledger"]["hints_used"] == 0 and outcome["hintsUsed"] == 0
        save(
            folder / "T8_cancelled_help.json",
            {
                "problem": SHIRT,
                "turns": [
                    {"events": opening},
                    {"events": shown, "interrupted": True},
                    {"events": done},
                ],
                "after_cancel": after_cancel,
                "checkpoint": agent_of(app).snapshot(),
                "model_requests": requests_of(model),
                "model_streams": model.audit_streams,
                "database": database(directory / "harness.sqlite3"),
            },
        )
        results.append(
            {
                "id": "T8",
                "classification": "reproduced_exposure_gap",
                "contract": "Rolling back a run cannot retract already delivered help",
                "actual": {"hint_block_delivered": True, "run_cancelled": True, "outcome": outcome},
                "limitation": "Proves event delivery to a consumer; actual visual exposure checked by client reducer",
            }
        )
    finally:
        client_label.reset(token)
    return results


async def ask_probe(folder):
    from tests.api.test_ask_api import CLARIFY, ask_body, check
    from tests.api.test_ask_api import decision as ask_decision
    from tests.api.test_ask_api import gateway as ask_gateway
    from tests.api.test_ask_api import send as ask_send
    from tests.api.test_ask_api import start as ask_start

    directory = folder / "A1_ask_feedback"
    directory.mkdir()
    replies = [
        ask_decision(move="clarify", ask=CLARIFY),
        ask_decision(move="diagnose", ask=check("$(-2)\\times(-3)$ 等于多少？", "6")),
        ask_decision(move="wrap_up", message="乘法里，同号两个数相乘，积为正。"),
    ]
    app, model = ask_gateway(settings(directory), replies)
    turns = []
    async with client_for(app) as client:
        turns.append(await ask_start(client, ask_body()))
        turns.append(await ask_send(client, {"type": "choice", "key": "a"}, event_id="e1"))
        turns.append(await ask_send(client, {"type": "number", "value": "6"}, event_id="e2"))
    assert (-2) * (-3) == 6
    assert any(b.get("tone") == "positive" for b in blocks(turns[-1]))
    assert completed(turns[-1])["phase"] == "completed"
    assert all("outcome" not in completed(t) for t in turns)
    assert "correct" in str(model.requests[-1].messages[-1].content)
    save(
        folder / "A1_ask_feedback.json",
        {
            "scripted_outputs": replies,
            "turns": turns,
            "model_requests": requests_of(model),
            "model_streams": model.audit_streams,
            "database": database(directory / "harness.sqlite3"),
        },
    )
    return [
        {
            "id": "A1",
            "classification": "verified_ask_integration",
            "actual": "clarify -> check -> program feedback in next context -> wrap_up; no learning outcome",
        }
    ]


async def candidate_probe(folder):
    """Process-local candidate only: no production file writes or live requests."""
    from aigateway.tutor.agent import TutorAgent
    from aigateway.tutor.turn import DiagnosisUpdate, TurnStream

    old_select = TutorAgent.misconception_found
    old_diagnose = TurnStream._diagnose
    old_complete = TurnStream._complete

    def latest(self):
        current = {}
        for note in self.diagnosis:
            if note.get("misconception"):
                current[note["misconception"]] = note
        for note in reversed(self.diagnosis):
            key = note.get("misconception")
            if key and current[key] is note and note["status"] in ("confirmed", "repaired"):
                return key
        hits = Counter(
            e.misconception
            for e in self.evidence
            if e.misconception
            and e.verdict != "correct"
            and current.get(e.misconception, {}).get("status") != "ruled_out"
        )
        return hits.most_common(1)[0][0] if hits else None

    def stage(self, value):
        self.fields["diagnosis"] = value

    def complete(self):
        value = self.fields.get("diagnosis")
        if value is not None:
            self.agent.note_diagnosis(DiagnosisUpdate.model_validate(value))
        return old_complete(self)

    entry = {"kind": "choice", "value": "a", "reportedCorrect": False}
    try:
        TutorAgent.misconception_found = latest
        TurnStream._diagnose = stage
        TurnStream._complete = complete
        agent, traces, model = await teaching_case(
            folder,
            "C1_latest_diagnosis",
            ABS,
            plan(ABS_PLAN, variant=None),
            [
                decision("p2", diagnosis={"misconception": "m1", "status": "confirmed"}),
                decision(
                    "final", move="verify", diagnosis={"misconception": "m1", "status": "ruled_out"}
                ),
            ],
            [{"type": "number", "value": "5"}, {"type": "choice", "key": "b"}],
            entry,
        )
        result = completed(traces[-1]["events"])["outcome"]
        assert agent.misconception_found() is None and result.get("diagnosis") is None
        assert (
            result["solved"] and result["wrongAttempts"] == 1 and len(decide_requests(model)) == 2
        )
        agent, traces, model = await teaching_case(
            folder,
            "C2_staged_diagnosis",
            ABS,
            plan(ABS_PLAN, variant=None),
            [
                decision("unknown", diagnosis={"misconception": "m1", "status": "confirmed"}),
                decision("p2"),
            ],
        )
        assert not agent.diagnosis
        retry = str(decide_requests(model)[1].messages[1].content)
        assert "m1，confirmed" not in retry and len(decide_requests(model)) == 2
        assert agent.ledger.current == "p2"
    finally:
        TutorAgent.misconception_found = old_select
        TurnStream._diagnose = old_diagnose
        TurnStream._complete = old_complete
    return [
        {
            "id": "C1_C2",
            "classification": "isolated_candidate_comparison",
            "changed": [
                "project latest diagnosis by hypothesis ID",
                "stage diagnosis until admitted turn completes",
            ],
            "actual": "T1/T2 oracles now pass; same model-call counts; solved/wrong counters and selected checkpoint preserved",
            "limitation": "Two deterministic cases only; not a production implementation or full compatibility claim",
        }
    ]


class StepOutput(BaseModel):
    value: int


STEP = Skill[str, StepOutput](
    name="audit.step",
    tier=Tier.light,
    instructions="Return a value.",
    build_messages=lambda text: [ChatMessage.user(text)],
    output=StepOutput,
    max_tokens=10,
    max_steps=1,
    max_repairs=0,
)
DEFINITION = AgentDefinition(
    "audit",
    "1",
    skills=("audit.step",),
    budget=BudgetLimits(model_calls=4, output_tokens=40),
    run_seconds=10,
)


class ProbeAgent:
    definition = DEFINITION

    def __init__(self, model):
        self.count = 0
        self.ids = 0
        self.harness = Harness(ModelRouter({Tier.light: [model]}), ToolRegistry())
        self.gate = asyncio.Event()

    def snapshot(self):
        return {"count": self.count, "ids": self.ids}

    def restore(self, checkpoint):
        self.count, self.ids = checkpoint["count"], checkpoint["ids"]

    def verify(self, result, checkpoint, completed):
        return result["count"] == checkpoint["count"]

    async def execute(self, run):
        self.ids += 1
        yield Reserve({"count": self.count, "ids": self.ids})
        result = await self.harness.run(STEP, "synthetic")
        self.count += result.value
        yield Emit({"phase": "output", "count": self.count}, durable=True)
        if run.payload.get("hold"):
            await self.gate.wait()
        count = self.count + int(run.payload.get("invalid", False))
        yield Finish({"count": count}, self.snapshot())


async def collect(manager, live, event, payload):
    async with aclosing(manager.run(live, event, payload)) as stream:
        return [asdict(item) async for item in stream]


async def runtime_probes(folder):
    results = []
    path = folder / "R1_runtime.sqlite3"
    manager = TaskManager(path)
    model = ScriptedModel(['{"value":1}'] * 4)
    agent = ProbeAgent(model)
    live = manager.create("synthetic", "task", agent)
    first = await collect(manager, live, "e1", {})
    replay = await collect(manager, live, "e1", {})
    assert first[-1] == replay[-1] and len(model.requests) == 1 and agent.count == 1
    try:
        await collect(manager, live, "e1", {"changed": True})
    except TaskConflict:
        pass
    else:
        raise AssertionError("different payload accepted")
    # Model has produced output; an explicit cancellation is observed before Finish.
    async with aclosing(manager.run(live, "e2", {"hold": True})) as stream:
        async for item in stream:
            if item.kind == "output":
                manager.cancel("synthetic", "task")
    after_cancel = database(path)
    assert agent.count == 1 and after_cancel["task_budgets"][0]["model_calls"] == 2
    agent.gate.set()
    retried = await collect(manager, live, "e2", {"hold": True})
    assert agent.count == 2 and len(model.requests) == 3
    try:
        await collect(manager, live, "bad", {"invalid": True})
    except ResultRejected:
        pass
    else:
        raise AssertionError("invalid Finish committed")
    assert agent.count == 2
    save(
        folder / "R1_runtime.json",
        {
            "first": first,
            "replay": replay,
            "after_cancel": after_cancel,
            "retried": retried,
            "final": database(path),
        },
    )
    results.append(
        {
            "id": "R1",
            "classification": "verified_guarantees",
            "actual": [
                "committed event replay makes no new call",
                "different payload rejected",
                "cancel rolls state back",
                "spent budget remains charged",
                "retry can progress",
                "domain-invalid result rolls back",
            ],
        }
    )
    # Mutation sensitivity: a deliberately bypassed verifier admits the invalid result.
    mutant_path = folder / "R2_mutation.sqlite3"
    mutant = TaskManager(mutant_path)
    mutant_agent = ProbeAgent(ScriptedModel(['{"value":1}']))
    mutant_agent.verify = lambda *args: True
    mutant_live = mutant.create("synthetic", "mutant", mutant_agent)
    events = await collect(mutant, mutant_live, "bad", {"invalid": True})
    mismatch = events[-1]["payload"]["count"] != mutant_agent.count
    assert mismatch
    save(
        folder / "R2_mutation.json",
        {"events": events, "database": database(mutant_path), "oracle_failed": mismatch},
    )
    results.append(
        {
            "id": "R2",
            "classification": "mutation_detected",
            "mutation": "bypass domain verifier on isolated ProbeAgent",
            "oracle": "result.count == checkpoint.count",
            "violation_detected": mismatch,
        }
    )
    return results


async def tool_probe(folder):
    tool = ToolCall("c1", "calc", '{"expression":"128/(4/5)"}')
    model = ScriptedModel([ScriptedReply(tool_calls=[tool]), '{"value":160}'])
    harness = Harness(ModelRouter({Tier.light: [model]}), ToolRegistry(MATH_TOOLS))
    skill = Skill[str, StepOutput](
        name="audit.tool",
        tier=Tier.light,
        instructions="Calculate.",
        build_messages=lambda text: [ChatMessage.user(text)],
        output=StepOutput,
        tools=("calc",),
        max_steps=3,
    )
    result = await harness.run(skill, "synthetic")
    tool_messages = [m for m in model.requests[-1].messages if m.role == "tool"]
    assert result.value == 160 and len(tool_messages) == 1
    assert json.loads(tool_messages[0].content)["exact"] == "160"
    # Re-asking the model with a structured validation error is a separate loop.
    repair_model = ScriptedModel(['{"value":"not-an-integer"}', '{"value":160}'])
    repaired = await Harness(ModelRouter({Tier.light: [repair_model]}), ToolRegistry()).run(
        Skill[str, StepOutput](
            name="audit.repair",
            tier=Tier.light,
            instructions="Return a value.",
            build_messages=lambda text: [ChatMessage.user(text)],
            output=StepOutput,
            max_steps=2,
            max_repairs=1,
        ),
        "synthetic",
    )
    assert repaired.value == 160 and len(repair_model.requests) == 2
    save(
        folder / "H1_tool_and_repair.json",
        {
            "tool_requests": requests_of(model),
            "repair_requests": requests_of(repair_model),
            "tool_streams": model.audit_streams,
            "repair_streams": repair_model.audit_streams,
            "result": result.model_dump(),
        },
    )
    return [
        {
            "id": "H1",
            "classification": "verified_inner_loops",
            "actual": "model -> calc -> model with actual tool result; invalid schema -> error feedback -> repair",
            "limitation": "checks feedback delivery, not whether a real model reasons correctly from it",
        }
    ]


async def crash_child(path, boundary):
    manager = TaskManager(path)
    agent = ProbeAgent(ScriptedModel(['{"value":1}']))
    live = manager.create("synthetic", "crash", agent)
    payload = {"hold": boundary == "before_commit"}
    async with aclosing(manager.run(live, "e1", payload)) as stream:
        async for item in stream:
            reached = (boundary == "before_commit" and item.kind == "output") or (
                boundary == "after_commit" and item.kind == "waiting"
            )
            if reached:
                print("BOUNDARY:" + boundary, flush=True)
                await asyncio.Event().wait()


async def crash_probes(folder):
    out = []
    for boundary in ("before_commit", "after_commit"):
        path = folder / f"R3_{boundary}.sqlite3"
        process = await asyncio.create_subprocess_exec(
            sys.executable,
            str(SCRIPT),
            "--crash-child",
            str(path),
            "--boundary",
            boundary,
            stdout=asyncio.subprocess.PIPE,
            stderr=asyncio.subprocess.PIPE,
        )
        try:
            line = (await asyncio.wait_for(process.stdout.readline(), 20)).decode().strip()
            assert line == "BOUNDARY:" + boundary, line
            process.kill()  # Actual SIGKILL, no finally/exception cleanup.
            await asyncio.wait_for(process.wait(), 10)
        finally:
            if process.returncode is None:
                process.kill()
                await asyncio.wait_for(process.wait(), 10)
        before = database(path)
        manager = TaskManager(path)
        checkpoint = manager.recover("synthetic", "crash", DEFINITION)
        model = ScriptedModel(['{"value":1}'])
        agent = ProbeAgent(model)
        agent.restore(checkpoint)
        live = manager.adopt("synthetic", "crash", agent)
        agent.gate.set()
        events = await collect(manager, live, "e1", {"hold": boundary == "before_commit"})
        after = database(path)
        assert agent.count == 1
        expected_calls = 1 if boundary == "before_commit" else 0
        assert len(model.requests) == expected_calls
        expected_budget = 2 if boundary == "before_commit" else 1
        assert after["task_budgets"][0]["model_calls"] == expected_budget
        assert before["runs"][0]["state"] == (
            "running" if boundary == "before_commit" else "committed"
        )
        save(
            folder / f"R3_{boundary}.json",
            {
                "killed_at": boundary,
                "exit_code": process.returncode,
                "before_recovery": before,
                "after_recovery": after,
                "replayed_or_retried": events,
                "new_model_calls": len(model.requests),
            },
        )
        out.append(
            {
                "boundary": boundary,
                "count_after_recovery": agent.count,
                "new_model_calls": len(model.requests),
                "budget_calls": expected_budget,
                "signal": process.returncode,
            }
        )
    return [{"id": "R3", "classification": "verified_process_recovery", "actual": out}]


async def main(output):
    output.mkdir(parents=True, exist_ok=True)
    summary = {
        "scope": "synthetic, offline; no live database or real model",
        "python": sys.version,
        "dependencies": {
            n: version(n)
            for n in ("fastapi", "starlette", "pydantic", "openai", "httpx", "pytest", "sympy")
        },
        "results": [],
    }
    summary["results"] += await teaching_probes(output)
    summary["results"] += await ask_probe(output)
    summary["results"] += await candidate_probe(output)
    summary["results"] += await tool_probe(output)
    summary["results"] += await runtime_probes(output)
    summary["results"] += await crash_probes(output)
    save(output / "summary.json", summary)
    print(json.dumps(summary, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", type=Path)
    parser.add_argument("--crash-child", type=Path)
    parser.add_argument("--boundary", choices=("before_commit", "after_commit"))
    args = parser.parse_args()
    logging.disable(logging.CRITICAL)
    if args.crash_child:
        asyncio.run(crash_child(args.crash_child, args.boundary))
    else:
        destination = args.output or Path(tempfile.mkdtemp(prefix="aiclass-agent-audit-"))
        print("Evidence directory:", destination, flush=True)
        asyncio.run(main(destination))
