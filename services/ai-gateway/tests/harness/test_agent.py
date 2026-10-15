"""A different learning task must reuse execution, not just JSON persistence."""

import asyncio
import json
from contextlib import aclosing
from copy import deepcopy
from dataclasses import replace
from pathlib import Path

import pytest
from pydantic import BaseModel

from aigateway.harness import Harness, Skill, SkillError
from aigateway.harness.agent import AgentRunner, CallSkill, Commit, Output, ResultRejected
from aigateway.harness.definition import (
    AgentDefinition,
    BudgetLimits,
    ContextField,
    ContextPolicy,
    ResultContract,
)
from aigateway.harness.execution import BudgetExceeded, CapabilityDenied, DeadlineExceeded
from aigateway.harness.models import (
    ChatMessage,
    ModelRouter,
    ScriptedModel,
    ScriptedReply,
    Tier,
    ToolCall,
)
from aigateway.harness.tasks import TaskConflict, TaskRuntime
from aigateway.harness.tools import MATH_TOOLS, ToolRegistry


class Selection(BaseModel):
    items: list[str]
    needs_confirmation: bool


class PlanResult(BaseModel):
    items: list[str]
    accepted: bool


SELECT = Skill[dict, Selection](
    name="review.select",
    tier=Tier.light,
    instructions="Select review items.",
    build_messages=lambda data: [ChatMessage.user(json.dumps(data))],
    output=Selection,
    tools=("calc",),
    max_tokens=100,
    max_repairs=0,
)


def verify_plan(result, checkpoint, completed, context):
    constraints = context.context("constraints").value
    return (
        len(result.items) <= constraints["maxItems"]
        and set(result.items) <= set(constraints["dueItems"])
        and result.accepted == completed == checkpoint["accepted"]
    )


DEFINITION = AgentDefinition(
    "review-plan",
    "1",
    goal="Create a feasible review plan and obtain confirmation.",
    skills=("review.select",),
    tools=("calc",),
    context=ContextPolicy(
        context=(ContextField("constraints", "validated-task-input"),),
        memory=(ContextField("history", "committed-task-history"),),
    ),
    result=ResultContract(PlanResult, verify_plan),
)


class ReviewAgent:
    definition = DEFINITION

    def __init__(self):
        self.state = {
            "constraints": {"maxItems": 2, "dueItems": ["q1", "q2"]},
            "history": [],
            "items": [],
            "accepted": False,
        }
        self.runs = 0
        self.observed = None

    def snapshot(self):
        return deepcopy(self.state)

    def restore(self, checkpoint):
        self.state = deepcopy(checkpoint)

    async def execute(self, context):
        self.runs += 1
        self.observed = context
        if context.input.get("accept"):
            self.state["accepted"] = True
        else:
            # The Agent chooses whether to wait based on a validated capability result.
            selection = yield CallSkill(SELECT, context.context("constraints").value)
            self.state["items"] = selection.items
            self.state["accepted"] = not selection.needs_confirmation
            self.state["history"].append({"suggested": selection.items})
            yield Output({"plan": selection.items}, durable=True)
        yield Commit(
            {"items": self.state["items"], "accepted": self.state["accepted"]},
            self.snapshot(),
            completed=self.state["accepted"],
        )


def setup(tmp_path, replies=(), agent=None):
    model = ScriptedModel(list(replies))
    harness = Harness(ModelRouter({Tier.light: [model]}), ToolRegistry(MATH_TOOLS))
    tasks = TaskRuntime(tmp_path / "agent.sqlite3")
    agent = agent or ReviewAgent()
    tasks.create("alice", "review", agent.definition, agent.snapshot())
    return AgentRunner(tasks, harness), agent, model


async def collect(runner, agent, event="e1", payload=None, cancelled=None, owner="alice"):
    return [
        event
        async for event in runner.run(
            agent,
            owner=owner,
            task_id="review",
            event_id=event,
            payload=payload or {},
            cancelled=cancelled or asyncio.Event(),
        )
    ]


async def test_different_agent_uses_skill_tools_wait_restore_verify_and_replay(tmp_path):
    runner, agent, model = setup(
        tmp_path,
        [
            ScriptedReply(tool_calls=[ToolCall("c1", "calc", '{"expression":"1+1"}')]),
            '{"items":["q1","q2"],"needs_confirmation":true}',
        ],
    )
    events = await collect(runner, agent)
    assert events[-1].kind == "waiting"
    assert any(e.kind == "activity" and e.payload["operation"] == "tool" for e in events)
    assert len(model.requests) == 2
    replay_opening = await collect(runner, agent)
    assert replay_opening == [e for e in events if e.kind != "activity"]
    assert agent.runs == 1 and len(model.requests) == 2
    assert agent.observed.memory("history").value == []  # no uncommitted memory
    # Restart both storage and Agent object; confirmation does not call any model.
    restarted = AgentRunner(TaskRuntime(runner.tasks.path), runner.harness)
    fresh = ReviewAgent()
    events = await collect(restarted, fresh, "confirm", {"accept": True})
    assert events[-1].kind == "completed"
    assert events[-1].payload["items"] == ["q1", "q2"]
    assert fresh.observed.memory("history").value == [{"suggested": ["q1", "q2"]}]
    replay = await collect(restarted, fresh, "confirm", {"accept": True})
    assert events == replay and fresh.runs == 1 and len(model.requests) == 2
    with pytest.raises(TaskConflict, match="different input"):
        await collect(restarted, fresh, "confirm", {"accept": False})


async def test_strategy_can_complete_directly_without_fixed_confirmation_phase(tmp_path):
    runner, agent, _ = setup(tmp_path, ['{"items":["q2"],"needs_confirmation":false}'])
    assert (await collect(runner, agent))[-1].kind == "completed"


async def test_context_scope_provenance_and_defensive_copies(tmp_path):
    runner, agent, _ = setup(tmp_path, ['{"items":["q1"],"needs_confirmation":true}'])
    await collect(runner, agent, payload={"owner": "bob", "extra": [1]})
    view = agent.observed
    assert view.owner == "alice" and view.agent_id == "review-plan"
    assert view.context("constraints").source == "validated-task-input"
    assert view.memory("history").source == "committed-task-history"
    view.context("constraints").value["dueItems"].append("forged")
    view.input["extra"].append(2)
    assert view.context("constraints").value["dueItems"] == ["q1", "q2"]
    assert view.input["extra"] == [1]
    with pytest.raises(KeyError):
        view.memory("other-student")
    with pytest.raises(ValueError, match="does not exist"):
        await collect(runner, agent, owner="bob")


async def test_verifier_rejects_well_formed_but_invented_plan_before_commit(tmp_path):
    runner, agent, _ = setup(tmp_path, ['{"items":["invented"],"needs_confirmation":false}'])
    before = agent.snapshot()
    with pytest.raises(ResultRejected):
        await collect(runner, agent)
    assert agent.snapshot() == before
    assert runner.tasks.load("alice", "review", agent.definition) == before


async def test_undeclared_skill_is_rejected_before_model_and_cannot_be_swallowed(tmp_path):
    agent = ReviewAgent()
    agent.definition = replace(DEFINITION, skills=())
    runner, agent, model = setup(tmp_path, agent=agent)
    with pytest.raises(CapabilityDenied, match="skill not allowed"):
        await collect(runner, agent)
    assert model.requests == [] and not agent.state["history"]


async def test_registered_tool_cannot_exceed_agent_permission(tmp_path):
    agent = ReviewAgent()
    agent.definition = replace(DEFINITION, tools=())
    runner, agent, model = setup(
        tmp_path, [ScriptedReply(tool_calls=[ToolCall("c", "calc", '{"expression":"1+1"}')])], agent
    )
    with pytest.raises(CapabilityDenied, match="tool not allowed"):
        await collect(runner, agent)
    assert model.requests[0].tools == []  # not even offered
    assert not agent.state["history"]


@pytest.mark.parametrize(
    "limits",
    [
        BudgetLimits(model_calls=1),
        BudgetLimits(tool_calls=0),
        BudgetLimits(output_tokens=99),
    ],
)
async def test_cumulative_budget_enforced_inside_execution(tmp_path, limits):
    agent = ReviewAgent()
    agent.definition = replace(DEFINITION, budget=limits)
    runner, agent, _ = setup(
        tmp_path,
        [
            ScriptedReply(tool_calls=[ToolCall("c", "calc", '{"expression":"1+1"}')]),
            '{"items":["q1"],"needs_confirmation":false}',
        ],
        agent,
    )
    with pytest.raises(BudgetExceeded):
        await collect(runner, agent)
    assert not agent.state["history"]


async def test_budget_survives_cancel_retry_and_storage_restart(tmp_path):
    agent = ReviewAgent()
    agent.definition = replace(DEFINITION, budget=BudgetLimits(model_calls=1))
    runner, agent, model = setup(tmp_path, ['{"items":["q1"],"needs_confirmation":true}'], agent)
    async with aclosing(
        runner.run(
            agent,
            owner="alice",
            task_id="review",
            event_id="e",
            payload={},
            cancelled=asyncio.Event(),
        )
    ) as stream:
        while (await anext(stream)).kind != "output":
            pass
    assert not agent.state["history"]
    restarted = AgentRunner(TaskRuntime(runner.tasks.path), runner.harness)
    with pytest.raises(BudgetExceeded):
        await collect(restarted, agent, "e")
    assert len(model.requests) == 1


class SlowAgent(ReviewAgent):
    async def execute(self, context):
        yield Output({"delta": "first"})
        self.state["history"].append({"uncommitted": True})
        await asyncio.Event().wait()
        yield Commit({"items": [], "accepted": False}, self.snapshot())


async def test_incremental_output_before_finish_and_cancel_restores_memory(tmp_path):
    runner, agent, _ = setup(tmp_path, agent=SlowAgent())
    cancelled = asyncio.Event()
    async with aclosing(
        runner.run(
            agent, owner="alice", task_id="review", event_id="e", payload={}, cancelled=cancelled
        )
    ) as stream:
        first = await asyncio.wait_for(anext(stream), 1)
        assert first.payload == {"delta": "first"}
        assert agent.state["history"] == []  # output delivery has backpressure
        waiting = asyncio.create_task(anext(stream, None))
        await asyncio.sleep(0)
        cancelled.set()
        assert await asyncio.wait_for(waiting, 1) is None
    assert agent.state["history"] == []


async def test_deadline_cancels_hung_agent_and_restores_state(tmp_path):
    agent = SlowAgent()
    agent.definition = replace(DEFINITION, budget=BudgetLimits(run_seconds=0.02))
    runner, agent, _ = setup(tmp_path, agent=agent)
    with pytest.raises(DeadlineExceeded, match="deadline"):
        await collect(runner, agent)
    assert agent.state["history"] == []


class DegradingAgent(ReviewAgent):
    """Asks a Skill; when the task budget refuses, it chooses a fixed plan itself."""

    async def execute(self, context):
        try:
            selection = yield CallSkill(SELECT, context.context("constraints").value)
            items = selection.items
        except BudgetExceeded:
            items = ["q1"]
            yield Output({"degraded": True}, durable=True)
        self.state["items"] = items
        yield Commit({"items": items, "accepted": False}, self.snapshot())


async def test_exhausted_budget_refuses_the_call_but_the_run_and_later_runs_continue(tmp_path):
    agent = DegradingAgent()
    agent.definition = replace(DEFINITION, budget=BudgetLimits(model_calls=1))
    runner, agent, model = setup(tmp_path, ['{"items":["q2"],"needs_confirmation":true}'], agent)
    first = await collect(runner, agent, "e1")
    assert first[-1].kind == "waiting" and first[-1].payload["items"] == ["q2"]
    # The budget is spent. Later runs are not poisoned: the Agent degrades and still commits.
    for event in ("e2", "e3"):
        events = await collect(runner, agent, event)
        assert events[-1].kind == "waiting" and events[-1].payload["items"] == ["q1"]
        assert any(e.payload.get("degraded") for e in events if e.kind == "output")
    assert len(model.requests) == 1


class DirectCaller(ReviewAgent):
    """Calls the Harness itself and swallows whatever it raises."""

    harness = None

    async def execute(self, context):
        try:
            await self.harness.run(SELECT, {})
        except BudgetExceeded:
            pass  # recoverable: the type must reach the Agent unwrapped
        except Exception:
            self.state["history"].append({"swallowed": True})
        yield Commit({"items": [], "accepted": False}, self.snapshot())


async def test_refused_budget_reaches_a_direct_harness_call_unwrapped(tmp_path):
    agent = DirectCaller()
    agent.definition = replace(DEFINITION, budget=BudgetLimits(model_calls=0))
    runner, agent, model = setup(tmp_path, agent=agent)
    agent.harness = runner.harness
    assert (await collect(runner, agent))[-1].kind == "waiting"
    assert model.requests == [] and not agent.state["history"]


async def test_fatal_policy_error_cannot_be_swallowed_by_catching_it_inside_the_agent(tmp_path):
    agent = DirectCaller()
    agent.definition = replace(DEFINITION, skills=())
    runner, agent, _ = setup(tmp_path, agent=agent)
    agent.harness = runner.harness
    with pytest.raises(CapabilityDenied):
        await collect(runner, agent)


async def test_agent_can_replan_after_capability_failure(tmp_path):
    class RecoveryAgent(ReviewAgent):
        async def execute(self, context):
            try:
                yield CallSkill(SELECT, {})
            except SkillError:
                yield Output({"need": "ask student to retry"}, durable=True)
            yield Commit({"items": [], "accepted": False}, self.snapshot())

    runner, agent, _ = setup(tmp_path, ["malformed"], RecoveryAgent())
    events = await collect(runner, agent)
    assert events[-1].kind == "waiting"
    assert any(e.payload.get("need") == "ask student to retry" for e in events)


def test_runtime_has_no_domain_dependencies():
    import ast

    import aigateway.harness

    root = Path(aigateway.harness.__file__).parent
    for file in root.rglob("*.py"):
        for node in ast.walk(ast.parse(file.read_text())):
            if isinstance(node, ast.ImportFrom):
                assert not any(
                    part in ("tutor", "protocol", "education")
                    for part in (node.module or "").split(".")
                ), file
    assert "中国初中生" not in SELECT.system_prompt()


async def test_crashed_run_recovers_with_generic_entry_and_invalidates_old_worker(tmp_path):
    runner, agent, _ = setup(tmp_path, ['{"items":["q1"],"needs_confirmation":true}'])
    old = runner.tasks.begin("alice", "review", "e1", {})
    # A new process uses the same recovery mechanism as the tutoring adapter.
    restarted = AgentRunner(TaskRuntime(runner.tasks.path), runner.harness)
    assert restarted.recover("bob", "review", agent.definition) is None
    assert restarted.recover("alice", "review", agent.definition) == agent.snapshot()
    assert (await collect(restarted, ReviewAgent()))[-1].kind == "waiting"
    with pytest.raises(TaskConflict, match="stale"):
        runner.tasks.commit(old, {}, [], completed=True)


async def test_failed_persist_does_not_emit_completion_and_can_retry(tmp_path, monkeypatch):
    runner, agent, model = setup(
        tmp_path,
        [
            '{"items":["q1"],"needs_confirmation":false}',
            '{"items":["q1"],"needs_confirmation":false}',
        ],
    )
    commit = runner.tasks.commit

    def failed(*args, **kwargs):
        raise OSError("simulated disk failure")

    monkeypatch.setattr(runner.tasks, "commit", failed)
    events = []
    with pytest.raises(OSError):
        async for event in runner.run(
            agent,
            owner="alice",
            task_id="review",
            event_id="e1",
            payload={},
            cancelled=asyncio.Event(),
        ):
            events.append(event)
    assert all(e.kind != "completed" for e in events)
    assert agent.state["history"] == []
    monkeypatch.setattr(runner.tasks, "commit", commit)
    assert (await collect(runner, agent))[-1].kind == "completed"
    assert len(model.requests) == 2


async def test_non_tutor_codec_streams_through_same_runner_before_model_finishes(tmp_path):
    from aigateway.harness.blocks import BlockText
    from aigateway.harness.guards import GuardContext
    from aigateway.harness.models.base import TextDelta

    release = asyncio.Event()
    finished = False

    class NotesModel:
        name = "notes:test"

        async def stream(self, request):
            nonlocal finished
            yield TextDelta('<block type="note">One. ')
            await release.wait()
            yield TextDelta("Two.</block>")
            finished = True

    class NotesCodec:
        streamable_types = frozenset({"note"})

        def build(self, opened, body):
            return {"body": body}

        def with_text(self, block, text):
            return {"body": text}

    notes = Skill[str, BaseModel](
        name="review.notes",
        tier=Tier.light,
        instructions="Explain this plan.",
        build_messages=lambda text: [ChatMessage.user(text)],
    )
    harness = Harness(ModelRouter({Tier.light: [NotesModel()]}), ToolRegistry())

    class NotesAgent(ReviewAgent):
        definition = replace(DEFINITION, skills=("review.notes",), tools=())

        async def execute(self, context):
            async for event in harness.stream_blocks(
                notes, "plan", id_prefix="notes", guard_context=GuardContext(), codec=NotesCodec()
            ):
                if isinstance(event, BlockText):
                    yield Output({"delta": event.text})
            yield Commit({"items": [], "accepted": False}, self.snapshot())

    tasks = TaskRuntime(tmp_path / "notes.sqlite3")
    agent = NotesAgent()
    tasks.create("alice", "review", agent.definition, agent.snapshot())
    runner = AgentRunner(tasks, harness)
    async with aclosing(
        runner.run(
            agent,
            owner="alice",
            task_id="review",
            event_id="e1",
            payload={},
            cancelled=asyncio.Event(),
        )
    ) as stream:
        while (event := await asyncio.wait_for(anext(stream), 1)).kind != "output":
            pass
        assert event.payload["delta"] == "One." and not finished
        release.set()
        remaining = [e async for e in stream]
    assert finished and remaining[-1].kind == "waiting"
    assert any(e.payload.get("delta") == " Two." for e in remaining)
