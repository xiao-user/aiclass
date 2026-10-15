"""Every Agent service gets the same live-task lifecycle; none of it knows about tutoring."""

import asyncio
import sqlite3
from copy import deepcopy

from pydantic import BaseModel

from aigateway.harness import Harness
from aigateway.harness.agent import Commit
from aigateway.harness.definition import AgentDefinition, ResultContract
from aigateway.harness.manager import TaskManager
from aigateway.harness.models import ModelRouter
from aigateway.harness.tools import ToolRegistry


class Total(BaseModel):
    total: int


DEFINITION = AgentDefinition(
    "counter",
    "1",
    goal="Add numbers until the target is reached.",
    result=ResultContract(
        Total, lambda result, checkpoint, done, ctx: result.total == checkpoint["total"]
    ),
)


class CounterAgent:
    definition = DEFINITION

    def __init__(self):
        self.state = {"total": 0}
        self.started = asyncio.Event()
        self.saw_cancel = None

    def snapshot(self):
        return deepcopy(self.state)

    def restore(self, checkpoint):
        self.state = deepcopy(checkpoint)

    async def execute(self, ctx):
        self.saw_cancel = ctx.cancelled
        self.state["total"] += ctx.input["add"]
        self.started.set()
        if ctx.input.get("hang"):
            await asyncio.Event().wait()
        yield Commit({"total": self.state["total"]}, self.snapshot(), self.state["total"] >= 3)


def manager(tmp_path, **options):
    return TaskManager(Harness(ModelRouter({}), ToolRegistry([])), tmp_path / "tasks.db", **options)


async def run(tasks, live, event, **payload):
    return [e async for e in tasks.run(live, event, payload)]


async def test_events_run_in_order_and_a_restarted_process_resumes_from_the_checkpoint(tmp_path):
    tasks = manager(tmp_path)
    live = tasks.create("alice", "t", CounterAgent())
    assert tasks.get("alice", "t") is live and tasks.get("bob", "t") is None
    assert (await run(tasks, live, "a", add=1))[-1].kind == "waiting"
    done = await run(tasks, live, "b", add=2)
    assert done[-1].kind == "completed" and done[-1].payload == {"total": 3}

    restarted = manager(tmp_path)
    assert restarted.get("alice", "t") is None  # nothing is live in the new process
    assert restarted.recover("bob", "t", DEFINITION) is None
    assert restarted.recover("alice", "t", DEFINITION) == {"total": 3}
    agent = CounterAgent()
    resumed = restarted.adopt("alice", "t", agent)
    assert await run(restarted, resumed, "b", add=2) == done  # committed events replay
    assert agent.state == {"total": 0}  # without running the agent again


async def test_one_run_at_a_time_per_task(tmp_path):
    live = manager(tmp_path).create("alice", "t", CounterAgent())
    assert await live.acquire()
    assert not await live.acquire(wait_s=0.01)
    live.release()
    assert await live.acquire(wait_s=0.01)


async def test_cancel_stops_the_run_and_the_next_run_starts_clean(tmp_path):
    tasks = manager(tmp_path)
    agent = CounterAgent()
    live = tasks.create("alice", "t", agent)
    running = asyncio.create_task(run(tasks, live, "slow", add=5, hang=True))
    await asyncio.wait_for(agent.started.wait(), 1)
    tasks.cancel("alice", "t")
    assert await asyncio.wait_for(running, 1) == []
    assert agent.state == {"total": 0}  # nothing the interrupted run did is kept
    assert tasks.tasks.load("alice", "t", DEFINITION) == {"total": 0}
    assert (await run(tasks, live, "next", add=1))[-1].payload == {"total": 1}
    assert agent.saw_cancel is False  # the stop flag was cleared for the new run


def rows(path, owner):
    with sqlite3.connect(path) as db:
        return [
            db.execute(f"SELECT COUNT(*) FROM {table} WHERE owner=?", (owner,)).fetchone()[0]
            for table in ("tasks", "runs")
        ]


async def test_erase_stops_live_runs_and_deletes_only_that_owners_tasks(tmp_path):
    tasks = manager(tmp_path)
    agent = CounterAgent()
    mine = tasks.create("alice", "t", agent)
    other = tasks.create("bob", "t", CounterAgent())
    await run(tasks, other, "a", add=1)
    running = asyncio.create_task(run(tasks, mine, "slow", add=1, hang=True))
    await asyncio.wait_for(agent.started.wait(), 1)
    assert tasks.erase("alice") == ["t"]
    assert await asyncio.wait_for(running, 1) == []
    assert tasks.get("alice", "t") is None and tasks.get("bob", "t") is other
    assert rows(tasks.tasks.path, "alice") == [0, 0] and rows(tasks.tasks.path, "bob") == [1, 1]
    assert tasks.recover("alice", "t", DEFINITION) is None


async def test_retention_purges_idle_tasks_once_an_hour_and_tells_the_services(
    tmp_path, monkeypatch
):
    wall, mono = [1_000_000.0], [100.0]
    monkeypatch.setattr("aigateway.harness.tasks.time.time", lambda: wall[0])
    monkeypatch.setattr("aigateway.harness.manager.time.monotonic", lambda: mono[0])
    tasks = manager(tmp_path, retention_days=30)
    purged = []
    tasks.on_purge(purged.append)
    old = tasks.create("alice", "old", CounterAgent())
    await run(tasks, old, "a", add=1)
    wall[0] += 31 * 86400
    tasks.create("alice", "fresh", CounterAgent())
    tasks.maintain(force=True)
    assert purged == [[("alice", "old")]]
    assert tasks.get("alice", "old") is None and tasks.get("alice", "fresh") is not None
    # Within the hour nothing is checked again, even if more tasks went idle.
    wall[0] += 31 * 86400
    mono[0] += 60
    tasks.maintain()
    assert purged == [[("alice", "old")]]
    mono[0] += 3600
    tasks.maintain()
    assert purged[-1] == [("alice", "fresh")]


async def test_live_tasks_idle_past_the_ttl_are_dropped_but_stay_recoverable(tmp_path, monkeypatch):
    mono = [100.0]
    monkeypatch.setattr("aigateway.harness.manager.time.monotonic", lambda: mono[0])
    tasks = manager(tmp_path, ttl_s=60)
    live = tasks.create("alice", "t", CounterAgent())
    await run(tasks, live, "a", add=1)
    mono[0] += 30
    assert tasks.get("alice", "t") is live  # touching it keeps it alive
    mono[0] += 61
    assert tasks.get("alice", "t") is None
    assert tasks.recover("alice", "t", DEFINITION) == {"total": 1}


async def test_acquire_without_a_limit_waits_for_the_holder(tmp_path):
    live = manager(tmp_path).create("alice", "t", CounterAgent())
    await live.acquire()
    waiting = asyncio.create_task(live.acquire())
    await asyncio.sleep(0)
    assert not waiting.done()
    live.release()
    assert await asyncio.wait_for(waiting, 1) is True
