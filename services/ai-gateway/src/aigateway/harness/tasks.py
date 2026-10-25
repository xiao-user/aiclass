"""任务存储：检查点、运行记录（输入幂等与重放）、按任务累计的预算。只保存 JSON，不理解领域。

SQLite 单文件，单实例执行；事务里不调模型、不访问网络。
- tasks：每个任务一行（所有者、Agent ID / 版本、状态、最后提交的检查点、正在执行的运行）
- runs：每个输入事件一行（事件 ID、输入指纹、已提交时的对外事件），同一事件重发直接重放
- budgets：按任务累计的模型调用 / 工具调用 / 预留输出 token；失败、停止、重试都不退回
"""

from __future__ import annotations

import hashlib
import json
import sqlite3
import time
import uuid
from contextlib import closing, contextmanager
from dataclasses import dataclass
from pathlib import Path
from typing import TYPE_CHECKING, Any

if TYPE_CHECKING:
    from .agent import AgentDefinition, BudgetLimits


@dataclass(frozen=True)
class RunToken:
    owner: str
    task_id: str
    event_id: str
    run_id: str


class TaskConflict(Exception):
    """同一事件内容冲突、任务正忙、旧执行试图提交，或检查点属于另一个 Agent 版本。"""


class TaskStore:
    def __init__(self, path: Path, *, retention_days: float = 30) -> None:
        path.parent.mkdir(parents=True, exist_ok=True)
        self.path = path
        self.retention_s = retention_days * 86400
        with self._db() as db:
            db.executescript("""
                CREATE TABLE IF NOT EXISTS tasks (
                    owner TEXT NOT NULL, task_id TEXT NOT NULL,
                    agent_id TEXT NOT NULL, agent_version TEXT NOT NULL,
                    state TEXT NOT NULL, revision INTEGER NOT NULL DEFAULT 0,
                    active_run TEXT, checkpoint TEXT NOT NULL, updated REAL NOT NULL,
                    PRIMARY KEY (owner, task_id)
                );
                CREATE TABLE IF NOT EXISTS runs (
                    owner TEXT NOT NULL, task_id TEXT NOT NULL, event_id TEXT NOT NULL,
                    fingerprint TEXT NOT NULL, run_id TEXT NOT NULL, attempt INTEGER NOT NULL,
                    state TEXT NOT NULL, result TEXT, updated REAL NOT NULL,
                    PRIMARY KEY (owner, task_id, event_id)
                );
                CREATE TABLE IF NOT EXISTS task_budgets (
                    owner TEXT NOT NULL, task_id TEXT NOT NULL,
                    model_calls INTEGER NOT NULL DEFAULT 0,
                    tool_calls INTEGER NOT NULL DEFAULT 0,
                    output_tokens INTEGER NOT NULL DEFAULT 0,
                    PRIMARY KEY (owner, task_id)
                );
                CREATE TABLE IF NOT EXISTS deleted_tasks (
                    owner TEXT NOT NULL, task_id TEXT NOT NULL, agent_id TEXT NOT NULL,
                    PRIMARY KEY(owner, task_id, agent_id)
                );
                -- 旧版本的跨任务记忆（2026-10-17 起不再使用）：留下的数据一并清掉
                DROP TABLE IF EXISTS memory_facts;
                DROP TABLE IF EXISTS memory_revocations;
            """)

    @contextmanager
    def _db(self):
        with closing(sqlite3.connect(self.path)) as db:
            db.row_factory = sqlite3.Row
            with db:
                yield db

    # ------------------------------------------------------------ 任务

    def create(self, owner: str, task_id: str, agent: AgentDefinition, checkpoint: dict) -> None:
        with self._db() as db:
            db.execute("BEGIN IMMEDIATE")
            if db.execute(
                "SELECT 1 FROM deleted_tasks WHERE owner=? AND task_id=?", (owner, task_id)
            ).fetchone():
                raise TaskConflict("deleted task cannot restart")
            db.execute(
                "INSERT INTO tasks(owner,task_id,agent_id,agent_version,state,checkpoint,updated) "
                "VALUES(?,?,?,?,?,?,?)",
                (
                    owner,
                    task_id,
                    agent.id,
                    agent.version,
                    "waiting",
                    _json(checkpoint),
                    time.time(),
                ),
            )

    def load(self, owner: str, task_id: str, agent: AgentDefinition) -> dict | None:
        """最后提交的检查点；没有这个任务返回 None，属于别的 Agent 版本抛 TaskConflict。"""
        with self._db() as db:
            row = db.execute(
                "SELECT * FROM tasks WHERE owner=? AND task_id=?", (owner, task_id)
            ).fetchone()
        if row is None:
            return None
        if (row["agent_id"], row["agent_version"]) != (agent.id, agent.version):
            raise TaskConflict("incompatible agent checkpoint")
        return json.loads(row["checkpoint"])

    def recover(self, owner: str, task_id: str) -> None:
        """进程重启后接管：上一个进程没提交的运行作废，任务回到最后提交的检查点。"""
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

    # ------------------------------------------------------------ 一次运行

    def begin(
        self, owner: str, task_id: str, event_id: str, payload: dict
    ) -> RunToken | list[dict]:
        """开始处理一个输入事件。这个事件已经提交过：返回当时的对外事件（重放），不再执行。"""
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
        """把一个新的回滚点写进检查点（只能是没有推进业务的状态，例如用过的编号）。"""
        with self._db() as db:
            changed = db.execute(
                "UPDATE tasks SET checkpoint=?,revision=revision+1,updated=? "
                "WHERE owner=? AND task_id=? AND active_run=?",
                (_json(checkpoint), time.time(), run.owner, run.task_id, run.run_id),
            ).rowcount
        if not changed:
            raise TaskConflict("stale run cannot reserve")

    def commit(
        self, run: RunToken, checkpoint: dict, result: list[dict], *, completed: bool
    ) -> None:
        """检查点、对外事件（供重放）、任务状态在同一个事务里提交。"""
        with self._db() as db:
            changed = db.execute(
                "UPDATE tasks SET checkpoint=?,state=?,active_run=NULL,revision=revision+1,updated=? "
                "WHERE owner=? AND task_id=? AND active_run=?",
                (
                    _json(checkpoint),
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
                (_json(result), time.time(), run.owner, run.task_id, run.event_id, run.run_id),
            )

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

    def charge(
        self,
        run: RunToken,
        limits: BudgetLimits,
        *,
        model_calls: int = 0,
        tool_calls: int = 0,
        output_tokens: int = 0,
    ) -> bool:
        """按任务累计预算；超了返回 False（这一次不扣）。旧的、已被替换的运行不能再花。"""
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
            spent = (
                row["model_calls"] + model_calls,
                row["tool_calls"] + tool_calls,
                row["output_tokens"] + output_tokens,
            )
            caps = (limits.model_calls, limits.tool_calls, limits.output_tokens)
            if any(value > cap for value, cap in zip(spent, caps, strict=True)):
                return False
            db.execute(
                "UPDATE task_budgets SET model_calls=?,tool_calls=?,output_tokens=? "
                "WHERE owner=? AND task_id=?",
                (*spent, run.owner, run.task_id),
            )
        return True

    # ------------------------------------------------------------ 清除与保留期

    def erase_one(self, owner: str, task_id: str, agent: AgentDefinition) -> bool:
        """类型和所有者均匹配才删除，旧运行随后不能提交。"""
        with self._db() as db:
            db.execute("BEGIN IMMEDIATE")
            row = db.execute(
                "SELECT agent_id FROM tasks WHERE owner=? AND task_id=?", (owner, task_id)
            ).fetchone()
            if row is not None and row["agent_id"] != agent.id:
                return False
            db.execute(
                "INSERT OR IGNORE INTO deleted_tasks VALUES(?,?,?)", (owner, task_id, agent.id)
            )
            for table in ("runs", "task_budgets", "tasks"):
                db.execute(f"DELETE FROM {table} WHERE owner=? AND task_id=?", (owner, task_id))
        return True

    def erase(self, owner: str) -> list[str]:
        """清除学习数据：删除这个所有者的全部任务、运行记录和预算。返回被删的任务 ID。
        正在执行的运行随之作废：任务行没了，它既不能提交，也不能再花预算。"""
        with self._db() as db:
            db.execute("BEGIN IMMEDIATE")
            ids = [
                r["task_id"]
                for r in db.execute("SELECT task_id FROM tasks WHERE owner=?", (owner,))
            ]
            db.execute("DELETE FROM runs WHERE owner=?", (owner,))
            db.execute("DELETE FROM task_budgets WHERE owner=?", (owner,))
            db.execute("DELETE FROM tasks WHERE owner=?", (owner,))
        return ids

    def purge(self) -> list[tuple[str, str]]:
        """保留期：删除超过期限没有活动的任务及其运行记录、预算。返回被删的 (所有者, 任务 ID)。"""
        cutoff = time.time() - self.retention_s
        with self._db() as db:
            db.execute("BEGIN IMMEDIATE")
            stale = [
                (r["owner"], r["task_id"])
                for r in db.execute("SELECT owner,task_id FROM tasks WHERE updated<?", (cutoff,))
            ]
            db.executemany("DELETE FROM runs WHERE owner=? AND task_id=?", stale)
            db.executemany("DELETE FROM task_budgets WHERE owner=? AND task_id=?", stale)
            db.executemany("DELETE FROM tasks WHERE owner=? AND task_id=?", stale)
        return stale


def _json(value: Any) -> str:
    return json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(",", ":"))
