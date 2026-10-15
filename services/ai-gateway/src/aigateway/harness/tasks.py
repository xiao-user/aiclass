"""最小持久任务运行层。只保存 JSON，不理解领域流程；限单实例执行。"""

from __future__ import annotations

import hashlib
import json
import sqlite3
import time
import uuid
from contextlib import closing, contextmanager
from dataclasses import dataclass
from pathlib import Path
from typing import Any

from .definition import AgentDefinition, BudgetLimits
from .memory import MEMORY_CAPACITY, MEMORY_TTL_S, MemoryWrite


@dataclass(frozen=True)
class RunToken:
    owner: str
    task_id: str
    event_id: str
    run_id: str


class TaskConflict(Exception):
    """同一事件内容冲突、执行冲突或旧执行试图提交。"""


class TaskRuntime:
    def __init__(self, path: Path, *, retention_days: float = 30) -> None:
        path.parent.mkdir(parents=True, exist_ok=True)
        self.path = path
        self.retention_s = retention_days * 86400
        with self._db() as db:
            db.executescript("""
                CREATE TABLE IF NOT EXISTS memory_revocations (owner TEXT PRIMARY KEY);
                CREATE TABLE IF NOT EXISTS memory_facts (
                    owner TEXT NOT NULL, namespace TEXT NOT NULL, task_id TEXT NOT NULL,
                    fact_key TEXT NOT NULL, value TEXT NOT NULL, agent_id TEXT NOT NULL,
                    agent_version TEXT NOT NULL, event_id TEXT NOT NULL,
                    created REAL NOT NULL, expires REAL NOT NULL,
                    PRIMARY KEY(owner, namespace, task_id, fact_key)
                );
                CREATE INDEX IF NOT EXISTS memory_recent ON memory_facts(owner, created);
                CREATE TABLE IF NOT EXISTS tasks (
                    owner TEXT NOT NULL, task_id TEXT NOT NULL,
                    agent_id TEXT NOT NULL, agent_version TEXT NOT NULL,
                    state TEXT NOT NULL, revision INTEGER NOT NULL DEFAULT 0,
                    active_run TEXT, checkpoint TEXT NOT NULL, updated REAL NOT NULL,
                    PRIMARY KEY (owner, task_id)
                );
                CREATE TABLE IF NOT EXISTS task_budgets (
                    owner TEXT NOT NULL, task_id TEXT NOT NULL,
                    model_calls INTEGER NOT NULL DEFAULT 0,
                    tool_calls INTEGER NOT NULL DEFAULT 0,
                    output_tokens INTEGER NOT NULL DEFAULT 0,
                    PRIMARY KEY (owner, task_id)
                );
                CREATE TABLE IF NOT EXISTS runs (
                    owner TEXT NOT NULL, task_id TEXT NOT NULL, event_id TEXT NOT NULL,
                    fingerprint TEXT NOT NULL, run_id TEXT NOT NULL, attempt INTEGER NOT NULL,
                    state TEXT NOT NULL, result TEXT, updated REAL NOT NULL,
                    PRIMARY KEY (owner, task_id, event_id)
                );
            """)

    @contextmanager
    def _db(self):
        with closing(sqlite3.connect(self.path)) as db:
            db.row_factory = sqlite3.Row
            with db:
                yield db

    def create(self, owner: str, task_id: str, agent: AgentDefinition, checkpoint: dict) -> None:
        with self._db() as db:
            db.execute(
                "INSERT INTO tasks(owner,task_id,agent_id,agent_version,state,checkpoint,updated) "
                "VALUES(?,?,?,?,?,?,?)",
                (
                    owner,
                    task_id,
                    agent.id,
                    agent.version,
                    "waiting",
                    _json(
                        _memory_view(checkpoint, [f.name for f in agent.context.memory if f.shared])
                    ),
                    time.time(),
                ),
            )

    def load(self, owner: str, task_id: str, agent: AgentDefinition) -> dict | None:
        with self._db() as db:
            row = db.execute(
                "SELECT * FROM tasks WHERE owner=? AND task_id=?", (owner, task_id)
            ).fetchone()
        if row is None:
            return None
        if (row["agent_id"], row["agent_version"]) != (agent.id, agent.version):
            raise TaskConflict("incompatible agent checkpoint")
        checkpoint = json.loads(row["checkpoint"])
        return _memory_view(checkpoint, enabled=self.memory_enabled(owner))

    def recover(self, owner: str, task_id: str) -> None:
        """进程重启后接管尚未提交的执行；使用最后已提交的检查点。"""
        with self._db() as db:
            db.execute(
                "UPDATE runs SET state='interrupted',updated=? "
                "WHERE owner=? AND task_id=? AND state='running'",
                (time.time(), owner, task_id),
            )
            db.execute(
                "UPDATE tasks SET state='interrupted',active_run=NULL,revision=revision+1 "
                "WHERE owner=? AND task_id=? AND state='running'",
                (owner, task_id),
            )

    def begin(
        self, owner: str, task_id: str, event_id: str, payload: dict
    ) -> RunToken | list[dict]:
        fingerprint = hashlib.sha256(_json(payload).encode()).hexdigest()
        run_id = uuid.uuid4().hex
        now = time.time()
        with self._db() as db:
            db.execute("BEGIN IMMEDIATE")
            row = db.execute(
                "SELECT * FROM runs WHERE owner=? AND task_id=? AND event_id=?",
                (owner, task_id, event_id),
            ).fetchone()
            if row is not None:
                if row["fingerprint"] != fingerprint:
                    raise TaskConflict("event ID reused with different input")
                if row["state"] == "committed":
                    return json.loads(row["result"])
            task = db.execute(
                "SELECT active_run FROM tasks WHERE owner=? AND task_id=?", (owner, task_id)
            ).fetchone()
            if task is None or task["active_run"] is not None:
                raise TaskConflict("task does not exist or is busy")
            db.execute(
                "INSERT INTO runs VALUES(?,?,?,?,?,?,?,NULL,?) "
                "ON CONFLICT(owner,task_id,event_id) DO UPDATE SET "
                "run_id=excluded.run_id,attempt=runs.attempt+1,state='running',updated=excluded.updated",
                (owner, task_id, event_id, fingerprint, run_id, 1, "running", now),
            )
            db.execute(
                "UPDATE tasks SET state='running',active_run=?,revision=revision+1,updated=? "
                "WHERE owner=? AND task_id=?",
                (run_id, now, owner, task_id),
            )
        return RunToken(owner, task_id, event_id, run_id)

    def reserve(self, run: RunToken, checkpoint: dict) -> None:
        """预留领域的输出序号；调用方只能传入未推进业务的检查点。"""
        with self._db() as db:
            stored = db.execute(
                "SELECT checkpoint FROM tasks WHERE owner=? AND task_id=?", (run.owner, run.task_id)
            ).fetchone()
            fields = (
                json.loads(stored["checkpoint"]).get("_runtimeMemoryFields", []) if stored else []
            )
            enabled = not db.execute(
                "SELECT 1 FROM memory_revocations WHERE owner=?", (run.owner,)
            ).fetchone()
            checkpoint = _memory_view(checkpoint, fields, enabled=enabled)
            changed = db.execute(
                "UPDATE tasks SET checkpoint=?,revision=revision+1,updated=? "
                "WHERE owner=? AND task_id=? AND active_run=?",
                (_json(checkpoint), time.time(), run.owner, run.task_id, run.run_id),
            ).rowcount
            if not changed:
                raise TaskConflict("stale run cannot reserve")

    def commit(
        self,
        run: RunToken,
        checkpoint: dict,
        result: list[dict],
        *,
        completed: bool,
        memory: tuple[MemoryWrite, ...] = (),
    ) -> None:
        events = _json(result)
        if len(memory) > 16:
            raise ValueError("too many memory facts")
        with self._db() as db:
            stored = db.execute(
                "SELECT checkpoint FROM tasks WHERE owner=? AND task_id=?", (run.owner, run.task_id)
            ).fetchone()
            fields = (
                json.loads(stored["checkpoint"]).get("_runtimeMemoryFields", []) if stored else []
            )
            enabled = not db.execute(
                "SELECT 1 FROM memory_revocations WHERE owner=?", (run.owner,)
            ).fetchone()
            snapshot = _json(_memory_view(checkpoint, fields, enabled=enabled))
            changed = db.execute(
                "UPDATE tasks SET checkpoint=?,state=?,active_run=NULL,revision=revision+1,updated=? "
                "WHERE owner=? AND task_id=? AND active_run=?",
                (
                    snapshot,
                    "completed" if completed else "waiting",
                    time.time(),
                    run.owner,
                    run.task_id,
                    run.run_id,
                ),
            ).rowcount
            if not changed:
                raise TaskConflict("stale run cannot commit")
            db.execute(
                "UPDATE runs SET state='committed',result=?,updated=? "
                "WHERE owner=? AND task_id=? AND event_id=? AND run_id=?",
                (events, time.time(), run.owner, run.task_id, run.event_id, run.run_id),
            )
            if not db.execute(
                "SELECT 1 FROM memory_revocations WHERE owner=?", (run.owner,)
            ).fetchone():
                task = db.execute(
                    "SELECT agent_id,agent_version FROM tasks WHERE owner=? AND task_id=?",
                    (run.owner, run.task_id),
                ).fetchone()
                now = time.time()
                for fact in memory:
                    db.execute(
                        "INSERT OR IGNORE INTO memory_facts VALUES(?,?,?,?,?,?,?,?,?,?)",
                        (
                            run.owner,
                            fact.namespace,
                            run.task_id,
                            fact.key,
                            _json(fact.value),
                            task["agent_id"],
                            task["agent_version"],
                            run.event_id,
                            now,
                            now + MEMORY_TTL_S,
                        ),
                    )
                db.execute("DELETE FROM memory_facts WHERE expires<=?", (now,))
                db.execute(
                    "DELETE FROM memory_facts WHERE rowid IN ("
                    "SELECT rowid FROM memory_facts WHERE owner=? "
                    "ORDER BY created DESC,rowid DESC LIMIT -1 OFFSET ?)",
                    (run.owner, MEMORY_CAPACITY),
                )

    def memory_enabled(self, owner: str) -> bool:
        with self._db() as db:
            return (
                db.execute("SELECT 1 FROM memory_revocations WHERE owner=?", (owner,)).fetchone()
                is None
            )

    def read_memory(self, owner: str, namespace: str, *, limit: int = 8) -> list[dict]:
        if not 1 <= limit <= MEMORY_CAPACITY:
            raise ValueError("invalid memory limit")
        with self._db() as db:
            rows = db.execute(
                "SELECT * FROM memory_facts WHERE owner=? AND namespace=? AND expires>? "
                "AND NOT EXISTS (SELECT 1 FROM memory_revocations WHERE owner=?) "
                "ORDER BY created DESC,rowid DESC LIMIT ?",
                (owner, namespace, time.time(), owner, limit),
            ).fetchall()
        return [
            {
                "key": row["fact_key"],
                "value": json.loads(row["value"]),
                "source": {
                    "agent": row["agent_id"],
                    "version": row["agent_version"],
                    "task": row["task_id"],
                    "event": row["event_id"],
                },
                "createdAt": row["created"],
                "expiresAt": row["expires"],
            }
            for row in rows
        ]

    def forget_memory(self, owner: str) -> None:
        # Tombstone also blocks an already-running task from republishing old facts.
        with self._db() as db:
            db.execute("INSERT OR IGNORE INTO memory_revocations VALUES(?)", (owner,))
            db.execute("DELETE FROM memory_facts WHERE owner=?", (owner,))
            for row in db.execute("SELECT task_id,checkpoint FROM tasks WHERE owner=?", (owner,)):
                checkpoint = _memory_view(json.loads(row["checkpoint"]), enabled=False)
                db.execute(
                    "UPDATE tasks SET checkpoint=? WHERE owner=? AND task_id=?",
                    (_json(checkpoint), owner, row["task_id"]),
                )

    def erase(self, owner: str) -> list[str]:
        """Clear-data request: revoke the owner's memory and delete every task record under it.

        The tombstone stays, so a run that was in flight can neither commit (its task row is
        gone) nor republish memory. Returns the erased task IDs for domain-side cleanup.
        """
        with self._db() as db:
            db.execute("BEGIN IMMEDIATE")
            db.execute("INSERT OR IGNORE INTO memory_revocations VALUES(?)", (owner,))
            db.execute("DELETE FROM memory_facts WHERE owner=?", (owner,))
            ids = [
                row["task_id"]
                for row in db.execute("SELECT task_id FROM tasks WHERE owner=?", (owner,))
            ]
            db.execute("DELETE FROM runs WHERE owner=?", (owner,))
            db.execute("DELETE FROM task_budgets WHERE owner=?", (owner,))
            db.execute("DELETE FROM tasks WHERE owner=?", (owner,))
        return ids

    def purge(self) -> list[tuple[str, str]]:
        """Retention: delete tasks idle past the limit with their runs and budgets, plus expired
        memory facts. Returns the (owner, task_id) pairs removed for domain-side cleanup."""
        now = time.time()
        with self._db() as db:
            db.execute("BEGIN IMMEDIATE")
            stale = [
                (row["owner"], row["task_id"])
                for row in db.execute(
                    "SELECT owner,task_id FROM tasks WHERE updated<?", (now - self.retention_s,)
                )
            ]
            db.executemany("DELETE FROM runs WHERE owner=? AND task_id=?", stale)
            db.executemany("DELETE FROM task_budgets WHERE owner=? AND task_id=?", stale)
            db.executemany("DELETE FROM tasks WHERE owner=? AND task_id=?", stale)
            db.execute("DELETE FROM memory_facts WHERE expires<=?", (now,))
        return stale

    def reserve_budget(
        self,
        run: RunToken,
        limits: BudgetLimits,
        *,
        model_calls: int = 0,
        tool_calls: int = 0,
        output_tokens: int = 0,
    ) -> bool:
        """Attempt costs survive rollback/restart; stale workers cannot spend."""
        if min(model_calls, tool_calls, output_tokens) < 0:
            raise ValueError("negative budget charge")
        with self._db() as db:
            db.execute("BEGIN IMMEDIATE")
            task = db.execute(
                "SELECT active_run FROM tasks WHERE owner=? AND task_id=?", (run.owner, run.task_id)
            ).fetchone()
            if task is None or task["active_run"] != run.run_id:
                raise TaskConflict("stale run cannot spend")
            db.execute(
                "INSERT OR IGNORE INTO task_budgets(owner,task_id) VALUES(?,?)",
                (run.owner, run.task_id),
            )
            row = db.execute(
                "SELECT * FROM task_budgets WHERE owner=? AND task_id=?", (run.owner, run.task_id)
            ).fetchone()
            values = (
                row["model_calls"] + model_calls,
                row["tool_calls"] + tool_calls,
                row["output_tokens"] + output_tokens,
            )
            if any(
                a > b
                for a, b in zip(
                    values,
                    (limits.model_calls, limits.tool_calls, limits.output_tokens),
                    strict=True,
                )
            ):
                return False
            db.execute(
                "UPDATE task_budgets SET model_calls=?,tool_calls=?,output_tokens=? "
                "WHERE owner=? AND task_id=?",
                (*values, run.owner, run.task_id),
            )
        return True

    def interrupt(self, run: RunToken) -> None:
        with self._db() as db:
            db.execute(
                "UPDATE tasks SET state='interrupted',active_run=NULL,revision=revision+1,updated=? "
                "WHERE owner=? AND task_id=? AND active_run=?",
                (time.time(), run.owner, run.task_id, run.run_id),
            )
            db.execute(
                "UPDATE runs SET state='interrupted',updated=? "
                "WHERE owner=? AND task_id=? AND event_id=? AND run_id=? AND state='running'",
                (time.time(), run.owner, run.task_id, run.event_id, run.run_id),
            )


def _memory_view(
    checkpoint: dict, fields: list[str] | None = None, *, enabled: bool = True
) -> dict:
    """Expiry/revocation also applies to frozen cross-task views, not conversation state."""
    result = dict(checkpoint)
    fields = fields if fields is not None else result.get("_runtimeMemoryFields", [])
    if fields:
        result["_runtimeMemoryFields"] = fields
    now = time.time()
    for field in fields:
        result[field] = [
            fact
            for fact in result.get(field, []) or []
            if enabled and isinstance(fact, dict) and fact.get("expiresAt", 0) > now
        ]
    return result


def _json(value: Any) -> str:
    return json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(",", ":"))
