import asyncio
import sqlite3
from copy import deepcopy
from dataclasses import replace

import pytest
from pydantic import BaseModel

from aigateway.harness import Harness
from aigateway.harness.agent import AgentRunner, Commit, Output, ResultRejected
from aigateway.harness.definition import (
    AgentDefinition,
    ContextField,
    ContextPolicy,
    ResultContract,
)
from aigateway.harness.memory import MEMORY_CAPACITY, MEMORY_TTL_S, MemoryWrite
from aigateway.harness.models import ModelRouter
from aigateway.harness.tasks import TaskConflict, TaskRuntime
from aigateway.harness.tools import ToolRegistry


class Result(BaseModel):
    accepted: bool


def project(result, checkpoint, completed, context):
    return (MemoryWrite("review.fact", "confirmation", {"accepted": result.accepted}),)


DEFINITION = AgentDefinition(
    "review",
    "1",
    goal="Verify a review result.",
    context=ContextPolicy(memory=(ContextField("shared", "verified-results", shared=True),)),
    result=ResultContract(Result, lambda r, s, done, ctx: r.accepted == s["accepted"], project),
    memory_writes=("review.fact",),
)


class Agent:
    definition = DEFINITION

    def __init__(self, snapshot=None):
        self.state = snapshot or {"accepted": False, "shared": []}
        self.read = None

    def restore(self, state):
        self.state = deepcopy(state)

    def snapshot(self):
        return deepcopy(self.state)

    async def execute(self, context):
        self.read = context.memory("shared").value
        yield Output({"text": "checking"})
        self.state["accepted"] = True
        yield Commit({"accepted": True}, self.snapshot(), True)


async def run(tasks, agent, task="task", event="done", owner="a"):
    runner = AgentRunner(tasks, Harness(ModelRouter({}), ToolRegistry([])))
    return [
        e
        async for e in runner.run(
            agent, owner=owner, task_id=task, event_id=event, payload={}, cancelled=asyncio.Event()
        )
    ]


async def test_fact_is_atomic_deduplicated_isolated_and_reusable_by_different_agent(tmp_path):
    tasks = TaskRuntime(tmp_path / "tasks.db")
    agent = Agent()
    tasks.create("a", "task", agent.definition, agent.snapshot())
    first = await run(tasks, agent)
    assert first[-1].kind == "completed"
    facts = tasks.read_memory("a", "review.fact")
    assert len(facts) == 1
    assert facts[0]["source"] == {
        "agent": "review",
        "version": "1",
        "task": "task",
        "event": "done",
    }
    assert facts[0]["expiresAt"] - facts[0]["createdAt"] == MEMORY_TTL_S
    assert not tasks.read_memory("b", "review.fact")
    assert not tasks.read_memory("a", "other.fact")
    assert await run(tasks, agent) == [first[-1]]
    assert tasks.read_memory("a", "review.fact") == facts
    restarted = TaskRuntime(tasks.path)
    different = Agent({"accepted": False, "shared": facts})
    different.definition = replace(DEFINITION, id="another-task", version="2")
    restarted.create("a", "other", different.definition, different.snapshot())
    await run(restarted, different, task="other")
    assert different.read == facts
    facts[0]["value"]["accepted"] = False
    assert restarted.read_memory("a", "review.fact")[-1]["value"]["accepted"]


async def test_rejected_result_and_undeclared_namespace_cannot_write(tmp_path):
    tasks = TaskRuntime(tmp_path / "tasks.db")
    for index, definition in enumerate(
        [
            replace(DEFINITION, result=ResultContract(Result, lambda *args: False, project)),
            replace(DEFINITION, memory_writes=()),
        ]
    ):
        agent = Agent()
        agent.definition = definition
        tasks.create("a", str(index), definition, agent.snapshot())
        with pytest.raises(ResultRejected):
            await run(tasks, agent, task=str(index))
        assert not tasks.read_memory("a", "review.fact")
        assert not tasks.load("a", str(index), definition)["accepted"]


async def test_database_failure_rolls_back_result_checkpoint_and_memory(tmp_path):
    tasks = TaskRuntime(tmp_path / "tasks.db")
    agent = Agent()
    tasks.create("a", "task", agent.definition, agent.snapshot())
    with sqlite3.connect(tasks.path) as db:
        db.execute(
            "CREATE TRIGGER fail_memory BEFORE INSERT ON memory_facts "
            "BEGIN SELECT RAISE(ABORT, 'simulated storage failure'); END"
        )
    with pytest.raises(sqlite3.IntegrityError):
        await run(tasks, agent)
    assert not tasks.load("a", "task", agent.definition)["accepted"]
    assert not tasks.read_memory("a", "review.fact")
    with sqlite3.connect(tasks.path) as db:
        assert db.execute("SELECT state FROM runs").fetchone()[0] == "interrupted"


async def test_cancel_before_commit_has_no_fact(tmp_path):
    tasks = TaskRuntime(tmp_path / "tasks.db")
    agent = Agent()
    tasks.create("a", "task", agent.definition, agent.snapshot())
    runner = AgentRunner(tasks, Harness(ModelRouter({}), ToolRegistry([])))
    stream = runner.run(
        agent, owner="a", task_id="task", event_id="e", payload={}, cancelled=asyncio.Event()
    )
    assert (await anext(stream)).kind == "output"
    await stream.aclose()
    assert not tasks.read_memory("a", "review.fact")


async def test_forget_blocks_old_checkpoint_reads_and_late_writes(tmp_path):
    tasks = TaskRuntime(tmp_path / "tasks.db")
    first = Agent()
    tasks.create("a", "task", first.definition, first.snapshot())
    await run(tasks, first)
    facts = tasks.read_memory("a", "review.fact")
    second = Agent({"accepted": False, "shared": facts})
    tasks.create("a", "other", second.definition, second.snapshot())
    tasks.forget_memory("a")
    await run(tasks, second, task="other")
    assert second.read == []
    assert not tasks.read_memory("a", "review.fact")
    tasks.forget_memory("a")
    assert not tasks.memory_enabled("a")


async def test_memory_capacity_and_expiry(tmp_path, monkeypatch):
    tasks = TaskRuntime(tmp_path / "tasks.db")
    for i in range(MEMORY_CAPACITY + 3):
        tasks.create("a", str(i), DEFINITION, {})
        token = tasks.begin("a", str(i), "e", {})
        tasks.commit(
            token, {}, [], completed=True, memory=(MemoryWrite("review.fact", "k", {"i": i}),)
        )
    facts = tasks.read_memory("a", "review.fact", limit=MEMORY_CAPACITY)
    assert len(facts) == MEMORY_CAPACITY and facts[-1]["value"]["i"] == 3
    monkeypatch.setattr("aigateway.harness.tasks.time.time", lambda: facts[0]["expiresAt"] + 1)
    assert not tasks.read_memory("a", "review.fact")


async def test_expired_frozen_view_is_hidden_and_forget_redacts_persisted_view(
    tmp_path, monkeypatch
):
    tasks = TaskRuntime(tmp_path / "tasks.db")
    agent = Agent()
    tasks.create("a", "task", agent.definition, agent.snapshot())
    await run(tasks, agent)
    facts = tasks.read_memory("a", "review.fact")
    snapshot = {"accepted": False, "shared": facts}
    tasks.create("a", "next", DEFINITION, snapshot)
    assert tasks.load("a", "next", DEFINITION)["shared"]
    monkeypatch.setattr("aigateway.harness.tasks.time.time", lambda: facts[0]["expiresAt"] + 1)
    assert tasks.load("a", "next", DEFINITION)["shared"] == []
    tasks.forget_memory("a")
    with sqlite3.connect(tasks.path) as db:
        import json

        saved = json.loads(
            db.execute("SELECT checkpoint FROM tasks WHERE task_id='next'").fetchone()[0]
        )
        assert saved["shared"] == []


def counts(path, task):
    with sqlite3.connect(path) as db:
        return tuple(
            db.execute(f"SELECT COUNT(*) FROM {table} WHERE task_id=?", (task,)).fetchone()[0]
            for table in ("tasks", "runs", "task_budgets")
        )


def record_activity(tasks, owner, task, event="e"):
    tasks.create(owner, task, DEFINITION, {"accepted": False, "shared": []})
    token = tasks.begin(owner, task, event, {})
    assert tasks.reserve_budget(token, DEFINITION.budget, model_calls=1)
    tasks.commit(token, {"accepted": True}, [], completed=True)


async def test_purge_deletes_idle_tasks_with_runs_budgets_and_expired_facts_only(
    tmp_path, monkeypatch
):
    now = [1_000_000.0]
    monkeypatch.setattr("aigateway.harness.tasks.time.time", lambda: now[0])
    tasks = TaskRuntime(tmp_path / "tasks.db", retention_days=30)
    record_activity(tasks, "a", "old")
    with sqlite3.connect(tasks.path) as db:
        db.execute(
            "INSERT INTO memory_facts VALUES('a','n','old','k','{}','x','1','e',?,?)",
            (now[0], now[0] + MEMORY_TTL_S),
        )
    now[0] += 20 * 86400
    record_activity(tasks, "a", "recent")
    assert tasks.purge() == []  # nothing is past 30 days yet
    now[0] += 11 * 86400  # "old" is idle for 31 days, "recent" for 11
    assert tasks.purge() == [("a", "old")]
    assert counts(tasks.path, "old") == (0, 0, 0)
    assert counts(tasks.path, "recent") == (1, 1, 1)
    assert tasks.load("a", "old", DEFINITION) is None
    with sqlite3.connect(tasks.path) as db:
        assert db.execute("SELECT COUNT(*) FROM memory_facts").fetchone()[0] == 0  # TTL passed
    assert tasks.purge() == []


async def test_erase_deletes_only_that_owners_records_and_stops_an_inflight_run(tmp_path):
    tasks = TaskRuntime(tmp_path / "tasks.db")
    record_activity(tasks, "a", "t1")
    record_activity(tasks, "a", "t2")
    record_activity(tasks, "b", "t1")
    inflight = tasks.begin("a", "t2", "next", {})
    tasks.create("a", "t3", DEFINITION, {"accepted": False, "shared": []})
    with sqlite3.connect(tasks.path) as db:
        db.execute(
            "INSERT INTO memory_facts VALUES('a','n','t1','k','{}','x','1','e',1,9999999999)"
        )
    assert sorted(tasks.erase("a")) == ["t1", "t2", "t3"]
    assert counts(tasks.path, "t1") == (1, 1, 1)  # owner b keeps its own t1
    with sqlite3.connect(tasks.path) as db:
        assert db.execute("SELECT COUNT(*) FROM tasks WHERE owner='a'").fetchone()[0] == 0
        assert db.execute("SELECT COUNT(*) FROM runs WHERE owner='a'").fetchone()[0] == 0
        assert db.execute("SELECT COUNT(*) FROM memory_facts WHERE owner='a'").fetchone()[0] == 0
    assert not tasks.memory_enabled("a") and tasks.memory_enabled("b")
    assert tasks.load("a", "t2", DEFINITION) is None
    with pytest.raises(TaskConflict):  # the run that was in flight can no longer publish anything
        tasks.commit(inflight, {"accepted": True}, [], completed=True)
    assert tasks.erase("a") == []  # idempotent
