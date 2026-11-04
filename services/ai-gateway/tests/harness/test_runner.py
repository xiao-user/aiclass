"""通用运行时：用一个和带练无关的记笔记 Agent 验证 Runner 与 TaskManager 的交付保证。"""

import asyncio
import contextlib
import json
import time
from contextlib import aclosing
from copy import deepcopy
from pathlib import Path

import pytest
from pydantic import BaseModel

from aigateway.harness import Harness, Skill
from aigateway.harness.agent import (
    AgentDefinition,
    BudgetLimits,
    Emit,
    Finish,
    Reserve,
    ResultRejected,
    RunContext,
)
from aigateway.harness.execution import BudgetExceeded, CapabilityDenied, DeadlineExceeded
from aigateway.harness.manager import TaskManager
from aigateway.harness.models import ChatMessage, ModelRouter, ScriptedModel, Tier
from aigateway.harness.tasks import TaskConflict, TaskStore
from aigateway.harness.tools import MATH_TOOLS, ToolRegistry


class Note(BaseModel):
    text: str


WRITE = Skill[str, Note](
    name="notes.write",
    tier=Tier.light,
    instructions="把这句话整理成一条笔记。",
    build_messages=lambda text: [ChatMessage.user(text)],
    output=Note,
)
FORBIDDEN = Skill[str, Note](
    name="notes.secret",
    tier=Tier.light,
    instructions="不该被调用。",
    build_messages=lambda text: [ChatMessage.user(text)],
    output=Note,
)
DEFINITION = AgentDefinition(
    "notes", "1", skills=("notes.write",), budget=BudgetLimits(model_calls=3), run_seconds=2
)


class NoteAgent:
    definition = DEFINITION

    def __init__(self, harness: Harness):
        self.harness = harness
        self.notes: list[str] = []
        self.counter = 0
        self.gate = asyncio.Event()

    def snapshot(self) -> dict:
        return {"notes": list(self.notes), "counter": self.counter}

    def restore(self, checkpoint: dict) -> None:
        self.notes = list(checkpoint["notes"])
        self.counter = checkpoint["counter"]

    def verify(self, result: dict, checkpoint: dict, completed: bool) -> bool:
        return result["notes"] == len(checkpoint["notes"])

    async def execute(self, run: RunContext):
        mode = run.payload.get("mode", "write")
        self.counter += 1
        if mode == "reserve":
            yield Reserve(self.snapshot())
            raise RuntimeError("after reserve")
        if mode == "slow":
            yield Emit({"event": "thinking"})
            await self.gate.wait()
        if mode == "forbidden":
            with contextlib.suppress(CapabilityDenied):  # 吞掉也没用：致命错误记在执行范围上
                await self.harness.run(FORBIDDEN, "x")
            await self.harness.run(WRITE, "still allowed?")
        if mode == "budget":
            for _ in range(5):
                try:
                    note = await self.harness.run(WRITE, run.payload["text"])
                    self.notes.append(note.text)
                except BudgetExceeded:
                    self.notes.append("(没有预算了)")
                    break
        else:
            note = await self.harness.run(WRITE, run.payload["text"])
            self.notes.append(note.text)
        yield Emit({"event": "note", "text": self.notes[-1]}, durable=True)
        yield Emit({"event": "delta"})
        if mode == "fail":
            raise RuntimeError("boom")
        result = {"notes": len(self.notes) + (1 if mode == "lie" else 0)}
        yield Finish(result, self.snapshot(), completed=bool(run.payload.get("finish")))


def make(tmp_path: Path, replies: list[str], *, ttl_s: float = 6 * 3600):
    model = ScriptedModel([json.dumps({"text": r}, ensure_ascii=False) for r in replies])
    harness = Harness(ModelRouter({Tier.light: [model]}), ToolRegistry(MATH_TOOLS))
    manager = TaskManager(tmp_path / "tasks.sqlite3", ttl_s=ttl_s)
    agent = NoteAgent(harness)
    live = manager.create("alice", "t1", agent)
    return manager, live, agent, model


async def collect(manager, live, event_id, payload):
    async with aclosing(manager.run(live, event_id, payload)) as events:
        return [e async for e in events]


async def test_a_run_commits_and_the_same_event_replays_without_running_again(tmp_path):
    manager, live, agent, model = make(tmp_path, ["第一条"])
    events = await collect(manager, live, "e1", {"text": "记一下"})
    assert [e.kind for e in events] == [
        "activity",
        "activity",
        "activity",
        "activity",
        "output",
        "output",
        "waiting",
    ]
    assert events[-1].payload == {"notes": 1}
    replay = await collect(manager, live, "e1", {"text": "记一下"})
    # 重放只有可重放的事件：持久的输出和结果，没有增量和运行活动
    assert [e.kind for e in replay] == ["output", "waiting"]
    assert replay[0].payload == {"event": "note", "text": "第一条"}
    assert len(model.requests) == 1 and agent.notes == ["第一条"]
    with pytest.raises(TaskConflict, match="different input"):
        await collect(manager, live, "e1", {"text": "别的"})


async def test_a_failed_run_rolls_back_and_the_event_can_run_again(tmp_path):
    manager, live, agent, _ = make(tmp_path, ["坏的", "好的"])
    with pytest.raises(RuntimeError, match="boom"):
        await collect(manager, live, "e1", {"text": "x", "mode": "fail"})
    assert agent.snapshot() == {"notes": [], "counter": 0}
    assert manager.tasks.load("alice", "t1", DEFINITION) == {"notes": [], "counter": 0}
    events = await collect(manager, live, "e2", {"text": "y"})
    assert events[-1].payload == {"notes": 1} and agent.notes == ["好的"]


async def test_reserve_moves_the_rollback_point(tmp_path):
    manager, live, agent, _ = make(tmp_path, [])
    with pytest.raises(RuntimeError, match="after reserve"):
        await collect(manager, live, "e1", {"mode": "reserve"})
    # 失败后回到 Reserve 的检查点（counter 已经加过一次），不是运行前
    assert agent.counter == 1
    assert manager.tasks.load("alice", "t1", DEFINITION)["counter"] == 1


async def test_a_result_the_agent_cannot_verify_is_not_committed(tmp_path):
    manager, live, agent, _ = make(tmp_path, ["编的"])
    with pytest.raises(ResultRejected):
        await collect(manager, live, "e1", {"text": "x", "mode": "lie"})
    assert agent.notes == [] and manager.tasks.load("alice", "t1", DEFINITION)["notes"] == []


async def test_stop_interrupts_a_waiting_agent_and_rolls_back(tmp_path):
    manager, live, agent, _ = make(tmp_path, ["不会用到"])
    seen = []

    async def consume():
        async with aclosing(manager.run(live, "e1", {"text": "x", "mode": "slow"})) as events:
            async for event in events:
                seen.append(event)
                if event.kind == "output":
                    manager.cancel("alice", "t1")

    await asyncio.wait_for(consume(), 2)
    assert [e.payload for e in seen] == [{"event": "thinking"}]
    assert agent.snapshot() == {"notes": [], "counter": 0}
    agent.gate.set()
    events = await collect(manager, live, "e1", {"text": "x", "mode": "slow"})  # 同一个事件可以重来
    assert events[-1].kind == "waiting" and agent.notes == ["不会用到"]


async def test_deadline_fails_a_hung_run_and_restores_state(tmp_path):
    manager, live, agent, _ = make(tmp_path, [])
    started = time.monotonic()
    with pytest.raises(DeadlineExceeded):
        await collect(manager, live, "e1", {"text": "x", "mode": "slow"})
    assert time.monotonic() - started < 4
    assert agent.snapshot() == {"notes": [], "counter": 0}


async def test_an_undeclared_skill_is_fatal_even_if_the_agent_swallows_it(tmp_path):
    manager, live, agent, model = make(tmp_path, ["不会用到"])
    with pytest.raises(CapabilityDenied):
        await collect(manager, live, "e1", {"text": "x", "mode": "forbidden"})
    assert not model.requests and agent.notes == []


async def test_budget_refuses_one_call_and_survives_retries_and_restarts(tmp_path):
    manager, live, agent, model = make(tmp_path, ["一", "二", "三"])
    events = await collect(manager, live, "e1", {"text": "x", "mode": "budget"})
    assert agent.notes == ["一", "二", "三", "(没有预算了)"] and events[-1].kind == "waiting"
    # 预算按任务累计，换一个进程也不重置
    restarted = TaskManager(tmp_path / "tasks.sqlite3")
    checkpoint = restarted.recover("alice", "t1", DEFINITION)
    other = NoteAgent(agent.harness)
    other.restore(checkpoint)
    live2 = restarted.adopt("alice", "t1", other)
    events = await collect(restarted, live2, "e2", {"text": "y", "mode": "budget"})
    assert other.notes[-1] == "(没有预算了)" and len(model.requests) == 3


async def test_skill_activity_is_forwarded_while_the_agent_runs(tmp_path):
    manager, live, _, _ = make(tmp_path, ["好"])
    events = await collect(manager, live, "e1", {"text": "x"})
    activities = [e.payload for e in events if e.kind == "activity"]
    assert {(a["skill"], a["operation"], a["state"]) for a in activities} >= {
        ("notes.write", "model", "running"),
        ("notes.write", "model", "completed"),
    }
    assert all("x" not in json.dumps(a) for a in activities)  # 不带输入、输出


async def test_the_agent_does_not_run_ahead_of_its_consumer(tmp_path):
    manager, live, agent, _ = make(tmp_path, ["一"])
    async with aclosing(manager.run(live, "e1", {"text": "x"})) as events:
        async for event in events:
            if event.kind == "output":
                break  # 只读到第一个输出就走了（例如学生离开讲题页）
    assert agent.notes == []  # 没提交：回滚
    assert manager.tasks.load("alice", "t1", DEFINITION)["notes"] == []


async def test_a_restarted_process_takes_over_from_the_last_commit(tmp_path):
    manager, live, _agent, _ = make(tmp_path, ["一"])
    await collect(manager, live, "e1", {"text": "x"})
    store = TaskStore(tmp_path / "tasks.sqlite3")
    run = store.begin("alice", "t1", "crashed", {"text": "y"})  # 上一个进程开了头就死了
    restarted = TaskManager(tmp_path / "tasks.sqlite3")
    checkpoint = restarted.recover("alice", "t1", DEFINITION)
    assert checkpoint == {"notes": ["一"], "counter": 1}
    with pytest.raises(TaskConflict, match="stale"):
        store.commit(run, {"notes": [], "counter": 0}, [], completed=False)
    # 不同 Agent 版本的检查点不接管
    assert restarted.recover("alice", "t1", AgentDefinition("notes", "2")) is None


async def test_one_run_at_a_time_per_task(tmp_path):
    _manager, live, _, _ = make(tmp_path, [])
    assert await live.acquire(wait_s=0.1)
    assert not await live.acquire(wait_s=0.05)
    live.release()
    assert await live.acquire(wait_s=0.1)
    live.release()


async def test_erase_stops_live_tasks_and_deletes_only_that_owner(tmp_path):
    manager, live, agent, _ = make(tmp_path, ["一"])
    other = manager.create("bob", "t2", NoteAgent(agent.harness))
    await collect(manager, live, "e1", {"text": "x"})
    assert manager.erase("alice") == ["t1"]
    assert live.stop.is_set() and manager.get("alice", "t1") is None
    assert manager.tasks.load("alice", "t1", DEFINITION) is None
    assert manager.tasks.load("bob", "t2", DEFINITION) is not None and not other.stop.is_set()


async def test_retention_purges_idle_tasks_and_tells_the_services(tmp_path, monkeypatch):
    manager, _live, _, _ = make(tmp_path, [])
    purged = []
    manager.on_purge(purged.extend)
    manager.maintain(force=True)
    assert purged == []
    later = time.time() + 31 * 86400
    monkeypatch.setattr(time, "time", lambda: later)
    manager.maintain()  # 一小时内只做一次
    assert purged == []
    manager.maintain(force=True)
    assert purged == [("alice", "t1")] and manager.get("alice", "t1") is None


async def test_live_tasks_idle_past_the_ttl_are_dropped_but_stay_recoverable(tmp_path):
    manager, _live, _, _ = make(tmp_path, [], ttl_s=0)
    await asyncio.sleep(0.01)
    assert manager.get("alice", "t1") is None
    assert manager.recover("alice", "t1", DEFINITION) == {"notes": [], "counter": 0}


def test_runtime_has_no_domain_dependencies():
    import ast

    root = Path(__file__).parents[2] / "src" / "aigateway" / "harness"
    for path in root.rglob("*.py"):
        tree = ast.parse(path.read_text("utf-8"))
        for node in ast.walk(tree):
            if isinstance(node, ast.ImportFrom) and node.module:
                assert not any(
                    part in node.module.split(".") for part in ("tutor", "education", "protocol")
                ), (path, node.module)


def test_checkpoint_views_are_copies(tmp_path):
    store = TaskStore(tmp_path / "t.sqlite3")
    store.create("a", "t", DEFINITION, {"notes": ["x"], "counter": 0})
    first = store.load("a", "t", DEFINITION)
    first["notes"].append("改了")
    assert store.load("a", "t", DEFINITION) == {"notes": ["x"], "counter": 0}
    assert deepcopy(first) is not first


async def test_optional_transition_verifier_gets_run_start_before_reserve_and_skips_replay(
    tmp_path, monkeypatch
):
    manager, live, agent, _ = make(tmp_path, [])
    observed = []

    async def execute(run):
        agent.counter += 1
        yield Reserve(agent.snapshot())
        agent.counter += 1
        yield Finish({"counter": agent.counter}, agent.snapshot())

    def verify_transition(before, result, after, completed):
        observed.append(deepcopy((before, result, after, completed)))
        return before["counter"] == 0 and result["counter"] == after["counter"] == 2

    monkeypatch.setattr(agent, "execute", execute)
    monkeypatch.setattr(agent, "verify_transition", verify_transition, raising=False)
    first = await collect(manager, live, "transition", {})
    replay = await collect(manager, live, "transition", {})
    assert first[-1].payload == replay[-1].payload == {"counter": 2}
    assert len(observed) == 1 and observed[0][0] == {"notes": [], "counter": 0}


async def test_failed_transition_keeps_the_reserved_rollback_point(tmp_path, monkeypatch):
    manager, live, agent, _ = make(tmp_path, [])

    async def execute(run):
        agent.counter = 1
        yield Reserve(agent.snapshot())
        agent.counter = 2
        yield Finish({"counter": 2}, agent.snapshot())

    def reject(before, result, after, completed):
        assert before["counter"] == 0 and after["counter"] == 2
        return False

    monkeypatch.setattr(agent, "execute", execute)
    monkeypatch.setattr(agent, "verify_transition", reject, raising=False)
    with pytest.raises(ResultRejected):
        await collect(manager, live, "transition", {})
    assert agent.counter == 1
    assert manager.tasks.load("alice", "t1", DEFINITION)["counter"] == 1
