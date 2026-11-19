import pytest

from aigateway.harness.agent import AgentDefinition
from aigateway.harness.tasks import RunToken, TaskConflict, TaskStore

AGENT = AgentDefinition("document-summary", "1")


def test_generic_task_checkpoint_and_replay_survive_restart(tmp_path):
    path = tmp_path / "runtime.sqlite3"
    runtime = TaskStore(path)
    runtime.create("alice", "task", AGENT, {"section": 0})
    run = runtime.begin("alice", "task", "event-1", {"command": "next"})
    assert isinstance(run, RunToken)
    runtime.commit(run, {"section": 1}, [{"text": "section done"}], completed=False)
    restarted = TaskStore(path)
    assert restarted.load("alice", "task", AGENT) == {"section": 1}
    assert restarted.begin("alice", "task", "event-1", {"command": "next"}) == [
        {"text": "section done"}
    ]
    with pytest.raises(TaskConflict, match="different input"):
        restarted.begin("alice", "task", "event-1", {"command": "delete"})


def test_uncommitted_run_recovers_and_old_worker_cannot_commit(tmp_path):
    runtime = TaskStore(tmp_path / "runtime.sqlite3")
    runtime.create("a", "task", AGENT, {"section": 0})
    old = runtime.begin("a", "task", "e", {})
    with pytest.raises(TaskConflict, match="busy"):
        runtime.begin("a", "task", "another", {})
    runtime.recover("a", "task")
    assert runtime.load("a", "task", AGENT) == {"section": 0}
    new = runtime.begin("a", "task", "e", {})
    with pytest.raises(TaskConflict, match="stale"):
        runtime.commit(old, {"section": 99}, [], completed=True)
    runtime.interrupt(old)
    runtime.commit(new, {"section": 1}, [], completed=True)
    runtime.interrupt(new)
    assert runtime.load("a", "task", AGENT) == {"section": 1}


def test_erased_task_cannot_be_revived_by_a_late_commit(tmp_path):
    runtime = TaskStore(tmp_path / "runtime.sqlite3")
    runtime.create("a", "task", AGENT, {"section": 0})
    old = runtime.begin("a", "task", "e", {})
    assert runtime.erase("a") == ["task"]
    with pytest.raises(TaskConflict, match="stale"):
        runtime.commit(old, {"section": 1}, [{"text": "late reply"}], completed=True)
    restarted = TaskStore(runtime.path)
    assert restarted.load("a", "task", AGENT) is None
    with pytest.raises(TaskConflict):
        restarted.begin("a", "task", "e", {})


def test_single_delete_is_scoped_and_blocks_late_commit_and_start_after_restart(tmp_path):
    runtime = TaskStore(tmp_path / "runtime.sqlite3")
    runtime.create("a", "task", AGENT, {"section": 0})
    runtime.create("a", "kept", AGENT, {"section": 7})
    run = runtime.begin("a", "task", "e", {})
    other = AgentDefinition("other", "1")
    assert not runtime.erase_one("a", "task", other)
    assert runtime.load("a", "task", AGENT) == {"section": 0}
    assert runtime.erase_one("b", "task", AGENT)
    assert runtime.load("a", "task", AGENT) == {"section": 0}
    assert runtime.erase_one("a", "task", AGENT)
    assert runtime.erase_one("a", "task", AGENT)
    with pytest.raises(TaskConflict, match="stale"):
        runtime.commit(run, {"section": 9}, [], completed=True)
    restarted = TaskStore(runtime.path)
    with pytest.raises(TaskConflict, match="deleted"):
        restarted.create("a", "task", AGENT, {})
    assert restarted.load("a", "kept", AGENT) == {"section": 7}
    assert restarted.erase_one("a", "not_started_yet", AGENT)
    with pytest.raises(TaskConflict, match="deleted"):
        restarted.create("a", "not_started_yet", AGENT, {})


def test_identity_versions_and_failed_serialization(tmp_path):
    runtime = TaskStore(tmp_path / "runtime.sqlite3")
    runtime.create("a", "task", AGENT, {"section": 0})
    with pytest.raises(TaskConflict, match="already exists"):
        runtime.create("a", "task", AgentDefinition("other", "1"), {"section": 2})
    assert runtime.load("a", "task", AGENT) == {"section": 0}
    assert runtime.load("b", "task", AGENT) is None
    with pytest.raises(TaskConflict):
        runtime.load("a", "task", AgentDefinition(AGENT.id, "2"))
    run = runtime.begin("a", "task", "e", {})
    with pytest.raises(TypeError):
        runtime.commit(run, {"invalid": object()}, [], completed=True)
    runtime.interrupt(run)
    assert runtime.load("a", "task", AGENT) == {"section": 0}
    retry = runtime.begin("a", "task", "e", {})
    runtime.commit(retry, {"section": 1}, [], completed=True)


def test_checkpoint_and_result_commit_are_one_transaction(tmp_path):
    import sqlite3

    runtime = TaskStore(tmp_path / "runtime.sqlite3")
    runtime.create("a", "task", AGENT, {"section": 0})
    run = runtime.begin("a", "task", "e", {})
    with sqlite3.connect(runtime.path) as db:
        db.execute("""CREATE TRIGGER reject_run_commit BEFORE UPDATE ON runs
            WHEN NEW.state='committed' BEGIN SELECT RAISE(ABORT, 'simulated crash'); END""")
    with pytest.raises(sqlite3.IntegrityError):
        runtime.commit(run, {"section": 1}, [{"done": True}], completed=True)
    assert runtime.load("a", "task", AGENT) == {"section": 0}
    runtime.interrupt(run)
