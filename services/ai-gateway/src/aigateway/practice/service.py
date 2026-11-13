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
from ..ops import client_label
from ..protocol.base import ProblemType
from ..protocol.classroom import AnswerKey
from ..protocol.practice import (
    CheckRequest,
    CheckResponse,
    KpStat,
    PracticeSet,
    RecommendRequest,
)
from ..protocol.problem import Problem
from .judge import accepts, answer_label, judge
from .keys import answer_key
from .policy import DEFAULT_SIZE, Graph, Item, Recommender, Student, stem_key
from .pool import GeneratedRecord
from .quality import PracticeQuality, ReportResult
from .skill_tags import SkillTag, chapter_of

log = logging.getLogger(__name__)


def practice_kps(problem_kps: Sequence[str], tag: SkillTag | None, graph: Graph) -> tuple[str, ...]:
    """练习里这道题算哪几章。题库的 kp 是模型标的，有 210 道标错了（标签的 core 不在题库给的 kp 里）：
    练习里按标签归章——core 所在的章，后面跟 uses 所在的其他章（question-bank.md「细分知识点标签」）。"""
    kps = tuple(k for k in problem_kps if k in graph)
    if tag is None or tag.chapter in kps or tag.chapter not in graph:
        return kps
    chapters = (tag.chapter, *(chapter_of(u) for u in tag.uses))
    return tuple(dict.fromkeys(k for k in chapters if k in graph))


def practice_difficulty(entry: BankEntry) -> int:
    """练习用的难度。题库按参考解析的长度估（1～3）；没有解析的题长度是 0、导入时都成了 1，
    其实是不知道，按中间的 2 算（question-bank.md「文件格式」）。"""
    analysis = entry.reference.analysis if entry.reference is not None else None
    if not (analysis and analysis.strip()):
        return 2
    return entry.difficulty or 2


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
        pool: Sequence[GeneratedRecord] = (),
        quality: PracticeQuality | None = None,
        today: Callable[[], date] = date.today,
        now: Callable[[], datetime] = datetime.now,
    ) -> None:
        self._graph = Graph(points)
        self._blocked = frozenset(blocked)
        self._daily_cap = daily_cap
        self._today = today
        self._now = now
        self._fetched: Counter[tuple[str, date]] = Counter()
        self._quality = quality or PracticeQuality()

        _, entries = bank.browse(limit=max(len(bank), 1))
        self._entries: dict[str, BankEntry] = {}
        # 练习里和题库文件不一样的地方：按标签归了章的题的 kp、练习用的难度（见 practice_kps / practice_difficulty）
        self._rehomed: dict[str, tuple[str, ...]] = {}
        self._difficulty: dict[str, int] = {}
        items: list[Item] = []
        for entry in entries:
            if (
                entry.reference is None
                or entry.script is not None
                or entry.problem.id in self._blocked
            ):
                continue
            tag = (skill_tags or {}).get(entry.problem.id)
            kps = practice_kps(entry.problem.knowledge_point_ids, tag, self._graph)
            if not kps or entry.problem.grade is None:
                continue
            self._entries[entry.problem.id] = entry
            if kps != tuple(k for k in entry.problem.knowledge_point_ids if k in self._graph):
                self._rehomed[entry.problem.id] = kps
            self._difficulty[entry.problem.id] = practice_difficulty(entry)
            # 归章以后标签的 core 仍不在 kp 里（标签的章不在图谱里）：不参与「练这个细则」
            mistagged = tag is not None and tag.chapter not in kps
            items.append(
                Item(
                    id=entry.problem.id,
                    kps=kps,
                    difficulty=self._difficulty[entry.problem.id],
                    type=entry.problem.type.value,
                    figures=bool(entry.problem.figures),
                    stem_key=stem_key(entry.problem.stem),
                    grade=entry.problem.grade.value,
                    core=tag.core if tag is not None and not mistagged else None,
                    uses=tag.uses if tag is not None and not mistagged else (),
                    mistagged=mistagged,
                )
            )
        self._items = items  # 题库题：题库概况、翻页列表只用它们
        self._by_kp: dict[str, list[Item]] = {}
        for item in items:
            for kp in item.kps:
                self._by_kp.setdefault(kp, []).append(item)
        # 题池里 AI 出的、核验过的题（pool.py）：只参加推题，题库题优先（policy._pick）
        self._ai: set[str] = set()
        ai_items: list[Item] = []
        for record in pool:
            kps = tuple(k for k in record.kp if k in self._graph)
            if record.id in self._blocked or record.id in self._entries or not kps:
                continue
            self._entries[record.id] = record.to_entry()
            self._difficulty[record.id] = record.difficulty or 2
            self._ai.add(record.id)
            ai_items.append(
                Item(
                    id=record.id,
                    kps=kps,
                    difficulty=self._difficulty[record.id],
                    type=record.type.value,
                    figures=False,
                    stem_key=stem_key(record.stem),
                    grade=record.grade.value,
                    core=record.skill,
                    uses=tuple(record.uses),
                    origin="ai",
                    family=record.template,
                )
            )
        self._recommender = Recommender(self._graph, [*items, *ai_items], self._blocked)

    def __len__(self) -> int:
        """题库题的数量（不含题池里 AI 出的题）。"""
        return len(self._items)

    @property
    def ai_count(self) -> int:
        return len(self._ai)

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

    def answer_keys(self, ids: Sequence[str]) -> tuple[list[AnswerKey], list[str]]:
        """课堂大屏取答案键（ai-protocol.md 4.14）。返回（答案键，取不到的题号）；只给大屏令牌调。"""
        keys: list[AnswerKey] = []
        missing: list[str] = []
        for problem_id in dict.fromkeys(ids):
            entry = self._entries.get(problem_id)
            key = answer_key(entry) if entry is not None else None
            if key is None:
                missing.append(problem_id)
            else:
                keys.append(key)
        return keys, missing

    def get_problems(self, ids: Sequence[str]) -> list[Problem]:
        """按题号取题；不存在、被屏蔽、已下架的不在里面。"""
        return [
            self._problem(i)
            for i in dict.fromkeys(ids)
            if i in self._entries and not self._quality.is_suspended(i)
        ]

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
        update: dict[str, object] = {"bank_hit": True}
        if problem_id in self._rehomed:
            update["knowledge_point_ids"] = list(self._rehomed[problem_id])
        if problem_id in self._ai:
            update.update(origin="ai", answer_status="verified")
        return self._entries[problem_id].problem.model_copy(update=update)

    def _kp(self, problem_id: str) -> list[str]:
        """判分返回的知识点（客户端据此更新掌握度）：按标签归了章的题用归章后的。"""
        if problem_id in self._rehomed:
            return list(self._rehomed[problem_id])
        return list(self._entries[problem_id].problem.knowledge_point_ids)

    # ---- 推题

    def recommend(self, request: RecommendRequest) -> list[PracticeSet]:
        student = Student(
            grade=request.grade.value,
            mastery={m.kp: (m.theta, m.n) for m in request.mastery if m.kp in self._graph},
            due=frozenset(k for k in request.due if k in self._graph),
            # 已下架的题和做过的题一样不再推
            seen=frozenset(request.seen) | self._quality.suspended,
        )
        sets = self._recommender.recommend(
            student,
            request.kinds,
            size=request.size,
            kp=request.kp,
            skill=request.skill,
            seed=request.seed,
        )
        self._log_gaps(request, student, sets)
        return sets

    def _log_gaps(
        self, request: RecommendRequest, student: Student, sets: Sequence[PracticeSet]
    ) -> None:
        """推题缺口日志（docs/tech/ai-item-generation.md 1.6）：每次推题一行 JSON，看真实的缺口在哪。
        只有知识点、细则、题数这些数，不记学情、题号和个人信息；client 是令牌的标签。"""
        rows = []
        for pset in sets:
            wanted = request.size or DEFAULT_SIZE.get(pset.kind, len(pset.problems))
            rows.append(
                {
                    "kind": pset.kind,
                    "focus": pset.focus_kp,
                    "wanted": wanted,
                    "got": len(pset.problems),
                    "matched": pset.skill_matched,
                    "off": self._recommender.off_target(student, pset),
                    "ai": sum(1 for p in pset.problems if p.origin == "ai"),
                }
            )
        record = {
            "client": client_label.get(),
            "grade": request.grade.value,
            "kinds": list(request.kinds),
            "kp": request.kp,
            "skill": request.skill,
            "sets": rows,
            "missing": len(request.kinds) - len(sets),
        }
        log.info("practice_gaps %s", json.dumps(record, ensure_ascii=False, separators=(",", ":")))

    # ---- 判分

    def check(self, request: CheckRequest) -> CheckResponse:
        entry = self._entries.get(request.problem_id)
        if entry is None or entry.reference is None:
            raise UnknownProblem(request.problem_id)
        if not accepts(entry.reference, request.answer.kind):
            raise WrongAnswerKind(request.answer.kind)
        problem_id = request.problem_id
        correct = judge(entry.reference, request.answer.value)
        is_choice = entry.reference.kind == "choice"
        # 记下这次作答（校准难度、看错的选项是不是被多数人选）；可能因此下架这道题，下架了这次就不计学情
        self._quality.record_check(
            problem_id,
            ai=problem_id in self._ai,
            correct=correct,
            predicted=request.predicted,
            choice=request.answer.value.strip() if is_choice else None,
            key=entry.reference.value if is_choice else None,
        )
        return CheckResponse(
            correct=correct,
            answer_label=answer_label(entry.reference, entry.problem.options),
            solution=entry.reference.analysis,
            kp=self._kp(problem_id),
            difficulty=self._difficulty.get(problem_id, entry.difficulty or 2),
            evidence=not self._quality.is_suspended(problem_id),
            origin="ai" if problem_id in self._ai else None,
        )

    # ---- 举报

    def report(self, problem_id: str, reason: str) -> ReportResult:
        """学生觉得这道题有问题（ai-protocol.md 4.11）。不同的令牌报两次就下架（quality.py）。"""
        if problem_id not in self._entries:
            raise UnknownProblem(problem_id)
        return self._quality.report(problem_id, reason, client_label.get())
