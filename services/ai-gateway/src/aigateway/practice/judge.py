"""练习的判分：拿学生的作答和题库的标准答案比。

数值和式子的写法沿用讲题的规则（tutor/answers.py）：分数小数都认，`4√6`、`5π`、`2.5×10^4` 都认，
带单位和度数符号的容错；式子按 SymPy 判等价。
"""

from __future__ import annotations

import re

from ..bank import Reference
from ..harness.tools.mathtools import MathError, equivalent, evaluate
from ..protocol.problem import ProblemOption
from ..tutor.answers import normalize_answer, parse_student_number

_DEGREE_TAIL = re.compile(r"\s*(?:\^\s*\{?\s*\\circ\s*\}?|\\degree|°|度)\s*$")
_TOLERANCE = 1e-6


def accepts(reference: Reference, kind: str) -> bool:
    """这种作答方式和这道题对得上吗（给选择题发数值是客户端的错，接口返回 422）。"""
    if reference.kind == "choice":
        return kind == "choice"
    return kind in ("number", "expression")


def judge(reference: Reference, value: str) -> bool:
    text = value.strip()
    if not text:
        return False
    if reference.kind == "choice":
        return text.lower() == reference.value.strip().lower()
    text = _DEGREE_TAIL.sub("", text)
    if reference.kind == "number":
        expected = _number(reference.value)
        given = parse_student_number(text)
        if expected is not None and given is not None:
            return abs(given - expected) <= _TOLERANCE * max(1.0, abs(expected))
    try:
        return equivalent(text, reference.value)
    except MathError:
        return normalize_answer(text) == normalize_answer(reference.value)


def _number(value: str) -> float | None:
    try:
        return evaluate(value)[1]
    except MathError:
        return None


def answer_label(reference: Reference, options: list[ProblemOption]) -> str:
    """可以直接显示的标准答案：选择题是"B. 选项内容"，其他是带 $…$ 的式子。"""
    if reference.kind == "choice":
        key = reference.value.strip().lower()
        for option in options:
            if option.key.lower() == key:
                return f"{key.upper()}. {option.text}"
        return key.upper()
    return f"${reference.value}$"
