"""已提交的语义判题：只为恢复的任务不再重判一次而保留，按任务与提交序号存取。"""

from __future__ import annotations

import hashlib
import json
import logging
import time
from collections.abc import Iterable
from pathlib import Path

log = logging.getLogger(__name__)


class JudgmentStore:
    def __init__(self, directory: Path, retention_days: float) -> None:
        self.directory = directory
        # 没有对应任务的旧文件按修改时间过期；有任务的随任务一起删（TaskManager 的保留期）。
        cutoff = time.time() - retention_days * 86400
        if directory.is_dir():
            for path in directory.glob("*.json"):
                try:
                    if path.stat().st_mtime < cutoff:
                        path.unlink()
                except OSError:
                    log.warning("could not expire judgment %s", path.name)

    def path(self, owner: str, task_id: str) -> Path:
        digest = hashlib.sha256(f"{owner}/{task_id}".encode()).hexdigest()
        return self.directory / f"{digest}.json"

    def load(self, owner: str, task_id: str, index: int) -> dict | None:
        try:
            saved = json.loads(self.path(owner, task_id).read_text("utf-8"))
        except (OSError, ValueError):
            return None
        entry = saved.get(str(index)) if isinstance(saved, dict) else None
        return entry if isinstance(entry, dict) else None

    def save(self, owner: str, task_id: str, index: int, entry: dict) -> None:
        path = self.path(owner, task_id)
        try:
            entries = json.loads(path.read_text("utf-8")) if path.exists() else {}
            entries[str(index)] = entry
            path.parent.mkdir(parents=True, exist_ok=True)
            temp = path.with_suffix(".tmp")
            temp.write_text(json.dumps(entries, ensure_ascii=False), "utf-8")
            temp.replace(path)
        except (OSError, ValueError) as error:
            log.warning("could not persist tutor judgment: %r", error)

    def delete_many(self, tasks: Iterable[tuple[str, str]]) -> None:
        for owner, task_id in tasks:
            try:
                self.path(owner, task_id).unlink(missing_ok=True)
            except OSError:
                log.warning("could not delete judgment of %s", task_id)
