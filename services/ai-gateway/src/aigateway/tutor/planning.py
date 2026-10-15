"""备课服务：生成讲题脚本、核对答案、缓存、预热（docs/tech/ai-gateway.md 5.2、5.6、5.8）。

- 同一道题（同年级，题干和选项一字不差）备过课就存起来：别的学生拍到同一题直接用，没有等待也没有成本
- 正在备课的题再有人要，共用同一次备课，不重复调模型；备课任务不跟着某个会话取消
- 题库里有标准答案的题：备课时最终答案必须和标准答案一致；备课交出去之后，另起一次**不带标准答案**的
  独立求解，和标准答案对不上就记入复核队列（`reference_suspect`），不提醒学生，也不拖慢讲题——
  备课提示逼着模型和标准答案一致，标准答案万一错了，备课自己发现不了
- 没有标准答案的题：备课和独立求解同时跑，两个答案对不上就标记"没把握"
- 对不上、或者备课失败的题，写进人工复核队列
"""

from __future__ import annotations

import asyncio
import hashlib
import json
import logging
import math
import os
import re
import time
import unicodedata
from collections import Counter, OrderedDict
from collections.abc import Sequence
from dataclasses import dataclass, replace
from pathlib import Path
from typing import Any
from weakref import WeakKeyDictionary

from ..bank import Reference
from ..figures import FigureLibrary
from ..harness import Harness, Trace
from ..harness.execution import execution_scope
from ..harness.progress import ProgressJournal, observe_progress
from ..harness.tools.mathtools import MathError, equivalent
from ..ops import ReviewLog
from ..protocol.base import Grade
from ..protocol.problem import Problem, ProblemOption
from ..protocol.tutor import TutorContext
from .answers import parse_student_number
from .skills import (
    PLAN_SKILL,
    SOLVE_SKILL,
    LessonPlan,
    PlanInput,
    ReferenceInfo,
    SolveResult,
    subquestion_count,
)

log = logging.getLogger(__name__)

# 改了备课的提示词、脚本结构或校验规则就加一：旧缓存自动失效
PLAN_VERSION = "6"
# 没把握的备课结果只缓存一天：它可能是错的，不该让所有学生长期用着
UNCERTAIN_TTL_DAYS = 1


@dataclass(frozen=True)
class PreparedPlan:
    plan: LessonPlan
    uncertain: bool = False


def _canon(text: str) -> str:
    return re.sub(r"\s+", " ", unicodedata.normalize("NFKC", text)).strip()


def plan_key(problem: Problem, grade: str, context: TutorContext | None = None) -> str:
    """缓存键：年级 + 题干 + 选项 + 配图，一字不差才算同一题（数字差一位就是另一道题）。

    配图要算：只有题干"如图，求∠1"、图不同的是两道题。题库的图地址固定，所以同一道题可以共用备课；
    识题裁出的图每次地址都不同，不会跨照片共用（看不到图的内容，没法判断是不是同一张）。"""
    options = "|".join(f"{o.key.lower()}={_canon(o.text)}" for o in problem.options)
    figures = "|".join(f.url or f.id for f in problem.figures)
    raw = f"{PLAN_VERSION}|{grade}|{_canon(problem.stem)}|{options}"
    if figures:
        raw += f"|fig:{figures}"
    background = (
        TutorContext.model_validate(context.to_wire())
        if context
        else TutorContext(grade=Grade(grade))
    )
    raw += json.dumps(
        background.model_dump(
            mode="json",
            exclude={"initial_attempt", "teaching_policy_version", "practice_hints_used"},
        ),
        sort_keys=True,
        ensure_ascii=False,
    )
    return hashlib.sha256(raw.encode()).hexdigest()[:24]


# ---------------------------------------------------------------- 缓存


class PlanCache:
    """内存（最近用过的若干条）+ 磁盘（DATA_DIR/plans，重启后还在）。"""

    def __init__(
        self,
        directory: Path | None = None,
        *,
        ttl_days: int = 30,
        memory_items: int = 500,
        now: Any = time.time,
    ) -> None:
        self._dir = directory
        self._ttl_s = ttl_days * 86400
        self._memory_items = memory_items
        self._now = now
        self._memory: OrderedDict[str, tuple[float, PreparedPlan]] = OrderedDict()
        self.hits = 0
        self.misses = 0
        self._sweep()

    def get(self, key: str) -> PreparedPlan | None:
        item = self._memory.get(key)
        if item is None:
            item = self._read(key)
        if item is None or self._expired(*item):
            self._memory.pop(key, None)
            self.misses += 1
            return None
        self._memory[key] = item
        self._memory.move_to_end(key)
        self.hits += 1
        return item[1]

    def peek(self, key: str) -> PreparedPlan | None:
        """看一眼：不算命中，不改变最近使用的顺序。"""
        item = self._memory.get(key) or self._read(key)
        return None if item is None or self._expired(*item) else item[1]

    def put(self, key: str, prepared: PreparedPlan) -> None:
        created = self._now()
        self._memory[key] = (created, prepared)
        self._memory.move_to_end(key)
        while len(self._memory) > self._memory_items:
            self._memory.popitem(last=False)
        self._write(key, created, prepared)

    def stats(self) -> dict[str, int]:
        disk = len(list(self._dir.glob("*.json"))) if self._dir and self._dir.is_dir() else 0
        return {
            "memory": len(self._memory),
            "disk": disk,
            "hits": self.hits,
            "misses": self.misses,
        }

    # ------------------------------------------------------------ 内部

    def _expired(self, created: float, prepared: PreparedPlan) -> bool:
        ttl = min(self._ttl_s, UNCERTAIN_TTL_DAYS * 86400) if prepared.uncertain else self._ttl_s
        return self._now() - created > ttl

    def _path(self, key: str) -> Path | None:
        return None if self._dir is None else self._dir / f"{key}.json"

    def _read(self, key: str) -> tuple[float, PreparedPlan] | None:
        path = self._path(key)
        if path is None or not path.exists():
            return None
        try:
            data = json.loads(path.read_text("utf-8"))
            if data["v"] != PLAN_VERSION:
                return None
            return data["t"], PreparedPlan(
                LessonPlan.model_validate(data["plan"]), bool(data["uncertain"])
            )
        except (OSError, ValueError, KeyError) as error:
            log.warning("ignore unreadable plan cache %s: %s", path.name, str(error)[:100])
            return None

    def _write(self, key: str, created: float, prepared: PreparedPlan) -> None:
        path = self._path(key)
        if path is None:
            return
        data = {
            "v": PLAN_VERSION,
            "t": created,
            "uncertain": prepared.uncertain,
            "plan": prepared.plan.model_dump(mode="json"),
        }
        try:
            path.parent.mkdir(parents=True, exist_ok=True)
            temp = path.with_suffix(".tmp")
            temp.write_text(json.dumps(data, ensure_ascii=False), "utf-8")
            os.replace(temp, path)
        except OSError as error:
            log.warning("could not write plan cache: %s", error)

    def _sweep(self) -> None:
        """启动时清掉过期的、旧版本的缓存文件。"""
        if self._dir is None or not self._dir.is_dir():
            return
        for path in self._dir.glob("*.json"):
            item = self._read(path.stem)
            if item is None or self._expired(*item):
                path.unlink(missing_ok=True)


# ---------------------------------------------------------------- 核对答案


def _equal(a: str, b: str) -> bool:
    try:
        return equivalent(a, b)
    except MathError:
        return a.strip() == b.strip()


_DEGREE_TAIL = re.compile(r"\s*(?:\^\s*\{?\s*\\circ\s*\}?|\\degree|°)\s*$")


def _bare(value: str) -> str:
    """去掉 $、结尾的单位（"160 元"、"50°"）和 "x=" 这样的前缀，只留答案本身。"""
    text = value.strip().strip("$").strip()
    text = re.sub(r"[一-鿿。.\s]+$", "", text)
    text = _DEGREE_TAIL.sub("", text)
    left, sep, right = text.partition("=")
    if sep and re.fullmatch(r"[a-zA-Z]", left.strip()) and "=" not in right:
        return right.strip()
    return text


def _choice_key(value: str, options: Sequence[ProblemOption]) -> str | None:
    """选择题的答案归成选项 key：写的是字母就是它；写的是数值，找和它相等的选项。"""
    if not options:
        return None
    if re.fullmatch(r"[A-Fa-f]", value.strip()):
        return value.strip().lower()
    for option in options:
        if _equal(_bare(value), _bare(option.text)):
            return option.key.lower()
    return None


def answers_agree(a: str, b: str, options: Sequence[ProblemOption] = ()) -> bool:
    """两个最终答案是不是同一个：数值 / 式子按 SymPy 判等；选择题归成选项 key 再比。"""
    key_a, key_b = _choice_key(a, options), _choice_key(b, options)
    if key_a is not None and key_b is not None:
        return key_a == key_b
    left, right = parse_student_number(a), parse_student_number(b)
    if left is not None and right is not None:
        return math.isclose(left, right, rel_tol=1e-9, abs_tol=1e-9)
    return _equal(_bare(a), _bare(b))


def final_answer_of(plan: LessonPlan, options: Sequence[ProblemOption] = ()) -> str | None:
    """备课结果的最终答案：优先用 final_value，没写就取最后一步的答案（文字题取不到）。

    题目本身不是选择题（没有 options），而备课把最后一步做成了"在几个答案里选一个"时，模型有时把
    final_value 写成选中的**选项字母**（`c`）而不是答案本身（`2/5`）：换成选中选项的内容再去比，
    不然和标准答案永远对不上，白白标成"没把握"。"""
    if plan.final_values:
        return json.dumps(plan.final_values, ensure_ascii=False)
    if plan.final_value and plan.final_value.strip():
        value = plan.final_value.strip()
    else:
        last = plan.steps[-1].answer
        if last.kind == "text" or not last.value.strip():
            return None
        value = last.value.strip()
    if not options and len(value) == 1 and value.isalpha():
        last = plan.steps[-1].answer
        if last.kind == "choice":
            for choice in last.choices:
                if choice.key.strip().lower() == value.lower() and choice.text.strip():
                    return choice.text.strip()
    return value


def matches_reference(
    plan: LessonPlan, reference: Reference, options: Sequence[ProblemOption]
) -> bool:
    final = final_answer_of(plan, options)
    if final is None:
        return False
    if reference.kind == "number":
        actual, expected = parse_student_number(final), parse_student_number(reference.value)
        return (
            actual is not None
            and expected is not None
            and math.isclose(actual, expected, rel_tol=1e-9, abs_tol=1e-9)
        )
    if reference.kind == "choice":
        return _choice_key(final, options) == reference.value.strip().lower()
    return answers_agree(final, reference.value, options)


def solutions_disagree(
    plan: LessonPlan, solved: SolveResult | BaseException, options: Sequence[ProblemOption] = ()
) -> bool:
    if plan.final_values or (not isinstance(solved, BaseException) and solved.final_values):
        if isinstance(solved, BaseException):
            return True
        return not (
            plan.final_values
            and solved.final_values
            and len(plan.final_values) == len(solved.final_values)
            and all(
                answers_agree(a, b)
                for a, b in zip(plan.final_values, solved.final_values, strict=True)
            )
        )
    final = final_answer_of(plan, options)
    if isinstance(solved, BaseException) or final is None or not solved.final_value:
        return False
    return not answers_agree(final, solved.final_value, options)


# ---------------------------------------------------------------- 提问里有没有说漏答案

_NUMBER = re.compile(r"-?\d+(?:\.\d+)?")


def _numbers(text: str) -> set[str]:
    """文字里的数；只有一位的不算（"2"太容易和系数、个数混在一起，误报太多）。"""
    return {n for n in _NUMBER.findall(text) if len(re.sub(r"\D", "", n)) >= 2}


@dataclass(frozen=True)
class Leak:
    step: int  # 第几步（从 1 起）
    numbers: tuple[str, ...]
    question: str


def find_leaks(plan: LessonPlan, problem: Problem) -> list[Leak]:
    """某一步的提问里，把学生还没算出来的数值答案说出来了：这一步的答案，或者最终答案。

    只看数值 / 式子类的答案（选择题的"哪个选项对"没法靠数字判断），而且只算题面（题干和选项）里
    本来没有的数；前面几步学生已经答出来的数，后面的提问可以用。所以这是个偏保守的检查：
    量的是"备课模型有没有把算出来的结果直接写进问题里"（实测会写进括号里的"提示"，例如
    "新底数是多少？（提示：81=3⁴）"）。
    """
    visible = _numbers(problem.stem + " " + " ".join(o.text for o in problem.options))
    final = plan.final_value or ""
    final = "" if re.fullmatch(r"[a-f]", final.strip().lower()) else final
    final_secrets = _numbers(final) - visible
    revealed: set[str] = set()
    leaks: list[Leak] = []
    for index, step in enumerate(plan.steps, start=1):
        answer = step.answer
        own = _numbers(answer.value) if answer.kind in ("number", "expression") else set()
        found = ((own | final_secrets) - visible - revealed) & _numbers(step.question)
        if found:
            leaks.append(Leak(index, tuple(sorted(found)), step.question))
        revealed |= own
    return leaks


def leak_feedback(leaks: list[Leak]) -> str:
    """告诉备课模型哪一步说漏了什么，请它重写。"""
    lines = [
        f"第 {leak.step} 步的提问里写出了这一步（或最终）的答案 {'、'.join(leak.numbers)}：{leak.question}"
        for leak in leaks
    ]
    return (
        "上一版备课有问题：\n"
        + "\n".join(lines)
        + '\n请重新设计：提问和提示里不能出现这一步的答案；括号里的"提示"也不行。'
    )


# ---------------------------------------------------------------- 服务


class PlanService:
    def __init__(
        self,
        *,
        harness: Harness,
        catalog: str,
        cache: PlanCache,
        review: ReviewLog,
        verify_grace_s: float = 20.0,
        figures: FigureLibrary | None = None,
        verify_reference: bool = True,
    ) -> None:
        self._harness = harness
        self._catalog = catalog
        self._knowledge_ids = {line.partition("：")[0] for line in catalog.splitlines()}
        self._cache = cache
        self._review = review
        # 带配图的题：把图片随提示一起发给能看图的模型（没有就只靠题干文字）
        self._figures = figures
        # 备课完成后，最多再等第二意见这么久；还没来就先用备课结果（见 _run）
        self._verify_grace_s = verify_grace_s
        self._inflight: dict[str, asyncio.Future[PreparedPlan]] = {}
        self._progress: WeakKeyDictionary[asyncio.Future, ProgressJournal] = WeakKeyDictionary()
        # 备课已经交出去、还没回来的后台求解：晚到的第二意见（回来后会更新缓存）、题库标准答案的独立核对
        self._late: set[asyncio.Future[Any]] = set()
        # 题库题的标准答案要不要再独立核对一次（多花一次求解的 token，每道题只花一次）
        self._verify_bank = verify_reference
        self._reference_checks: Counter[str] = Counter()

    def ensure(
        self,
        problem: Problem,
        grade: str,
        reference: Reference | None = None,
        session_id: str = "",
        context: TutorContext | None = None,
    ) -> asyncio.Future[PreparedPlan]:
        """缓存里有就直接给；正在备课就共用那一次；都没有才开始备课。"""
        # Shared preparation never consumes private cross-task records.
        context = TutorContext.model_validate(context.to_wire()) if context else None
        key = plan_key(problem, grade, context)
        cached = self._cache.get(key)
        if cached is not None:
            done: asyncio.Future[PreparedPlan] = asyncio.get_running_loop().create_future()
            done.set_result(cached)
            return done
        task = self._inflight.get(key)
        if task is None:
            journal = ProgressJournal()

            async def observed():
                try:
                    with execution_scope(None), observe_progress(journal.publish):
                        return await self._run(key, problem, grade, reference, session_id, context)
                finally:
                    journal.close()

            task = asyncio.ensure_future(observed())
            self._progress[task] = journal
            self._inflight[key] = task
            task.add_done_callback(lambda t, k=key: self._finished(k, t))
        return task

    async def progress(self, task: asyncio.Future):
        journal = self._progress.get(task)
        if journal is not None:
            async for event in journal.watch():
                yield event

    def prepare(
        self,
        problem: Problem,
        grade: str,
        reference: Reference | None = None,
        context: TutorContext | None = None,
    ) -> None:
        """预热：不等结果。失败了也不吭声，学生真要讲这道题时会再试一次。"""
        self.ensure(problem, grade, reference, context=context)

    def figure_data(self, problem: Problem) -> tuple[str, ...]:
        return tuple(self._figures.data_urls(problem)) if self._figures is not None else ()

    def stats(self) -> dict[str, Any]:
        return {
            **self._cache.stats(),
            "in_flight": len(self._inflight),
            # 题库标准答案的独立核对：核对了几道、对不上几道、没得到结果几道
            "reference_checks": dict(self._reference_checks),
        }

    def peek(self, problem: Problem, grade: str) -> PreparedPlan | None:
        """缓存里现在有什么（不算命中）。评测用来看第二意见回来之后的结果。"""
        return self._cache.peek(plan_key(problem, grade))

    async def settle(self) -> None:
        """等所有还没回来的第二意见回来（测试、评测用）。"""
        await asyncio.gather(*self._late, return_exceptions=True)

    # ------------------------------------------------------------ 内部

    def _finished(self, key: str, task: asyncio.Future[PreparedPlan]) -> None:
        if self._inflight.get(key) is task:
            del self._inflight[key]
        if not task.cancelled() and task.exception() is not None:
            log.warning("plan %s failed: %r", key, task.exception())

    async def _run(
        self,
        key: str,
        problem: Problem,
        grade: str,
        reference: Reference | None,
        session_id: str,
        context: TutorContext | None = None,
    ) -> PreparedPlan:
        info = (
            None
            if reference is None
            else ReferenceInfo(
                reference.value.upper() if reference.kind == "choice" else reference.value,
                reference.analysis,
            )
        )
        shown = self.figure_data(problem)
        data = PlanInput(problem, grade, self._catalog, info, figures=shown, context=context)
        options = problem.options
        try:
            if reference is not None:
                plan = await self._plan_checked(data, problem, session_id)
                uncertain = not matches_reference(plan, reference, options)
                if uncertain:
                    self._flag(
                        "reference_mismatch",
                        problem,
                        session_id,
                        plan=final_answer_of(plan, options),
                        reference=reference.value,
                    )
            else:
                plan, uncertain = await self._plan_with_second_opinion(
                    key, data, problem, session_id
                )
        except Exception as error:
            self._flag("plan_failed", problem, session_id, error=repr(error)[:200])
            raise
        plan = plan.model_copy(
            update={
                "knowledge_point_ids": [
                    kp
                    for kp in dict.fromkeys(plan.knowledge_point_ids)
                    if kp in self._knowledge_ids
                ]
            }
        )
        prepared = PreparedPlan(plan, uncertain)
        self._cache.put(key, prepared)
        if reference is not None and self._verify_bank:
            self._check_reference(data, problem, reference, plan, session_id)
        return prepared

    def _check_reference(
        self,
        data: PlanInput,
        problem: Problem,
        reference: Reference,
        plan: LessonPlan,
        session_id: str,
    ) -> None:
        """题库题的标准答案再核对一次：另起一次独立求解，**提示里没有标准答案**（备课的提示要求最终答案
        和标准答案一致，标准答案错了它发现不了）。不等结果：结果和学生看到的讲题无关，对不上只记入复核队列。"""
        task: asyncio.Future[Any] = asyncio.ensure_future(
            self._verify_reference(
                replace(data, reference=None, feedback=None),
                problem,
                reference,
                final_answer_of(plan, problem.options),
                session_id,
            )
        )
        self._late.add(task)
        task.add_done_callback(self._late.discard)

    async def _verify_reference(
        self,
        data: PlanInput,
        problem: Problem,
        reference: Reference,
        plan_answer: str | None,
        session_id: str,
    ) -> None:
        try:
            solved = await self._harness.run(
                SOLVE_SKILL, data, trace=Trace("problem.solve", session_id=session_id)
            )
        except Exception as error:
            # 没有第二意见就没有核对：不影响讲题，也不算对不上
            log.info("reference check for %s got no answer: %r", problem.id, error)
            self._reference_checks["no_result"] += 1
            return
        if not solved.final_value:
            self._reference_checks["no_result"] += 1
            return
        self._reference_checks["checked"] += 1
        if answers_agree(reference.value, solved.final_value, problem.options):
            return
        self._reference_checks["suspect"] += 1
        self._flag(
            "reference_suspect",
            problem,
            session_id,
            reference=reference.value,
            solve=solved.final_value,
            plan=plan_answer,
        )

    async def _plan_checked(self, data: PlanInput, problem: Problem, session_id: str) -> LessonPlan:
        """备课；某一步的提问里写出了答案（见 find_leaks）就带着具体问题让模型重写一次。
        重写后还是有，拒绝交付并记入复核队列。"""
        plan = await self._harness.run(
            PLAN_SKILL, data, trace=Trace("tutor.plan", session_id=session_id)
        )
        leaks = find_leaks(plan, problem)
        parts = subquestion_count(problem)
        incomplete = parts > 1 and len(plan.final_values or []) != parts
        if not leaks and not incomplete:
            return plan
        feedback = leak_feedback(leaks) if leaks else ""
        if incomplete:
            feedback += f"\nOriginal has {parts} subquestions: final_values must contain exactly {parts} ordered answers; do not omit any part."

        retry = await self._harness.run(
            PLAN_SKILL,
            replace(data, feedback=feedback),
            trace=Trace("tutor.plan", session_id=session_id),
        )
        remaining = find_leaks(retry, problem)
        if parts > 1 and len(retry.final_values or []) != parts:
            raise ValueError("incomplete multi-part verification values")
        if len(remaining) <= len(leaks):
            plan = retry
        if remaining:
            self._flag(
                "question_leaks_answer",
                problem,
                session_id,
                steps=[leak.step for leak in remaining],
                numbers=[n for leak in remaining for n in leak.numbers],
            )
            if find_leaks(plan, problem):
                raise ValueError("备课重写后仍泄露答案")
        return plan

    async def _plan_with_second_opinion(
        self, key: str, data: PlanInput, problem: Problem, session_id: str
    ) -> tuple[LessonPlan, bool]:
        """备课，同时独立解一遍题（verify 档）做第二意见，两个答案对不上就标"没把握"。

        第二意见比备课更仔细、可能更慢：备课完成后最多再等 verify_grace_s 秒，还没来就先把
        备课结果交给学生（不能让学生干等），第二意见回来后再更新缓存和复核队列，后面的学生就会看到提醒。
        """
        plan_task = asyncio.ensure_future(self._plan_checked(data, problem, session_id))
        solve_task = asyncio.ensure_future(
            self._harness.run(
                SOLVE_SKILL, data, trace=Trace("problem.solve", session_id=session_id)
            )
        )
        try:
            plan = await plan_task
        except BaseException:
            solve_task.cancel()
            raise
        try:
            solved: SolveResult | BaseException = await asyncio.wait_for(
                asyncio.shield(solve_task), self._verify_grace_s
            )
        except TimeoutError:
            self._late.add(solve_task)
            solve_task.add_done_callback(
                lambda done: self._late_second_opinion(key, plan, done, problem, session_id)
            )
            return plan, False
        except Exception as error:
            solved = error
        uncertain = solutions_disagree(plan, solved, problem.options)
        if uncertain:
            self._flag(
                "solutions_disagree",
                problem,
                session_id,
                plan=final_answer_of(plan, problem.options),
                solve=getattr(solved, "final_value", None),
            )
        return plan, uncertain

    def _late_second_opinion(
        self,
        key: str,
        plan: LessonPlan,
        done: asyncio.Future[SolveResult],
        problem: Problem,
        session_id: str,
    ) -> None:
        """第二意见在备课交出去之后才回来：对不上就把缓存里这份标成没把握。"""
        self._late.discard(done)
        if done.cancelled() or done.exception() is not None:
            return
        solved = done.result()
        if solutions_disagree(plan, solved, problem.options):
            self._cache.put(key, PreparedPlan(plan, uncertain=True))
            self._flag(
                "solutions_disagree",
                problem,
                session_id,
                plan=final_answer_of(plan, problem.options),
                solve=solved.final_value,
                late=True,
            )

    def _flag(self, kind: str, problem: Problem, session_id: str, **fields: Any) -> None:
        log.warning("%s for %s: %s", kind, session_id or problem.id, fields)
        self._review.add(
            kind, problem_id=problem.id, session=session_id, stem=problem.stem[:300], **fields
        )
