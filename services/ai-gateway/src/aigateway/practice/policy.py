"""AI 精准推题的策略（docs/product/04-learning-system.md 第 4、5 节）。

纯函数 + 固定种子：同样的学情、同样的种子，推出同样的一组；不碰模型、不碰网络、没有全局状态。
大模型只在离线给题打标签、讲题时用，**每次选题不用大模型**：快、省钱、能复现、能评测。

学情模型（v1）：每个知识点一个能力值 θ（对数几率）和证据量 n。题目难度 b 先用 3 档（−0.8 / 0 / +0.8）。
答对概率 P = σ(θ − b)；选择题有蒙对的可能，P = g + (1 − g)·σ(θ − b)，g = 0.25。

用真实题库模拟三种学生时发现的坑（都有测试）：
- 高年级的内容不该进默认推荐（七年级新生被推到九年级的"概率初步"）
- "没证据"不是"很弱"：缺口要乘置信度 n / (n + 2)，摸底只在当前年级里做
- 到期复习只进"复习"位，不当巩固的主角
- 卡点要多跳追溯，并算杠杆：补好地基能同时解开几个下游知识点
- "巩固"拆给前两名弱点交错着练；一组里同一道题只出现一次
"""

from __future__ import annotations

import hashlib
import math
import random
from collections import Counter
from collections.abc import Iterable, Mapping, Sequence
from dataclasses import dataclass, field

from ..content import KnowledgePoint
from ..protocol.practice import PlannedProblem, PracticeSet, Reason, SetKind

# ---------------------------------------------------------------- 常量

DIFFICULTY_B = {1: -0.8, 2: 0.0, 3: 0.8}
GUESS = {"choice": 0.25}
GRADE_RANK = {"grade7": 0, "grade8": 1, "grade9": 2}

# 目标预计答对率约 70%：b* = θ − 0.85
TARGET_LOGIT = 0.85
CHALLENGE_OFFSET = 0.9
MAX_PER_FAMILY = 2  # 同一个模板出的 AI 题，一组里最多几道（换了数还是同一种题）
MIN_EVIDENCED_WEAK = 0.6  # 前置里掌握度低于它、并且有证据的，算"地基不牢"
SECOND_FOCUS_RATIO = 0.6  # 第二名弱点的优先级至少是第一名的这么多，才一起练

DEFAULT_SIZE = {"mixed": 8, "challenge": 5, "chapter": 6, "diagnostic": 6}


def sigmoid(x: float) -> float:
    return 1 / (1 + math.exp(-x))


def success_probability(theta: float, difficulty: int, problem_type: str) -> float:
    p = sigmoid(theta - DIFFICULTY_B.get(difficulty, 0.0))
    guess = GUESS.get(problem_type, 0.0)
    return guess + (1 - guess) * p


def ideal_difficulty(theta: float, offset: float = 0.0) -> int:
    """离目标难度 b* = θ − 0.85（+ offset）最近的那一档；一样近取容易的。推题缺口日志用来数"偏离目标难度"的题。"""
    target = theta - TARGET_LOGIT + offset
    return min(DIFFICULTY_B, key=lambda d: (abs(DIFFICULTY_B[d] - target), d))


# ---------------------------------------------------------------- 数据


@dataclass(frozen=True)
class Item:
    """题库索引里的一行：只有推题要用的字段，没有题干（除了去重用的前缀）和答案。"""

    id: str
    kps: tuple[str, ...]
    difficulty: int
    type: str
    figures: bool
    stem_key: str
    grade: str
    # 细分知识点标签（只有「练这个细则」用，docs/tech/question-bank.md）：没有标签的题是 None 和空
    core: str | None = None
    uses: tuple[str, ...] = ()
    # 标签的 core 不在题库给的 kp 里（题库的 kp 标错）：细则练习不用这样的题
    mistagged: bool = False
    # "ai"：题池里 AI 出的、核验过的题（pool.py）。同一难度档题库的题先用；family 是出它的模板，一组里同一个模板最多两道
    origin: str = "bank"
    family: str | None = None
    # 解答要几年级（年级序号，GRADE_RANK）：用到的细则所在章里年级最高的；None 是不知道，不限
    required: int | None = None
    # 照着哪些错题出的（别的科目按需出题，docs/tech/multi-subject.md 6.5）：跟着错题推题时排在最前
    targets: tuple[str, ...] = ()


@dataclass(frozen=True)
class Student:
    grade: str
    mastery: Mapping[str, tuple[float, float]] = field(default_factory=dict)  # kp -> (θ, n)
    due: frozenset[str] = frozenset()
    seen: frozenset[str] = frozenset()
    # 最近做错、之后还没做对的题（只有别的科目带，docs/tech/multi-subject.md 6.5）
    wrong: frozenset[str] = frozenset()


class Graph:
    """知识图谱：节点、前置关系、祖先和后代。"""

    def __init__(self, points: Iterable[KnowledgePoint]) -> None:
        self.points = {p.id: p for p in points}
        self.order = list(self.points)  # 目录顺序（教材顺序）
        self._ancestors: dict[str, frozenset[str]] = {}
        self._descendants: dict[str, frozenset[str]] = {}

    def __contains__(self, kp: str) -> bool:
        return kp in self.points

    def grade_rank(self, kp: str) -> int:
        return GRADE_RANK.get(self.points[kp].grade or "", 1)

    def prerequisites(self, kp: str) -> tuple[str, ...]:
        return tuple(p for p in self.points[kp].prerequisites if p in self.points)

    def ancestors(self, kp: str) -> frozenset[str]:
        if kp not in self._ancestors:
            seen: set[str] = set()
            stack = list(self.prerequisites(kp))
            while stack:
                node = stack.pop()
                if node in seen or node == kp:  # 目录里万一有环，别死循环
                    continue
                seen.add(node)
                stack.extend(self.prerequisites(node))
            self._ancestors[kp] = frozenset(seen)
        return self._ancestors[kp]

    def descendants(self, kp: str) -> frozenset[str]:
        if kp not in self._descendants:
            self._descendants[kp] = frozenset(k for k in self.points if kp in self.ancestors(k))
        return self._descendants[kp]


def stem_key(stem: str) -> str:
    """去重用的题干前缀：去掉空白和标点，取前 14 个字符。"""
    kept = [c for c in stem if c.isalnum()]
    return "".join(kept[:14]).lower()


# ---------------------------------------------------------------- 学情视图


class _View:
    """一个学生在图谱上的学情：掌握度、置信度、先验。"""

    def __init__(self, graph: Graph, student: Student) -> None:
        self.graph = graph
        self.student = student
        self.grade_rank = GRADE_RANK.get(student.grade, 1)

    def prior(self, kp: str) -> float:
        rank = self.graph.grade_rank(kp)
        return 0.8 if rank < self.grade_rank else -0.4 if rank == self.grade_rank else -1.6

    def theta(self, kp: str) -> float:
        known = self.student.mastery.get(kp)
        return known[0] if known else self.prior(kp)

    def n(self, kp: str) -> float:
        known = self.student.mastery.get(kp)
        return known[1] if known else 0.0

    def mastery(self, kp: str) -> float:
        return sigmoid(self.theta(kp))

    def confidence(self, kp: str) -> float:
        n = self.n(kp)
        return n / (n + 2)

    def eligible(self, kp: str) -> bool:
        """只推当前年级和更低年级的知识点；预习是单独的入口。"""
        return self.graph.grade_rank(kp) <= self.grade_rank

    def percent(self, kp: str) -> int:
        return round(self.mastery(kp) * 100)

    def score(self, kp: str) -> float:
        m, c = self.mastery(kp), self.confidence(kp)
        deficit = max(0.0, 0.8 - m) * c  # 已知很弱才算缺口；没证据的不算
        # 杠杆：补好这个点，能同时帮到多少个有证据的、下游的、也偏弱的知识点。
        # 这个点自己也要有证据（≥ 2 次作答）才算"原因"：没练过的上游知识点只是"可能"，不能因为下游弱就被当成元凶
        leverage = (0.6 if self.n(kp) >= 2 else 0.0) * sum(
            max(0.0, 0.8 - self.mastery(d)) * self.confidence(d)
            for d in self.graph.descendants(kp)
            if self.eligible(d) and self.n(d) >= 2
        )
        in_current = self.graph.grade_rank(kp) == self.grade_rank or any(
            self.graph.grade_rank(d) == self.grade_rank and self.n(d) >= 2
            for d in self.graph.descendants(kp)
        )
        curriculum = 0.15 if in_current else 0.0
        explore = (
            0.20 * (1 - c) if self.graph.grade_rank(kp) == self.grade_rank else 0.0
        )  # 只在当前年级里摸底
        due = 0.5 if kp in self.student.due else 0.0
        return deficit + leverage + curriculum + explore + due

    def weak_ancestor(self, kp: str, has_problems: Mapping[str, bool]) -> str | None:
        """卡点：沿前置关系一路往回追，有证据证明偏弱的祖先里最弱的那个。"""
        weak = [
            a
            for a in self.graph.ancestors(kp)
            if self.n(a) >= 2 and self.mastery(a) < MIN_EVIDENCED_WEAK and has_problems.get(a)
        ]
        return min(weak, key=lambda a: (self.mastery(a), a)) if weak else None


# ---------------------------------------------------------------- 推题


class Recommender:
    def __init__(
        self,
        graph: Graph,
        items: Sequence[Item],
        blocked: Iterable[str] = (),
        *,
        diagnostic: bool = True,
    ) -> None:
        self.graph = graph
        self.blocked = frozenset(blocked)
        # 别的科目的题是按需出的（docs/tech/multi-subject.md 6.3），题池一开始很少：不出摸底小测，
        # 没有作答证据的混合组也照常按章挑（都是试探）
        self.diagnostic = diagnostic
        self.by_kp: dict[str, list[Item]] = {}
        for item in items:
            if item.id in self.blocked:
                continue
            for kp in item.kps:
                if kp in graph:
                    self.by_kp.setdefault(kp, []).append(item)
        self._has = {kp: bool(rows) for kp, rows in self.by_kp.items()}
        self._by_id = {item.id: item for item in items}  # 跟着错题推：错题在哪个细则

    # ---- 入口

    def recommend(
        self,
        student: Student,
        kinds: Sequence[SetKind],
        *,
        size: int | None = None,
        kp: str | None = None,
        skill: str | None = None,
        seed: int = 0,
    ) -> list[PracticeSet]:
        view = _View(self.graph, student)
        sets: list[PracticeSet] = []
        used: set[str] = set()  # 同一次请求里，几组之间也不重复
        for kind in dict.fromkeys(kinds):  # 去重，保持顺序
            # 细则只有 chapter 用；不练细则时随机数的种子和以前完全一样
            skill_here = skill if kind == "chapter" else None
            key = f"{seed}:{kind}:{kp}:{student.grade}" + (f":{skill_here}" if skill_here else "")
            rng = random.Random(key)
            wanted = size or DEFAULT_SIZE[kind]
            built = self._build(view, kind, wanted, kp, skill_here, rng, used, seed)
            if built is not None and built.problems:
                used.update(p.id for p in built.problems)
                sets.append(built)
        return sets

    def off_target(self, student: Student, pset: PracticeSet) -> int:
        """这一组里有几道题不在目标难度那一档（那一档没有没做过的题了，只好拿相邻的）。推题缺口日志用；
        摸底小测按固定难度出，不算。"""
        if pset.kind == "diagnostic":
            return 0
        view = _View(self.graph, student)
        return sum(
            1
            for p in pset.problems
            if p.difficulty
            != ideal_difficulty(
                view.theta(p.focus_kp), CHALLENGE_OFFSET if p.role == "challenge" else 0.0
            )
        )

    def _build(
        self,
        view: _View,
        kind: SetKind,
        size: int,
        kp: str | None,
        skill: str | None,
        rng: random.Random,
        used: set[str],
        seed: int,
    ) -> PracticeSet | None:
        if kind == "diagnostic":
            return self._diagnostic(view, size, rng, used, kind) if self.diagnostic else None
        if kind == "mixed" and not view.student.mastery and self.diagnostic:
            # 一点作答证据都没有：先摸底，而不是假装知道他的弱点
            return self._diagnostic(view, min(size, DEFAULT_SIZE["diagnostic"]), rng, used, kind)
        if kind == "mixed":
            return self._mixed(view, size, rng, used, seed)
        if kind == "challenge":
            return self._challenge(view, size, rng, used)
        if kind == "chapter" and kp is not None and kp in self.graph and self._has.get(kp):
            return self._chapter(view, kp, size, rng, used, skill)
        return None

    # ---- 选题

    def _pick(
        self,
        view: _View,
        kp: str,
        count: int,
        rng: random.Random,
        avoid: set[str],
        *,
        offset: float = 0.0,
        difficulty: int | None = None,
        tiers: Sequence[Sequence[Item]] | None = None,
    ) -> list[Item]:
        """难度使预测答对率接近 70%：b* = θ − 0.85（+ offset）。

        `tiers` 给了就分层选：前一层的题排在后一层前面，每一层里面仍然按难度挑；
        默认只有一层，就是这个知识点的全部题（学生在这个知识点上有错题时按 `_weak_tiers` 分层）。
        """
        if count <= 0:
            return []
        if tiers is None:
            tiers = self._weak_tiers(view, kp)
        # 不推超出年级的题：解答要几年级不能高于学生的年级；练某一章时取学生年级和这一章年级里高的那个
        # （自己点开高年级的章预习照常有题，docs/tech/ai-item-generation.md 1.9）
        ceiling = max(view.grade_rank, self.graph.grade_rank(kp))
        target = view.theta(kp) - TARGET_LOGIT + offset
        if difficulty is not None:
            target = DIFFICULTY_B[difficulty]
        pool: list[Item] = []
        layer: dict[str, int] = {}  # 题号 → 在第几层
        for depth, tier in enumerate(tiers if tiers is not None else (self.by_kp.get(kp, ()),)):
            rows = [
                it
                for it in tier
                if it.id not in view.student.seen
                and it.id not in avoid
                and it.id not in layer
                and (it.required is None or it.required <= ceiling)
            ]
            rng.shuffle(rows)  # 同样"合适"的题随机排，换一组（换种子）就换一批
            # 同一难度档题库的题排在 AI 题前面：AI 题只在这一档的题库题用完时才出现
            rows.sort(
                key=lambda it: (
                    abs(DIFFICULTY_B.get(it.difficulty, 0.0) - target),
                    it.origin == "ai",
                )
            )
            pool.extend(rows)
            layer.update((it.id, depth) for it in rows)
        chosen: list[Item] = []
        stems: set[str] = set()
        figures = 0
        # 一组里带图的题最多一半（带图不带图交替）。分层选题（练这个细则）时，前几层是细则自己的题：
        # 因为这条上限先放下的带图细则题，排在最后一层（整章补满用）前面补上——几何细则的题几乎都带图，
        # 不能因为交替就拿整章的题顶掉它们（docs/tech/ai-item-generation.md 1.4）
        last = len(tiers) - 1 if tiers is not None else 0
        held: list[Item] = []
        flushed = tiers is None
        families: Counter[str] = Counter()  # 这一次选题里每个模板已经出了几道 AI 题

        def add(it: Item) -> None:
            nonlocal figures
            chosen.append(it)
            stems.add(it.stem_key)
            figures += it.figures
            if it.family is not None:
                families[it.family] += 1

        def capped(it: Item) -> bool:
            return it.family is not None and families[it.family] >= MAX_PER_FAMILY

        def flush() -> None:
            for it in held:
                if len(chosen) == count:
                    return
                if it.stem_key not in stems and not capped(it):
                    add(it)

        for it in pool:
            if not flushed and layer[it.id] == last:
                flushed = True
                flush()
            if len(chosen) == count:
                break
            if it.stem_key in stems or capped(it):
                continue
            if it.figures and figures >= max(1, count // 2):
                if not flushed:
                    held.append(it)
                continue
            add(it)
        if not flushed:  # 没有走到最后一层（这一章别的题都做过了）：放下的细则题照样补上
            flush()
        # 题型搭配：一组里至少想有一道非选择题（分层选题时，换进来的题不能比被换掉的那道层更靠后：
        # 为了搭配题型把细则的题换成整章的题，不值得）
        if count >= 4 and chosen and all(it.type == "choice" for it in chosen):
            kept = Counter(i.family for i in chosen[:-1] if i.family is not None)
            extra = next(
                (
                    it
                    for it in pool
                    if it.type != "choice"
                    and it not in chosen
                    and it.stem_key not in stems
                    and layer[it.id] <= layer[chosen[-1].id]
                    and abs(DIFFICULTY_B.get(it.difficulty, 0.0) - target) <= 1.0
                    and (it.family is None or kept[it.family] < MAX_PER_FAMILY)
                ),
                None,
            )
            if extra is not None:
                chosen[-1] = extra
        avoid.update(it.id for it in chosen)
        return chosen

    # ---- 几种组

    def _mixed(
        self, view: _View, size: int, rng: random.Random, used: set[str], seed: int
    ) -> PracticeSet | None:
        cands = [kp for kp in self.graph.order if view.eligible(kp) and self._has.get(kp)]
        if not cands:
            return None
        ranked = sorted(cands, key=lambda k: (-view.score(k), k))
        due = view.student.due
        focus_pool = [k for k in ranked if k not in due] or ranked
        # 「换一组」（种子加一）：重点在前三名弱点里轮着来，不会一直是同一个
        top = focus_pool[seed % min(3, len(focus_pool))]
        weak = view.weak_ancestor(top, self._has)
        focus = weak or top
        avoid: set[str] = set(used)
        parts: list[_Part] = []

        second_pool = [
            k
            for k in focus_pool
            if k not in (top, focus) and view.score(k) >= SECOND_FOCUS_RATIO * view.score(top)
        ]
        second = None
        if second_pool:
            second = view.weak_ancestor(second_pool[0], self._has) or second_pool[0]
            if second == focus:
                second = None
        n_focus = max(2, round(size * 0.6))
        second_count = 2 if second is not None and n_focus >= 4 else 0

        focus_role = "prerequisite" if weak else ("probe" if view.n(focus) == 0 else "focus")
        parts.append(
            _Part(focus_role, focus, self._pick(view, focus, n_focus - second_count, rng, avoid))
        )
        if second is not None and second_count:
            role = "probe" if view.n(second) == 0 else "focus"
            parts.append(_Part(role, second, self._pick(view, second, second_count, rng, avoid)))
        for kp in [k for k in ranked if k in due and k != focus][:2]:
            parts.append(_Part("review", kp, self._pick(view, kp, 1, rng, avoid)))
        stable = [k for k in cands if view.n(k) >= 4 and view.mastery(k) >= 0.8]
        if stable and sum(len(p.items) for p in parts) < size:
            kp = max(stable, key=lambda k: (self.graph.grade_rank(k), view.mastery(k), k))
            parts.append(
                _Part("challenge", kp, self._pick(view, kp, 1, rng, avoid, offset=CHALLENGE_OFFSET))
            )
        # 补位：先用这一组里还没出现的知识点（每个最多 2 题，交错着练），还不够再从已有的里补
        for repeat in (False, True):
            for kp in ranked:
                have = sum(len(p.items) for p in parts)
                if have >= size:
                    break
                if kp in due or (not repeat and any(p.kp == kp for p in parts)):
                    continue
                if not repeat and view.n(kp) >= 4 and view.mastery(kp) >= 0.8:
                    continue  # 已经很稳的点不拿来"巩固"：挑战位已经管它了
                role = "probe" if view.n(kp) == 0 else "focus"
                count = size - have if repeat else min(2, size - have)
                parts.append(_Part(role, kp, self._pick(view, kp, count, rng, avoid)))
        return self._finish("mixed", view, parts, size, top=top, seed_key=f"mixed{size}")

    def _challenge(
        self, view: _View, size: int, rng: random.Random, used: set[str]
    ) -> PracticeSet | None:
        stable = [
            k
            for k in self.graph.order
            if view.eligible(k) and self._has.get(k) and view.n(k) >= 3 and view.mastery(k) >= 0.7
        ]
        if not stable:
            return None
        stable.sort(key=lambda k: (-self.graph.grade_rank(k), -view.mastery(k), k))
        avoid: set[str] = set(used)
        first = stable[0]
        parts = [
            _Part(
                "challenge",
                first,
                self._pick(
                    view,
                    first,
                    size - 2 if len(stable) > 1 else size,
                    rng,
                    avoid,
                    offset=CHALLENGE_OFFSET,
                ),
            )
        ]
        if len(stable) > 1:
            parts.append(
                _Part(
                    "challenge",
                    stable[1],
                    self._pick(view, stable[1], 2, rng, avoid, offset=CHALLENGE_OFFSET),
                )
            )
        return self._finish("challenge", view, parts, size, top=first, seed_key=f"challenge{size}")

    def _weak_tiers(self, view: _View, kp: str) -> list[list[Item]] | None:
        """跟着错题推（别的科目，docs/tech/multi-subject.md 6.5）：这个知识点的题分三层——照着这些错题出的、
        错题所在细则的别的题、其余的（补满）。学生在这个知识点上没有错题就是 None：只有一层，和以前一样。"""
        wrong = view.student.wrong
        if not wrong:
            return None
        rows = self.by_kp.get(kp, [])
        missed = {
            self._by_id[w].core for w in wrong if w in self._by_id and kp in self._by_id[w].kps
        } - {None}
        targeted = [it for it in rows if wrong.intersection(it.targets)]
        if not targeted and not missed:
            return None
        return [targeted, [it for it in rows if it.core in missed], rows]

    def _skill_tiers(
        self, kp: str, skill: str | None
    ) -> tuple[list[list[Item]], frozenset[str]] | None:
        """「练这个细则」：这一章的题分三层——主要考它的、解答里用到它的、其余的（整章补满用）。

        细则要属于这一章；题库 kp 标错的题（标签的 core 不在它的 kp 里）不用；
        这一章里没有一道题标着它就返回 None，按整章选题。
        """
        if skill is None or not skill.startswith(f"{kp}."):
            return None
        usable = [it for it in self.by_kp.get(kp, ()) if not it.mistagged]
        core = [it for it in usable if it.core == skill]
        uses = [it for it in usable if it.core != skill and skill in it.uses]
        if not core and not uses:
            return None
        return [core, uses, usable], frozenset(it.id for it in (*core, *uses))

    def _chapter(
        self,
        view: _View,
        kp: str,
        size: int,
        rng: random.Random,
        used: set[str],
        skill: str | None = None,
    ) -> PracticeSet | None:
        avoid: set[str] = set(used)
        role = "probe" if view.n(kp) == 0 else "focus"
        tagged = self._skill_tiers(kp, skill)
        tiers, matched_ids = tagged if tagged is not None else (None, frozenset[str]())
        items = self._pick(view, kp, size, rng, avoid, tiers=tiers)
        matched = sum(1 for it in items if it.id in matched_ids)
        # 标着这个细则的题都做过了（或被别的组占了）：这一组只剩整章的题，不假装是细则的组
        skill_set = matched > 0
        seed_key = f"chapter{kp}{skill if skill_set else ''}{size}"
        pset = self._finish(
            "chapter", view, [_Part(role, kp, items)], size, top=kp, seed_key=seed_key
        )
        if pset is None:
            return None
        if skill_set:
            pset = pset.model_copy(
                update={
                    "skill": skill,
                    "skill_matched": sum(1 for p in pset.problems if p.id in matched_ids),
                    "reasons": [Reason(code="skill", kp=kp, skill=skill, mastery=view.percent(kp))],
                }
            )
        # 这个点的地基不牢：不改变这组题，只在理由里提醒"先补地基更划算"
        weak = view.weak_ancestor(kp, self._has)
        if weak is not None:
            reasons = [
                *pset.reasons,
                Reason(
                    code="prerequisite",
                    kp=weak,
                    mastery=view.percent(weak),
                    other_kp=kp,
                    other_mastery=view.percent(kp),
                ),
            ]
            return pset.model_copy(update={"reasons": reasons})
        return pset

    def _diagnostic(
        self,
        view: _View,
        size: int,
        rng: random.Random,
        used: set[str],
        kind: SetKind,
    ) -> PracticeSet | None:
        """冷启动摸底：当前年级前几章，每章 1 题（前两题易一点，后面居中）。"""
        grade_rank = view.grade_rank
        kps = [
            k
            for k in self.graph.order
            if self.graph.grade_rank(k) == grade_rank and self._has.get(k)
        ]
        if not kps:  # 当前年级没有题：退而求其次，用更低年级的
            kps = [k for k in self.graph.order if view.eligible(k) and self._has.get(k)]
        avoid: set[str] = set(used)
        parts: list[_Part] = []
        for i, kp in enumerate(kps[:size]):
            items = self._pick(view, kp, 1, rng, avoid, difficulty=1 if i < 2 else 2)
            parts.append(_Part("probe", kp, items))
        pset = self._finish(kind, view, parts, size, top=kps[0] if kps else "", seed_key="diag")
        if pset is None:
            return None
        reasons = [Reason(code="diagnostic")]
        return pset.model_copy(update={"reasons": reasons, "kind": "diagnostic"})

    # ---- 收尾：理由、预计答对率、稳定的组编号

    def _finish(
        self,
        kind: SetKind,
        view: _View,
        parts: list[_Part],
        size: int,
        *,
        top: str,
        seed_key: str,
    ) -> PracticeSet | None:
        planned: list[PlannedProblem] = []
        reasons: list[Reason] = []
        seen_reason: set[tuple[str, str]] = set()
        for part in parts:
            added = 0
            for it in part.items:
                if len(planned) >= size:
                    break
                added += 1
                planned.append(
                    PlannedProblem(
                        id=it.id,
                        kp=list(it.kps),
                        focus_kp=part.kp,
                        difficulty=it.difficulty,
                        type=it.type,  # type: ignore[arg-type]
                        figures=it.figures,
                        role=part.role,  # type: ignore[arg-type]
                        predicted=round(
                            success_probability(view.theta(part.kp), it.difficulty, it.type), 3
                        ),
                        origin="ai" if it.origin == "ai" else None,
                    )
                )
            if not added:
                continue
            key = (part.role, part.kp)
            if key in seen_reason:
                continue
            seen_reason.add(key)
            reasons.append(self._reason(view, part, top))
        if not planned:
            return None
        digest = hashlib.sha1(f"{seed_key}:{','.join(p.id for p in planned)}".encode()).hexdigest()[
            :12
        ]
        return PracticeSet(
            id=f"set_{digest}",
            kind=kind,
            focus_kp=parts[0].kp if parts else top,
            predicted_success=round(sum(p.predicted for p in planned) / len(planned), 3),
            reasons=reasons,
            problems=planned,
        )

    def _reason(self, view: _View, part: _Part, top: str) -> Reason:
        percent = view.percent(part.kp)
        match part.role:
            case "prerequisite":
                return Reason(
                    code="prerequisite",
                    kp=part.kp,
                    mastery=percent,
                    other_kp=top,
                    other_mastery=view.percent(top),
                )
            case "probe":
                return Reason(code="probe", kp=part.kp)
            case "review":
                return Reason(code="review", kp=part.kp, mastery=percent)
            case "challenge":
                return Reason(code="challenge", kp=part.kp, mastery=percent)
            case _:
                return Reason(code="weak", kp=part.kp, mastery=percent)


@dataclass
class _Part:
    role: str
    kp: str
    items: list[Item]
