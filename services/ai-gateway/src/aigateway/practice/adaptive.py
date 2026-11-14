"""逐题推题（AI 精准学第一版，docs/tech/adaptive-practice.md 第 12 节，ai-protocol.md 4.11「逐题推题」）。

每答一题，客户端把细则的最新学情发过来，这里选下一题，或者说这一组该停了。纯函数 + 固定种子，不调模型、不碰网络。
照阶段 3 仿真验证过的逐题原型写（docs/tech/adaptive-practice/scripts/sim_policy.py 的 run_p1，Elo 估计器那一版）：
- 只在这个细则的题里选（先 core 后 uses）；不出做过的题、和做过的题同一组（题干加选项只差数字）的题、超出年级的题
- 预计答对率在 [0.45, 0.9] 的才合格；离 0.7 越近越好，非选择题优先，前 3 名按 softmax 抽一道
- 不凑数：没有合格的题就停（too_hard / exhausted）；剩下的都太容易时出最难的一道确认（confirm）
- 停：有把握、空转、做满（elo.mastered / elo.spinning）
"""

from __future__ import annotations

import math
import random
import re
import unicodedata
from collections.abc import Iterable, Mapping, Sequence
from dataclasses import dataclass
from typing import Literal

from .calibration import ItemDifficulty
from .elo import BAND, TARGET, Observation, mastered, predict, prior, spinning
from .policy import GRADE_RANK, Graph, Item
from .skill_tags import chapter_of

POLICY_VERSION = "v2.0"
# 细则够不够开逐题模式：去掉重复和只换了数字的，至少 10 组（练到掌握的 90% 分位约 8 道 + 复习 2 道）
MIN_GROUPS = 10
DEFAULT_SIZE = 6
TOP_K = 3
TEMPERATURE = 0.05
NON_CHOICE_BONUS = 0.05

Action = Literal["item", "stop", "unsupported"]
StopReason = Literal["mastered", "spinning", "too_hard", "exhausted", "size"]
PickReason = Literal["skill", "confirm"]


def group_key(stem: str, options: Iterable[str] = ()) -> str:
    """同一组：题干加选项规范化（NFKC、只留字母和数字、小写）以后把数字换成 #，一样的算一组。
    完全重复收录的题、只换了数字的题都落在同一组里。"""
    text = unicodedata.normalize("NFKC", "|".join([stem, *options]))
    kept = "".join(c for c in text if c.isalnum() or c == "|").lower()
    return re.sub(r"\d+", "#", kept)


@dataclass(frozen=True)
class SkillState:
    theta: float
    n: float = 0.0
    recent: tuple[Observation, ...] = ()


@dataclass(frozen=True)
class NextQuery:
    grade: str
    kp: str
    skill: str
    skills: Mapping[str, SkillState]
    seen: frozenset[str] = frozenset()
    done: tuple[str, ...] = ()
    size: int = DEFAULT_SIZE
    seed: int = 0


@dataclass(frozen=True)
class Candidate:
    item: Item
    p: float  # 预计答对率
    b: float  # 题目难度（校准过的，没校准过是 3 档的初值）
    theta: float  # θ̄：这道题各细则能力值的平均


@dataclass(frozen=True)
class Decision:
    action: Action
    candidate: Candidate | None = None
    reason: PickReason | None = None
    stop: StopReason | None = None
    probability: float | None = None  # 这道题被抽中的概率（以后做离策略评估用）
    ranked: tuple[Candidate, ...] = ()  # 排在前面的几道候选（记日志用）


def skills_of(item: Item) -> tuple[str, ...]:
    return tuple(dict.fromkeys(s for s in (item.core, *item.uses) if s))


def score(candidate: Candidate) -> float:
    bonus = NON_CHOICE_BONUS if candidate.item.type != "choice" else 0.0
    return -abs(candidate.p - TARGET) + bonus


class AdaptivePolicy:
    def __init__(
        self,
        graph: Graph,
        items: Sequence[Item],
        groups: Mapping[str, str],
        difficulty: ItemDifficulty,
    ) -> None:
        self.graph = graph
        self.groups = dict(groups)
        self.difficulty = difficulty
        by_skill: dict[str, dict[str, Item]] = {}  # 细则 -> 题（core 在前，uses 在后，不重复）
        for item in items:
            if item.core and not item.mistagged:
                by_skill.setdefault(item.core, {})[item.id] = item
        for item in items:
            if item.mistagged:
                continue
            for skill in item.uses:
                by_skill.setdefault(skill, {}).setdefault(item.id, item)
        self.by_skill = {skill: list(rows.values()) for skill, rows in by_skill.items()}
        self._eligible: dict[tuple[str, int], bool] = {}

    def group_of(self, item_id: str) -> str:
        return self.groups.get(item_id, item_id)

    def ceiling(self, grade: str, kp: str) -> int:
        """超出年级的题不出：和 recommend 同一条规则，练某一章时取学生年级和这一章年级里高的那个。"""
        return max(GRADE_RANK.get(grade, 1), self.graph.grade_rank(kp))

    def eligible(self, skill: str, ceiling: int) -> bool:
        key = (skill, ceiling)
        if key not in self._eligible:
            groups = {
                self.group_of(item.id)
                for item in self.by_skill.get(skill, ())
                if item.required is None or item.required <= ceiling
            }
            self._eligible[key] = len(groups) >= MIN_GROUPS
        return self._eligible[key]

    def supported(self, grade: str) -> list[str]:
        """这个年级能开逐题模式的细则（统计、测试用）。"""
        rank = GRADE_RANK.get(grade, 1)
        return sorted(
            skill
            for skill in self.by_skill
            if chapter_of(skill) in self.graph
            and self.graph.grade_rank(chapter_of(skill)) <= rank
            and self.eligible(skill, self.ceiling(grade, chapter_of(skill)))
        )

    def _theta(self, query: NextQuery, skill: str, student_rank: int) -> float:
        state = query.skills.get(skill)
        if state is not None:
            return state.theta
        chapter = chapter_of(skill)
        point = self.graph.grade_rank(chapter) if chapter in self.graph else student_rank
        return prior(student_rank, point)

    def next(self, query: NextQuery, suspended: frozenset[str] = frozenset()) -> Decision:
        skill, kp = query.skill, query.kp
        if kp not in self.graph or chapter_of(skill) != kp or skill not in self.by_skill:
            return Decision("unsupported")
        ceiling = self.ceiling(query.grade, kp)
        if not self.eligible(skill, ceiling):
            return Decision("unsupported")
        student_rank = GRADE_RANK.get(query.grade, 1)
        state = query.skills.get(skill) or SkillState(self._theta(query, skill, student_rank))
        if len(query.done) >= query.size:
            return Decision("stop", stop="size")
        if mastered(state.theta, state.recent):
            return Decision("stop", stop="mastered")
        if spinning(state.theta, state.recent):
            return Decision("stop", stop="spinning")

        seen = query.seen | frozenset(query.done)
        seen_groups = {self.group_of(i) for i in seen}
        candidates: list[Candidate] = []
        for item in self.by_skill[skill]:
            if item.id in seen or item.id in suspended or self.group_of(item.id) in seen_groups:
                continue
            if item.required is not None and item.required > ceiling:
                continue
            skills = skills_of(item)
            theta = sum(self._theta(query, s, student_rank) for s in skills) / len(skills)
            b = self.difficulty.b(item.id, item.difficulty)
            candidates.append(Candidate(item, predict(theta, b, item.type), b, theta))
        if not candidates:
            return Decision("stop", stop="exhausted")

        low, high = BAND
        fitting = [c for c in candidates if low <= c.p <= high]
        if fitting:
            ranked = sorted(fitting, key=lambda c: (-score(c), c.item.id))
            top = ranked[:TOP_K]
            best = score(top[0])
            weights = [math.exp((score(c) - best) / TEMPERATURE) for c in top]
            rng = random.Random(f"{query.seed}:{skill}:{len(query.done)}")
            pick = rng.choices(range(len(top)), weights=weights)[0]
            return Decision(
                "item",
                candidate=top[pick],
                reason="skill",
                probability=weights[pick] / sum(weights),
                ranked=tuple(ranked[:5]),
            )
        easy = [c for c in candidates if c.p > high]
        if easy:  # 剩下的对他都太容易，还没有把握：出最难的一道确认一下（不是凑数）
            ranked = sorted(easy, key=lambda c: (c.p, c.item.type == "choice", c.item.id))
            return Decision(
                "item",
                candidate=ranked[0],
                reason="confirm",
                probability=1.0,
                ranked=tuple(ranked[:5]),
            )
        ranked = sorted(candidates, key=lambda c: (-c.p, c.item.id))
        return Decision("stop", stop="too_hard", ranked=tuple(ranked[:5]))
