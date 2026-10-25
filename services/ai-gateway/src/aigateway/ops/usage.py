"""用量统计：每次模型调用记一笔（谁、哪一档、哪个模型、多少 token、多久），按天落盘。

两个用途：
1. 每日 token 预算：超了就拒绝新的讲题和识题，保护模型额度（docs/tech/ai-gateway.md 第 9 节）
2. 事后对账：哪个客户端、哪个模型最费钱

重启后读回当天的文件，计数不会清零。落盘失败只记一条警告，不影响讲题。
"""

from __future__ import annotations

import json
import logging
from collections import defaultdict
from collections.abc import Callable
from datetime import date, datetime, timedelta
from pathlib import Path
from typing import Any

from .context import client_label, skill_name

log = logging.getLogger(__name__)


class BudgetExceeded(Exception):
    """今天的 token 用完了；retry_after_s 是离明天零点还有多久。"""

    def __init__(self, retry_after_s: float, scope: str) -> None:
        super().__init__(f"daily token budget exceeded ({scope})")
        self.retry_after_s = retry_after_s
        self.scope = scope


class UsageMeter:
    def __init__(
        self, directory: Path | None = None, *, now: Callable[[], datetime] = datetime.now
    ) -> None:
        self._dir = directory
        self._now = now
        self._day: date = now().date()
        self._reset()
        self._load_today()

    # ------------------------------------------------------------ 记录与查询

    def record(
        self,
        *,
        tier: str,
        model: str,
        prompt: int,
        completion: int,
        ms: float,
        first_chunk_ms: float | None = None,
    ) -> None:
        self._roll()
        label = client_label.get()
        self._add(label, model, prompt, completion)
        self._append(
            {
                "t": self._now().isoformat(timespec="seconds"),
                "client": label,
                "tier": tier,
                "model": model,
                "in": prompt,
                "out": completion,
                "ms": round(ms),
                "skill": skill_name.get(),
                **({"first_chunk_ms": first_chunk_ms} if first_chunk_ms is not None else {}),
            }
        )

    def tokens_today(self, label: str | None = None) -> int:
        self._roll()
        return self._total if label is None else self._by_client[label][1]

    def check(self, label: str, *, total_limit: int, client_limit: int) -> None:
        """今天的预算用完了就抛 BudgetExceeded。限额为 0 表示不限。"""
        self._roll()
        if total_limit and self._total >= total_limit:
            raise BudgetExceeded(self._until_midnight(), "all")
        if client_limit and self._by_client[label][1] >= client_limit:
            raise BudgetExceeded(self._until_midnight(), label)

    def snapshot(self) -> dict[str, Any]:
        self._roll()
        return {
            "date": self._day.isoformat(),
            "tokens": self._total,
            "clients": {k: {"calls": v[0], "tokens": v[1]} for k, v in self._by_client.items()},
            "models": {
                k: {"calls": v[0], "in": v[1], "out": v[2]} for k, v in self._by_model.items()
            },
        }

    # ------------------------------------------------------------ 内部

    def _reset(self) -> None:
        self._total = 0
        self._by_client: dict[str, list[int]] = defaultdict(lambda: [0, 0])  # [次数, token]
        self._by_model: dict[str, list[int]] = defaultdict(lambda: [0, 0, 0])  # [次数, 入, 出]

    def _add(self, label: str, model: str, prompt: int, completion: int) -> None:
        self._total += prompt + completion
        client = self._by_client[label]
        client[0] += 1
        client[1] += prompt + completion
        by_model = self._by_model[model]
        by_model[0] += 1
        by_model[1] += prompt
        by_model[2] += completion

    def _roll(self) -> None:
        today = self._now().date()
        if today != self._day:
            self._day = today
            self._reset()

    def _until_midnight(self) -> float:
        now = self._now()
        tomorrow = datetime.combine(now.date() + timedelta(days=1), datetime.min.time())
        return max(1.0, (tomorrow - now).total_seconds())

    def _file(self) -> Path | None:
        return None if self._dir is None else self._dir / f"{self._day.isoformat()}.jsonl"

    def _load_today(self) -> None:
        path = self._file()
        if path is None or not path.exists():
            return
        try:
            for line in path.read_text("utf-8").splitlines():
                item = json.loads(line)
                self._add(item["client"], item["model"], item["in"], item["out"])
        except (OSError, ValueError, KeyError) as error:
            log.warning("could not restore usage from %s: %s", path, error)

    def _append(self, item: dict[str, Any]) -> None:
        path = self._file()
        if path is None:
            return
        try:
            path.parent.mkdir(parents=True, exist_ok=True)
            with path.open("a", encoding="utf-8") as out:
                out.write(json.dumps(item, ensure_ascii=False) + "\n")
        except OSError as error:
            log.warning("could not write usage record: %s", error)
