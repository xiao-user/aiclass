"""跑评测：把题交给网关里真实的技能（SOLVE、PLAN），和标准答案比。

- solve：只让模型独立解题，量化"模型能不能做对"。这是最便宜的一档，适合换模型、改提示词后先跑
- plan：走和线上一样的备课流程（备课 + 独立求解，答案不一致就标"没把握"），量化：
  备课成功率、最终答案正确率、"没把握"标记抓住了多少错误，以及最危险的一类——
  答案错了、却没有提醒学生（wrongly_confident）；还有题面里是否把这一步的答案说漏了（leaked）

每道题记 token 和用时（token 按题归在调用方标签 eval:<id> 下，由用量统计得到）。
"""

from __future__ import annotations

import asyncio
import time
from collections.abc import Callable, Sequence
from dataclasses import asdict, dataclass, field
from typing import Any

from ..figures import FigureLibrary
from ..harness import Harness
from ..ops import ReviewLog, UsageMeter, client_label
from ..tutor.planning import (
    PlanCache,
    PlanService,
    answers_agree,
    final_answer_of,
    find_leaks,
    matches_reference,
)
from ..tutor.skills import SOLVE_SKILL, PlanInput
from .cases import EvalCase


@dataclass
class CaseResult:
    case: str
    grade: str
    suite: str
    # None：没有得到答案（模型不可用、输出不合格……）
    correct: bool | None
    seconds: float
    tokens: int
    failed: str | None = None
    uncertain: bool | None = None  # plan：交给学生时有没有标"没把握"
    late_flagged: bool | None = None  # plan：第二意见来得晚，交出去之后才标上（后面的学生会看到）
    leaked: bool | None = None  # plan：题面里有没有说漏这一步的答案
    figures: int = 0  # 题目配图的张数；给了模型看的是其中能读到的
    detail: str = ""


@dataclass
class Report:
    results: list[CaseResult] = field(default_factory=list)

    def summary(self) -> dict[str, Any]:
        out: dict[str, Any] = {}
        for suite in sorted({r.suite for r in self.results}):
            rows = [r for r in self.results if r.suite == suite]
            answered = [r for r in rows if r.correct is not None]
            wrong = [r for r in answered if r.correct is False]
            seconds = sorted(r.seconds for r in rows)
            item: dict[str, Any] = {
                "cases": len(rows),
                "answered": len(answered),
                "failed": len(rows) - len(answered),
                "correct": sum(bool(r.correct) for r in answered),
                "accuracy": _ratio(sum(bool(r.correct) for r in answered), len(rows)),
                "seconds_p50": _percentile(seconds, 50),
                "seconds_p90": _percentile(seconds, 90),
                "seconds_max": seconds[-1] if seconds else 0,
                "tokens": sum(r.tokens for r in rows),
                "with_figures": sum(1 for r in rows if r.figures),
                "with_figures_correct": sum(1 for r in rows if r.figures and r.correct),
                "by_grade": {
                    g: _ratio(
                        sum(bool(r.correct) for r in answered if r.grade == g),
                        sum(1 for r in rows if r.grade == g),
                    )
                    for g in sorted({r.grade for r in rows})
                },
            }
            if suite == "plan":
                flagged_wrong = [r for r in wrong if r.uncertain]
                late_caught = [r for r in wrong if not r.uncertain and r.late_flagged]
                item |= {
                    "wrong": len(wrong),
                    "wrong_but_flagged": len(flagged_wrong),
                    "wrongly_confident": len(wrong) - len(flagged_wrong),
                    "wrongly_confident_after_late": len(wrong)
                    - len(flagged_wrong)
                    - len(late_caught),
                    "flagged_total": sum(bool(r.uncertain) for r in rows),
                    "late_flagged": sum(bool(r.late_flagged) for r in rows),
                    "leaked": sum(bool(r.leaked) for r in rows),
                }
            out[suite] = item
        return out

    def text(self) -> str:
        lines: list[str] = []
        for suite, s in self.summary().items():
            lines.append(
                f"[{suite}] {s['correct']}/{s['cases']} 正确（{s['accuracy']:.1%}），"
                f"失败 {s['failed']}，用时 P50 {s['seconds_p50']:.1f}s / P90 {s['seconds_p90']:.1f}s / "
                f"最长 {s['seconds_max']:.1f}s，共 {s['tokens']} token"
            )
            lines.append("  按年级：" + "，".join(f"{g} {v:.0%}" for g, v in s["by_grade"].items()))
            if s["with_figures"]:
                lines.append(
                    f"  带配图的题 {s['with_figures']} 道，答对 {s['with_figures_correct']} 道"
                    f"（{_ratio(s['with_figures_correct'], s['with_figures']):.1%}）"
                )
            if suite == "plan":
                lines.append(
                    f'  答错 {s["wrong"]} 道，其中标了"没把握" {s["wrong_but_flagged"]} 道；'
                    f"答错且没提醒 {s['wrongly_confident']} 道（最危险的一类；"
                    f"算上第二意见晚到后补标的，是 {s['wrongly_confident_after_late']} 道）；"
                    f'总共标了"没把握" {s["flagged_total"]} 道（晚到补标 {s["late_flagged"]} 道）；'
                    f"题面说漏答案 {s['leaked']} 道"
                )
        for r in self.results:
            if r.correct is not True:
                state = "失败" if r.correct is None else "答错"
                lines.append(f"  {state} {r.suite} {r.case}：{r.failed or r.detail}")
        return "\n".join(lines)

    def to_json(self) -> dict[str, Any]:
        return {"summary": self.summary(), "results": [asdict(r) for r in self.results]}


def _ratio(part: int, whole: int) -> float:
    return part / whole if whole else 0.0


def _percentile(sorted_values: Sequence[float], percent: int) -> float:
    if not sorted_values:
        return 0.0
    index = min(len(sorted_values) - 1, round(percent / 100 * (len(sorted_values) - 1)))
    return sorted_values[index]


# ---------------------------------------------------------------- 运行


async def evaluate(
    harness: Harness,
    catalog: str,
    cases: Sequence[EvalCase],
    *,
    suites: Sequence[str] = ("solve",),
    concurrency: int = 4,
    timeout_s: float = 240.0,
    verify_grace_s: float = 20.0,
    meter: UsageMeter | None = None,
    figures: FigureLibrary | None = None,
    on_result: Callable[[CaseResult], None] | None = None,
) -> Report:
    """figures：带配图的题把图交给能看图的模型；不给就只有题干文字（对比"看图有多大帮助"用）。"""
    gate = asyncio.Semaphore(concurrency)
    meter = meter or harness.router.meter
    report = Report()

    async def one(case: EvalCase, suite: str) -> None:
        async with gate:
            client_label.set(f"eval:{suite}:{case.id}")
            started = time.perf_counter()
            result = CaseResult(
                case.id, case.grade, suite, None, 0.0, 0, figures=len(case.problem.figures)
            )
            try:
                async with asyncio.timeout(timeout_s):
                    if suite == "solve":
                        await _solve(harness, catalog, case, result, figures)
                    else:
                        await _plan(harness, catalog, case, result, verify_grace_s, figures)
            except Exception as error:
                result.failed = f"{type(error).__name__}: {str(error)[:160]}"
            result.seconds = time.perf_counter() - started
            if meter is not None:
                result.tokens = (
                    meter.snapshot()["clients"].get(f"eval:{suite}:{case.id}", {}).get("tokens", 0)
                )
            report.results.append(result)
            if on_result is not None:
                on_result(result)

    await asyncio.gather(*(one(c, s) for c in cases for s in suites))
    report.results.sort(key=lambda r: (r.suite, r.case))
    return report


async def _solve(
    harness: Harness,
    catalog: str,
    case: EvalCase,
    result: CaseResult,
    figures: FigureLibrary | None,
) -> None:
    shown = tuple(figures.data_urls(case.problem)) if figures is not None else ()
    solved = await harness.run(
        SOLVE_SKILL, PlanInput(case.problem, case.grade, catalog, figures=shown)
    )
    result.detail = f"模型 {solved.final_value!r}，标准答案 {case.reference.value!r}"
    result.correct = bool(solved.final_value) and answers_agree(
        solved.final_value or "", case.reference.value, case.problem.options
    )


async def _plan(
    harness: Harness,
    catalog: str,
    case: EvalCase,
    result: CaseResult,
    verify_grace_s: float,
    figures: FigureLibrary | None,
) -> None:
    # 不带标准答案：量的是模型自己的水平，和没有命中题库的线上情形一样
    service = PlanService(
        harness=harness,
        catalog=catalog,
        cache=PlanCache(None),
        review=ReviewLog(None),
        verify_grace_s=verify_grace_s,
        figures=figures,
    )
    prepared = await service.ensure(case.problem, case.grade, None, case.id)
    result.uncertain = prepared.uncertain
    if not prepared.uncertain:
        await service.settle()  # 第二意见晚到的，等它回来，看补标的结果
        after = service.peek(case.problem, case.grade)
        result.late_flagged = bool(after and after.uncertain)
    result.leaked = bool(find_leaks(prepared.plan, case.problem))
    result.correct = matches_reference(prepared.plan, case.reference, case.problem.options)
    result.detail = (
        f"备课 {final_answer_of(prepared.plan, case.problem.options)!r}，标准答案 {case.reference.value!r}，"
        f"{'标了没把握' if prepared.uncertain else '没标没把握'}"
    )
