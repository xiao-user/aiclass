"""练习题的质量反馈：举报、自动下架、作答记录（docs/tech/ai-item-generation.md 6.4，ai-protocol.md 4.11）。

都存在 `DATA_DIR/practice/` 下的小文件里，追加写，网关重启后从文件恢复：
- `reports.jsonl`：一行一次举报（时间、令牌标签、题号、理由）
- `suspended.json`：自动下架的题号 → 原因和时间。人看过确认没问题，从这里删掉、重启网关就恢复
- `responses.jsonl`：一行一次判分（时间、题号、是不是 AI 题、预计答对率、对错、选了哪个选项），用来按作答校准难度、
  看区分度。不记令牌和个人信息

自动下架现在只做两条（攒够数据才有意义的另外两条——实际答对率对不上预计、区分度为负——等作答攒够后离线算）：
- 同一道题被两个不同的令牌举报
- AI 题作答 ≥ 20 次，某一个错的选项被选的比例超过一半（多半是答案键错了，或者题有误导）
"""

from __future__ import annotations

import json
import logging
from collections import Counter, defaultdict
from collections.abc import Callable, Iterator, Mapping
from dataclasses import dataclass
from datetime import date, datetime, timedelta
from pathlib import Path

log = logging.getLogger(__name__)

REPORTS_TO_SUSPEND = 2  # 不同令牌的举报次数
DISTRACTOR_MIN_RESPONSES = 20
DISTRACTOR_MAJORITY = 0.5


@dataclass(frozen=True)
class ReportResult:
    accepted: bool
    retry_after_s: float | None = None  # 今天的举报次数用完了：离明天零点的秒数
    suspended: bool = False  # 这次举报让它下架了


class PracticeQuality:
    def __init__(
        self,
        directory: Path | None = None,
        *,
        daily_report_cap: int = 20,
        now: Callable[[], datetime] = datetime.now,
    ) -> None:
        self._dir = directory
        self._cap = daily_report_cap
        self._now = now
        self._suspended: dict[str, dict[str, str]] = {}
        self._reporters: dict[str, set[str]] = defaultdict(set)
        self._reports_today: Counter[tuple[str, date]] = Counter()
        self._choices: dict[str, Counter[str]] = defaultdict(Counter)  # AI 题：选项 → 次数
        self._answers: Counter[str] = Counter()  # AI 题：选择题作答次数
        self._load()

    # ---- 查询

    def is_suspended(self, problem_id: str) -> bool:
        return problem_id in self._suspended

    @property
    def suspended(self) -> frozenset[str]:
        return frozenset(self._suspended)

    # ---- 举报

    def report(self, problem_id: str, reason: str, client: str) -> ReportResult:
        now = self._now()
        key = (client, now.date())
        if self._cap and self._reports_today[key] >= self._cap:
            tomorrow = datetime.combine(now.date() + timedelta(days=1), datetime.min.time())
            return ReportResult(False, retry_after_s=max(1.0, (tomorrow - now).total_seconds()))
        self._reports_today[key] += 1
        for old in [k for k in self._reports_today if k[1] != key[1]]:
            del self._reports_today[old]
        self._append(
            "reports.jsonl",
            {
                "t": now.isoformat(timespec="seconds"),
                "client": client,
                "id": problem_id,
                "reason": reason,
            },
        )
        self._reporters[problem_id].add(client)
        if (
            len(self._reporters[problem_id]) >= REPORTS_TO_SUSPEND
            and problem_id not in self._suspended
        ):
            self._suspend(problem_id, "reports")
            return ReportResult(True, suspended=True)
        return ReportResult(True)

    # ---- 判分记录

    def record_check(
        self,
        problem_id: str,
        *,
        ai: bool,
        correct: bool,
        predicted: float | None,
        choice: str | None,
        key: str | None,
        extra: Mapping[str, object] | None = None,
    ) -> None:
        """记一次判分；AI 题的选择题顺带看"某个错的选项是不是被多数人选"。
        extra：逐题推题多记的字段（选题编号、提示、太快、第一次、用时、校准用的 θ̄，ai-protocol.md 4.11）。"""
        self._append(
            "responses.jsonl",
            {
                "t": self._now().isoformat(timespec="seconds"),
                "id": problem_id,
                "ai": ai,
                "correct": correct,
                "predicted": predicted,
                "choice": choice,
                **(extra or {}),
            },
        )
        if ai and choice is not None and key is not None:
            self._count_choice(problem_id, choice, key)

    def _count_choice(self, problem_id: str, choice: str, key: str) -> None:
        self._answers[problem_id] += 1
        self._choices[problem_id][choice.lower()] += 1
        total = self._answers[problem_id]
        if total < DISTRACTOR_MIN_RESPONSES or problem_id in self._suspended:
            return
        wrong = [(n, c) for c, n in self._choices[problem_id].items() if c != key.lower()]
        if wrong and max(wrong)[0] / total > DISTRACTOR_MAJORITY:
            self._suspend(problem_id, f"distractor {max(wrong)[1]} chosen by most")

    # ---- 逐题推题

    def record_selection(self, row: Mapping[str, object]) -> None:
        """记一次选题（selections.jsonl，ai-protocol.md 4.11「逐题推题」）：不记令牌和个人信息。"""
        self._append("selections.jsonl", dict(row))

    def responses(self) -> Iterator[dict]:
        """按顺序读回判分记录（重放题目难度的校准用）；读不了的行跳过。"""
        if self._dir is None:
            return
        path = self._dir / "responses.jsonl"
        try:
            lines = path.read_text("utf-8").splitlines() if path.is_file() else []
        except OSError as error:
            log.warning("could not read %s: %s", path, error)
            return
        for line in lines:
            try:
                row = json.loads(line)
            except ValueError:
                continue
            if isinstance(row, dict):
                yield row

    # ---- 存取

    def _suspend(self, problem_id: str, reason: str) -> None:
        self._suspended[problem_id] = {
            "reason": reason,
            "at": self._now().isoformat(timespec="seconds"),
        }
        log.warning("practice problem %s suspended: %s", problem_id, reason)
        if self._dir is None:
            return
        try:
            self._dir.mkdir(parents=True, exist_ok=True)
            path = self._dir / "suspended.json"
            tmp = path.with_suffix(".json.tmp")
            tmp.write_text(json.dumps(self._suspended, ensure_ascii=False, indent=1), "utf-8")
            tmp.replace(path)
        except OSError as error:
            log.warning("could not save suspended problems: %s", error)

    def _append(self, name: str, row: dict) -> None:
        if self._dir is None:
            return
        try:
            self._dir.mkdir(parents=True, exist_ok=True)
            with (self._dir / name).open("a", encoding="utf-8") as out:
                out.write(json.dumps(row, ensure_ascii=False) + "\n")
        except OSError as error:
            log.warning("could not append to %s: %s", name, error)

    def _load(self) -> None:
        if self._dir is None:
            return
        path = self._dir / "suspended.json"
        try:
            if path.is_file():
                data = json.loads(path.read_text("utf-8"))
                if isinstance(data, dict):
                    self._suspended = {
                        str(k): v if isinstance(v, dict) else {"reason": str(v)}
                        for k, v in data.items()
                    }
        except (OSError, ValueError) as error:
            log.warning("could not read %s: %s", path, error)
        for row in self._rows("reports.jsonl"):
            if isinstance(row.get("id"), str) and isinstance(row.get("client"), str):
                self._reporters[row["id"]].add(row["client"])
        for row in self._rows("responses.jsonl"):
            if (
                row.get("ai") is True
                and isinstance(row.get("id"), str)
                and isinstance(row.get("choice"), str)
            ):
                self._answers[row["id"]] += 1
                self._choices[row["id"]][row["choice"].lower()] += 1

    def _rows(self, name: str) -> list[dict]:
        assert self._dir is not None
        path = self._dir / name
        if not path.is_file():
            return []
        rows = []
        try:
            for line in path.read_text("utf-8").splitlines():
                try:
                    row = json.loads(line)
                except ValueError:
                    continue
                if isinstance(row, dict):
                    rows.append(row)
        except OSError as error:
            log.warning("could not read %s: %s", path, error)
        return rows
