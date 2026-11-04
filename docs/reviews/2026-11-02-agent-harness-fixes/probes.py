"""Independent counterexamples; failures are desired product invariants, not expected bugs.
All input/model/state is synthetic. No production module is edited.
Run from services/ai-gateway with PYTHONPATH=src:. and pytest this file.
"""

import asyncio
import json
import sqlite3
from contextlib import aclosing
from copy import deepcopy
from dataclasses import asdict, replace
from pathlib import Path

import pytest
from aigateway.config import Settings
from aigateway.harness import Harness, Skill
from aigateway.harness.agent import AgentDefinition, BudgetLimits, Emit, Finish, Reserve
from aigateway.harness.execution import BudgetExceeded, CapabilityDenied
from aigateway.harness.manager import TaskManager
from aigateway.harness.models import ChatMessage, ModelRouter, ScriptedModel, Tier
from aigateway.harness.tasks import TaskConflict, TaskStore
from aigateway.harness.tools import ToolRegistry
from aigateway.protocol.problem import Problem
from aigateway.tutor import agent as agent_module
from aigateway.tutor.agent import Evidence
from aigateway.tutor.assessment import AnswerAssessment, assess_literal
from aigateway.tutor.authoring import LessonPlan, plan_to_script
from aigateway.tutor.diagnosis import DiagnosisUpdate, admit
from aigateway.tutor.ledger import Ledger
from pydantic import BaseModel
from tests.api.helpers import blocks, client_for, completed
from tests.api.test_tutor_agent import agent_of, send, start
from tests.tutor_kit import SHIRT, body, decision, gateway, plan

OUT = Path(__file__).parent / "probe-evidence"


def save(name, **raw):
    OUT.mkdir(exist_ok=True)
    (OUT / f"{name}.json").write_text(
        json.dumps(raw, ensure_ascii=False, indent=2, default=str) + "\n"
    )


@pytest.fixture
def settings(tmp_path):
    return Settings(_env_file=None, data_dir=tmp_path / "data", ocr_engine="fake")


def arithmetic_plan():
    raw = plan(variant=None)
    raw["misconceptions"] = [
        {
            "id": "m1",
            "description": "把加法当成减法",
            "cause": "method",
            "signals": ["-1", "1"],
            "feedback": "加法表示合在一起。",
            "repair": "用另一道加法复核",
        }
    ]
    for s, (a, b) in zip(raw["steps"], [(2, 3), (4, 3)], strict=True):
        s.update(
            question=f"计算 {a}+{b} 的值。",
            answer={"kind": "number", "value": str(a + b)},
            hints=["想想合在一起的意思", "分别数出两部分"],
            mistakes=[
                {
                    "answer": str(a - b),
                    "feedback": "加法表示合在一起。",
                    "misconception": "m1",
                }
            ],
            on_correct="这道计算题做对了。",
        )
    return raw


def reviewed(script):
    return replace(
        script,
        steps=[
            replace(s, diagnosis_targets=("m1",)) if not s.final else s
            for s in script.steps
        ],
    )


def item(eid, *, correct=False, turn=1, resource="p1"):
    a, b = (4, 3) if resource == "p2" else (2, 3)
    return Evidence(
        id=eid,
        resource_id=resource,
        question=f"计算 {a}+{b} 的值。",
        input={"type": "number", "value": str(a + b if correct else a - b)},
        verdict="correct" if correct else "incorrect",
        source="program",
        misconception=None if correct else "m1",
        objective=True,
        turn=turn,
        reference_assessment=AnswerAssessment(
            status="verified", source="literal_arithmetic"
        ),
    )


def proposal(status, support, **other):
    return DiagnosisUpdate(
        misconception="m1", status=status, support_ids=support, **other
    )


@pytest.mark.parametrize(
    "question,value,status",
    [
        ("计算 0.1+0.2 的值。", "0.3", "verified"),
        ("计算 (2+3)/4 的值。", "1.25", "verified"),
        ("计算 2+3 的值。", "6", "conflict"),
        ("计算 2/0 的值。", "0", "unverified"),
        ("某商品打八折后是128元，求原价。", "160", "unverified"),
        ("计算 2**100 的值。", "0", "unverified"),
    ],
)
def test_reference_oracle(question, value, status):
    assert assess_literal(question, value).status == status


def test_unreviewed_math_cannot_confirm_a_concept():
    script = plan_to_script(
        LessonPlan.model_validate(arithmetic_plan()), Problem.model_validate(SHIRT)
    )
    accepted, reason = admit(
        proposal("confirmed", ["old-error"]),
        evidence=[item("old-error")],
        script=script,
        history=[],
        turn=2,
    )
    save("unreviewed-probe", accepted=accepted, reason=reason)
    assert accepted is None and reason == "reviewed_probe_required"


def test_prior_counterevidence_cannot_be_omitted_to_confirm():
    script = reviewed(
        plan_to_script(
            LessonPlan.model_validate(arithmetic_plan()), Problem.model_validate(SHIRT)
        )
    )
    evidence = [
        item("old-error"),
        item("later-correct", correct=True, turn=3, resource="p2"),
    ]
    suspected, _ = admit(
        proposal("suspected", ["old-error"], contradict_ids=["later-correct"]),
        evidence=evidence,
        script=script,
        history=[],
        turn=3,
    )
    accepted, reason = admit(
        proposal("confirmed", ["old-error"]),
        evidence=evidence,
        script=script,
        history=[suspected],
        turn=4,
    )
    save(
        "omitted-existing-counterevidence",
        evidence=[e.model_dump() for e in evidence],
        history=[suspected],
        proposal=proposal("confirmed", ["old-error"]).model_dump(),
        accepted=accepted,
        reason=reason,
    )
    assert accepted is None, (
        "A proposal omitted known counterevidence and was promoted to confirmed"
    )


def test_repaired_diagnosis_cannot_reconfirm_using_older_error():
    script = reviewed(
        plan_to_script(
            LessonPlan.model_validate(arithmetic_plan()), Problem.model_validate(SHIRT)
        )
    )
    evidence = [
        item("old-error"),
        item("later-correct", correct=True, turn=3, resource="p2"),
    ]
    confirmed, _ = admit(
        proposal("confirmed", ["old-error"]),
        evidence=evidence[:1],
        script=script,
        history=[],
        turn=2,
    )
    repaired, _ = admit(
        proposal("repaired", ["later-correct"]),
        evidence=evidence,
        script=script,
        history=[confirmed],
        turn=3,
    )
    assert confirmed and repaired
    stale, reason = admit(
        proposal("confirmed", ["old-error"]),
        evidence=evidence,
        script=script,
        history=[confirmed, repaired],
        turn=4,
    )
    save(
        "stale-reconfirmation",
        evidence=[e.model_dump() for e in evidence],
        history=[confirmed, repaired],
        accepted=stale,
        reason=reason,
    )
    assert stale is None, "Old error evidence silently reinstated a repaired diagnosis"


@pytest.mark.asyncio
async def test_stale_reconfirmation_is_blocked_at_real_runner_commit(
    settings, monkeypatch
):
    original = agent_module.plan_to_script
    monkeypatch.setattr(
        agent_module, "plan_to_script", lambda p, q: reviewed(original(p, q))
    )
    raw_decisions = [
        decision("p1"),
        decision(
            "p2",
            move="socratic",
            diagnosis={
                "misconception": "m1",
                "status": "confirmed",
                "support_ids": ["answer:1"],
            },
        ),
        decision(
            "final",
            move="verify",
            diagnosis={
                "misconception": "m1",
                "status": "repaired",
                "support_ids": ["answer:2"],
            },
        ),
        decision(
            "final",
            move="verify",
            diagnosis={
                "misconception": "m1",
                "status": "confirmed",
                "support_ids": ["answer:1"],
            },
        ),
    ]
    app, model, _ = gateway(
        settings, plans=[arithmetic_plan()], solve="160", decide=raw_decisions
    )
    async with client_for(app) as client:
        turns = [await start(client, body(problem=SHIRT))]
        turns.append(await send(client, {"type": "number", "value": "-1"}))
        turns.append(await send(client, {"type": "number", "value": "7"}))
        assert agent_of(app).current_diagnosis()[0]["status"] == "repaired"
        turns.append(await send(client, {"type": "number", "value": "100"}))
    agent = agent_of(app)
    persisted = app.state.container.tasks.tasks.load(
        agent.owner, agent.id, agent.definition
    )
    save(
        "stale-reconfirmation-runner",
        requests=[asdict(r) for r in model.requests],
        decisions=raw_decisions,
        sse=turns,
        checkpoint=persisted,
        current=agent.current_diagnosis(),
    )
    assert agent.current_diagnosis()[0]["status"] == "repaired", (
        "Harness committed a stale reconfirmation"
    )


@pytest.mark.asyncio
async def test_waiting_payload_must_match_checkpoint_input_contract(settings):
    app, _, _ = gateway(
        settings, plans=[arithmetic_plan()], solve="160", decide=[decision("p1")]
    )
    async with client_for(app) as client:
        events = await start(client, body(problem=SHIRT))
    agent = agent_of(app)
    valid = completed(events)
    assert agent.verify(valid, agent.snapshot(), False)
    mutated = deepcopy(valid)
    mutated["awaiting"] = {"kind": "none"}
    accepted = agent.verify(mutated, agent.snapshot(), False)
    save(
        "waiting-without-input",
        valid=valid,
        mutated=mutated,
        checkpoint=agent.snapshot(),
        accepted=accepted,
    )
    assert not accepted, (
        "verify accepted no input while ledger is waiting for an answer"
    )


@pytest.mark.asyncio
async def test_first_completion_without_outcome_is_rejected_by_runner(
    settings, monkeypatch
):
    app, _, _ = gateway(
        settings,
        plans=[arithmetic_plan()],
        solve="160",
        decide=[decision("final", move="verify")],
        wrapups=[{}],
    )
    async with client_for(app) as client:
        await start(client, body(problem=SHIRT))
    agent = agent_of(app)
    original = agent.execute
    mutations = []

    async def corrupt_finish(run):
        async with aclosing(original(run)) as source:
            async for signal in source:
                if isinstance(signal, Finish) and signal.completed:
                    mutations.append(
                        {
                            "original": signal.result,
                            "mutated": {**signal.result, "outcome": None},
                        }
                    )
                    yield replace(signal, result=mutations[-1]["mutated"])
                else:
                    yield signal

    monkeypatch.setattr(agent, "execute", corrupt_finish)
    async with client_for(app) as client:
        events = await send(client, {"type": "number", "value": "160"})
    checkpoint = app.state.container.tasks.tasks.load(
        agent.owner, agent.id, agent.definition
    )
    save(
        "first-completion-missing-outcome",
        sse=events,
        checkpoint=checkpoint,
        mutations=mutations,
    )
    assert not Ledger.model_validate(checkpoint["ledger"]).completed, (
        "First completion with no learning outcome was committed"
    )
    assert all(name != "turn_completed" for name, _ in events)


@pytest.mark.asyncio
async def test_event_replay_after_restart_does_not_reexecute_or_regrade(settings):
    app, _, _ = gateway(
        settings,
        plans=[arithmetic_plan()],
        solve="160",
        decide=[decision("p1"), decision("p2")],
    )
    async with client_for(app) as client:
        await start(client, body(problem=SHIRT))
        original = await send(
            client, {"type": "number", "value": "-1"}, event_id="answer-id"
        )
    agent = agent_of(app)
    before = agent.snapshot()
    restarted, model, _ = gateway(settings)
    async with client_for(restarted) as client:
        replay = await send(
            client, {"type": "number", "value": "-1"}, event_id="answer-id"
        )
        conflict = await send(
            client, {"type": "number", "value": "5"}, event_id="answer-id"
        )
    recovered = agent_of(restarted)
    save(
        "restart-idempotency",
        original=original,
        replay=replay,
        conflict=conflict,
        checkpoint=recovered.snapshot(),
        new_model_requests=len(model.requests),
    )
    assert completed(original) == completed(replay)
    assert blocks(original) == blocks(replay)
    assert recovered.snapshot() == before
    assert recovered.ledger.verified_wrong_attempts == 1
    assert len(model.requests) == 0
    assert conflict[-1][1]["code"] == "event_conflict"


class Note(BaseModel):
    text: str


WRITE = Skill(
    name="audit.write",
    tier=Tier.light,
    instructions="Return a note",
    output=Note,
    build_messages=lambda x: [ChatMessage.user(x)],
    max_tokens=16,
)
DENIED = replace(WRITE, name="audit.denied")


class BoundaryAgent:
    definition = AgentDefinition(
        "audit",
        "1",
        skills=("audit.write",),
        budget=BudgetLimits(model_calls=1),
        run_seconds=2,
    )

    def __init__(self, harness):
        self.harness, self.value, self.exposures = harness, 0, 0
        self.blocked, self.release = asyncio.Event(), asyncio.Event()

    def snapshot(self):
        return {"value": self.value, "exposures": self.exposures}

    def restore(self, data):
        self.value, self.exposures = data["value"], data["exposures"]

    def verify(self, result, checkpoint, completed):
        return result["value"] == checkpoint["value"]

    async def execute(self, run):
        if run.payload.get("denied"):
            try:
                await self.harness.run(DENIED, "secret")
            except CapabilityDenied:
                pass
            yield Finish({"value": 0}, self.snapshot())
            return
        self.exposures += 1
        yield Reserve(self.snapshot())
        await self.harness.run(WRITE, "one")
        self.value += 1
        yield Emit({"shown": self.value}, durable=True)
        self.blocked.set()
        await self.release.wait()
        yield Finish({"value": self.value}, self.snapshot())


def boundary(tmp_path):
    model = ScriptedModel(['{"text":"first"}', '{"text":"second"}'])
    harness = Harness(ModelRouter({Tier.light: [model]}), ToolRegistry())
    manager = TaskManager(tmp_path / "tasks.sqlite")
    agent = BoundaryAgent(harness)
    live = manager.create("audit-owner", "audit-task", agent)
    return manager, agent, live, model


async def collect(manager, live, payload):
    async with aclosing(manager.run(live, "same-event", payload)) as source:
        return [event.record() async for event in source]


@pytest.mark.asyncio
async def test_cancel_reserves_only_exposure_and_budget_survives_restart(tmp_path):
    manager, agent, live, model = boundary(tmp_path)
    running = asyncio.create_task(collect(manager, live, {}))
    await asyncio.wait_for(agent.blocked.wait(), 1)
    live.stop.set()
    events = await asyncio.wait_for(running, 1)
    assert agent.snapshot() == {"value": 0, "exposures": 1}
    store = TaskStore(manager.tasks.path)
    recovered = store.load("audit-owner", "audit-task", agent.definition)
    store.recover("audit-owner", "audit-task")
    manager2 = TaskManager(manager.tasks.path)
    next_agent = BoundaryAgent(agent.harness)
    next_agent.restore(recovered)
    next_live = manager2.adopt("audit-owner", "audit-task", next_agent)
    next_agent.release.set()
    with pytest.raises(BudgetExceeded):
        await collect(manager2, next_live, {})
    with sqlite3.connect(manager.tasks.path) as db:
        budget = db.execute(
            "SELECT model_calls,tool_calls,output_tokens FROM task_budgets"
        ).fetchall()
    save(
        "cancel-restart-budget",
        events=events,
        saved=recovered,
        after_retry=next_agent.snapshot(),
        budget=budget,
        model_requests=len(model.requests),
    )
    assert next_agent.value == 0 and next_agent.exposures == 2
    assert budget == [(1, 0, 16)]
    assert len(model.requests) == 1


@pytest.mark.asyncio
async def test_swallowed_capability_violation_cannot_commit(tmp_path):
    manager, agent, live, model = boundary(tmp_path)
    with pytest.raises(CapabilityDenied):
        await collect(manager, live, {"denied": True})
    assert len(model.requests) == 0
    assert manager.tasks.load(live.owner, live.id, agent.definition)["value"] == 0


def test_stale_run_and_other_owner_cannot_commit(tmp_path):
    manager, agent, live, _ = boundary(tmp_path)
    store = manager.tasks
    first = store.begin(live.owner, live.id, "event", {})
    store.recover(live.owner, live.id)
    successor = store.begin(live.owner, live.id, "event", {})
    with pytest.raises(TaskConflict):
        store.commit(first, {"value": 9}, [], completed=True)
    assert store.load("other-owner", live.id, agent.definition) is None
    store.commit(successor, {"value": 1, "exposures": 0}, [], completed=False)
    assert store.load(live.owner, live.id, agent.definition)["value"] == 1
