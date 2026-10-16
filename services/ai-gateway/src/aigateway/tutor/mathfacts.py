"""新微问题里的式子，先由程序算一遍。

独立审核原来要让模型调计算工具：模型发出调用 → 程序算 → 模型读结果再给结论，
两次串行的模型调用，十来秒。式子能由程序直接算出来时，把结果放进审核的提问，
审核就是一次不带工具的调用；算不出来、认不出的，仍走带工具的审核，不降低要求。
"""

from __future__ import annotations

import re

from ..harness.tools.mathtools import evaluate, normalize_math, solve, to_expr

MAX_FORMULAS = 6
_INLINE = re.compile(r"\$([^$]+)\$")
_BARE = re.compile(r"-?\d+(?:\.\d+)?|[A-Za-z]")


def question_facts(question: str) -> tuple[str, ...] | None:
    """问题里每个 $…$ 式子的精确结果。

    只有"每个式子都能算出来"才返回：问题里有算不出的式子（带文字、两个未知数、恒等式、
    不带未知数的等式）、一个式子都没有（只有数字或字母的不算）、式子太多，都返回 None，
    由调用方走带工具的审核。
    """
    formulas = [
        formula
        for raw in _INLINE.findall(question)
        if (formula := raw.strip().rstrip("=").strip()) and not _BARE.fullmatch(formula)
    ]
    if not formulas or len(set(formulas)) > MAX_FORMULAS:
        return None
    facts: dict[str, None] = {}  # 去重并保持顺序
    for formula in formulas:
        try:
            facts[_fact(formula)] = None
        except Exception:
            # MathError、SymPy 的各种内部异常，都是"算不出来"
            return None
    return tuple(facts)


def _fact(formula: str) -> str:
    names = sorted(str(s) for s in to_expr(formula).free_symbols)
    if "=" in normalize_math(formula):
        if len(names) != 1:
            raise ValueError("equation needs exactly one unknown")
        solutions = solve(formula, names[0])
        if not solutions:  # 恒等式或无解：交给带工具的审核
            raise ValueError("no isolated solution")
        return f"{formula} 的解：{names[0]} = {' 或 '.join(solutions)}"
    exact, decimal = evaluate(formula)
    approx = f"（约 {decimal:.4g}）" if decimal is not None and "/" in exact else ""
    return f"{formula} = {exact}{approx}"
