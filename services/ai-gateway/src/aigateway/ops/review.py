"""人工复核队列：AI 自己没把握、或和题库答案对不上的题，记下来供人看。

以前只写在日志里，日志一滚动就没了，也没人会去翻。现在每条是一行 JSON，落在 DATA_DIR/review/，
管理接口（GET /v1/admin/review）和 `make review` 都能看。
"""

from __future__ import annotations

import json
import logging
from collections import deque
from datetime import datetime
from pathlib import Path
from typing import Any

from .context import client_label

log = logging.getLogger(__name__)

KEEP_IN_MEMORY = 200


class ReviewLog:
    def __init__(self, path: Path | None = None) -> None:
        self._path = path
        self._recent: deque[dict[str, Any]] = deque(maxlen=KEEP_IN_MEMORY)
        self._load()

    def add(self, kind: str, **fields: Any) -> None:
        item = {
            "t": datetime.now().isoformat(timespec="seconds"),
            "kind": kind,
            "client": client_label.get(),
            **fields,
        }
        self._recent.append(item)
        if self._path is None:
            return
        try:
            self._path.parent.mkdir(parents=True, exist_ok=True)
            with self._path.open("a", encoding="utf-8") as out:
                out.write(json.dumps(item, ensure_ascii=False) + "\n")
        except OSError as error:
            log.warning("could not write review record: %s", error)

    def recent(self, limit: int = 50) -> list[dict[str, Any]]:
        """最新的在前。"""
        return list(reversed(self._recent))[:limit]

    def _load(self) -> None:
        if self._path is None or not self._path.exists():
            return
        try:
            for line in self._path.read_text("utf-8").splitlines()[-KEEP_IN_MEMORY:]:
                self._recent.append(json.loads(line))
        except (OSError, ValueError) as error:
            log.warning("could not restore review log: %s", error)
