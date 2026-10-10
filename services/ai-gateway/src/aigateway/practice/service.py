"""练习服务：题库索引、取题（有每日上限）、推题、判分。

题库条目里的标准答案和解析只在 `check` 里、作答之后才出去。
"""

from __future__ import annotations

import json
import logging
from collections import Counter
from collections.abc import Callable, Iterable, Mapping, Sequence
from datetime import date, datetime, timedelta
from pathlib import Path

from ..bank import BankEntry, QuestionBank
from ..content import KnowledgePoint
from ..protocol.base import ProblemType
from ..protocol.practice import (
    CheckRequest,
    CheckResponse,
    KpStat,
    PracticeSet,
    RecommendRequest,
)
from ..protocol.problem import Problem
from .judge import accepts, answer_label, judge
from .policy import Graph, Item, Recommender, Student, stem_key
from .skill_tags import SkillTag

log = logging.getLogger(__name__)


class UnknownProblem(LookupError):
    pass


class WrongAnswerKind(ValueError):
    pass


def load_blocked(path: Path | None) -> frozenset[str]:
    """人工确认标准答案有问题的题号（DATA_DIR/practice/blocked.json，一个 JSON 数组）：不再推荐、不再取出。"""
    if path is None or not path.exists():
        return frozenset()
    try:
        return frozenset(str(i) for i in json.loads(path.read_text("utf-8")))
    except (OSError, ValueError) as error:
        log.warning("could not read %s: %s", path, error)
        return frozenset()


class PracticeService:
    def __init__(
        self,
        bank: QuestionBank,
        points: Iterable[KnowledgePoint],
        *,
        blocked: Iterable[str] = (),
        skill_tags: Mapping[str, SkillTag] | None = None,
        daily_cap: int = 0,
        today: Callable[[], date] = date.today,
        now: Callable[[], datetime] = datetime.now,
    ) -> None:
        self._graph = Graph(points)
        self._blocked = frozenset(blocked)
        self._daily_cap = daily_cap
        self._today = today
        self._now = now
        self._fetched: Counter[tuple[str, date]] = Counter()

        _, entries = bank.browse(limit=max(len(bank), 1))
        self._entries: dict[str, BankEntry] = {}
        items: list[Item] = []
        for entry in entries:
            if (
                entry.reference is None
                or entry.script is not None
                or entry.problem.id in self._blocked
            ):
                continue
            kps = tuple(k for k in entry.problem.knowledge_point_ids if k in self._graph)
            if not kps or entry.problem.grade is None:
                continue
            self._entries[entry.problem.id] = entry
            tag = (skill_tags or {}).get(entry.problem.id)
            # 标签的 core 不在题库给的 kp 里：题库的 kp 标错了，这道题不参与「练这个细则」
            mistagged = tag is not None and tag.chapter not in kps
            items.append(
                Item(
                    id=entry.problem.id,
                    kps=kps,
                    difficulty=entry.difficulty or 2,
                    type=entry.problem.type.value,
                    figures=bool(entry.problem.figures),
                    stem_key=stem_key(entry.problem.stem),
                    grade=entry.problem.grade.value,
                    core=tag.core if tag is not None and not mistagged else None,
                    uses=tag.uses if tag is not None and not mistagged else (),
                    mistagged=mistagged,
                )
            )
        self._items = items
        self._by_kp: dict[str, list[Item]] = {}
        for item in items:
            for kp in item.kps:
                self._by_kp.setdefault(kp, []).append(item)
        self._recommender = Recommender(self._graph, items, self._blocked)

    def __len__(self) -> int:
        return len(self._items)

    def entry(self, problem_id: str) -> BankEntry | None:
        """练习里能用的题（有标准答案、没被屏蔽）；给网关内部用（判分、提示），不要原样发给客户端。"""
        return self._entries.get(problem_id)

    # ---- 题库概况

    def kp_stats(self) -> list[KpStat]:
        stats: list[KpStat] = []
        for kp in self._graph.order:
            rows = self._by_kp.get(kp, [])
            kinds = Counter(r.type for r in rows)
            levels = Counter(r.difficulty for r in rows)
            stats.append(
                KpStat(
                    kp=kp,
                    total=len(rows),
                    choice=kinds["choice"],
                    fill=kinds["fill"],
                    solve=kinds["solve"],
                    d1=levels[1],
                    d2=levels[2],
                    d3=levels[3],
                    figures=sum(1 for r in rows if r.figures),
                )
            )
        return stats

    def list_problems(
        self,
        kp: str,
        *,
        problem_type: ProblemType | None = None,
        difficulty: int | None = None,
        offset: int = 0,
        limit: int = 30,
    ) -> tuple[int, list[Problem]]:
        rows = [
            r
            for r in self._by_kp.get(kp, ())
            if (problem_type is None or r.type == problem_type.value)
            and (difficulty is None or r.difficulty == difficulty)
        ]
        page = rows[offset : offset + limit]
        return len(rows), [self._problem(r.id) for r in page]

    # ---- 取题（有每日上限）

    def get_problems(self, ids: Sequence[str]) -> list[Problem]:
        return [self._problem(i) for i in dict.fromkeys(ids) if i in self._entries]

    def charge(self, client: str, count: int) -> float | None:
        """记一次取题；超过今天的上限返回距离明天零点的秒数，否则返回 None。"""
        if not self._daily_cap or count <= 0:
            return None
        key = (client, self._today())
        if self._fetched[key] + count > self._daily_cap:
            now = self._now()
            tomorrow = datetime.combine(now.date() + timedelta(days=1), datetime.min.time())
            return max(1.0, (tomorrow - now).total_seconds())
        self._fetched[key] += count
        # 只留今天的计数，别让字典一直长
        for old in [k for k in self._fetched if k[1] != key[1]]:
            del self._fetched[old]
        return None

    def _problem(self, problem_id: str) -> Problem:
        return self._entries[problem_id].problem.model_copy(update={"bank_hit": True})

    # ---- 推题

    def recommend(self, request: RecommendRequest) -> list[PracticeSet]:
        student = Student(
            grade=request.grade.value,
            mastery={m.kp: (m.theta, m.n) for m in request.mastery if m.kp in self._graph},
            due=frozenset(k for k in request.due if k in self._graph),
            seen=frozenset(request.seen),
        )
        return self._recommender.recommend(
            student,
            request.kinds,
            size=request.size,
            kp=request.kp,
            skill=request.skill,
            seed=request.seed,
        )

    # ---- 判分

    def check(self, request: CheckRequest) -> CheckResponse:
        entry = self._entries.get(request.problem_id)
        if entry is None or entry.reference is None:
            raise UnknownProblem(request.problem_id)
        if not accepts(entry.reference, request.answer.kind):
            raise WrongAnswerKind(request.answer.kind)
        return CheckResponse(
            correct=judge(entry.reference, request.answer.value),
            answer_label=answer_label(entry.reference, entry.problem.options),
            solution=entry.reference.analysis,
            kp=list(entry.problem.knowledge_point_ids),
            difficulty=entry.difficulty or 2,
        )
