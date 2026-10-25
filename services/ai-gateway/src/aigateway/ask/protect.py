"""学生带来的式子：网关自己算出结果，整个答疑会话里都不下发（docs/tech/ask-agent.md 第 5 节）。

学生打的字里能算的式子——方程（解出未知数）、算式（求值）——它的结果就是"他的作业"的答案，AI 说出来就等于
替他做了。所以把结果当作受保护的答案，交给和讲题同一个防泄露守卫（宁可删一句）。
拦得住"结果"，拦不住"做法"；结果恰好是题干里本来就有的数时，数也拦不住（守卫不拦学生自己写出来的数，
只拦 `x=5` 这种写法）。所以转不转讲题主要靠 Agent 的判断，这里是第二道防线。
选择题的选项不算"本来就有的数"：答案一定在选项里，放过就等于没有这道防线（讲题的守卫也只认题干），
所以守卫用的"公开的数"要先 `without_options`。
"""

from __future__ import annotations

import logging
import re

import sympy

from ..education.guards import ProtectedAnswer
from ..harness.tools.mathtools import evaluate, normalize_math, solve, to_expr

log = logging.getLogger(__name__)

# 学生原话里式子能用的字符（含全角、×÷−、LaTeX、$）；中文和中文标点把式子隔开
_SPAN = re.compile(r"[0-9０-９a-zA-Z+\-*/^().,=%\s×÷−·（）＝＋－√π²³\\{}$]+")
_DIGIT = re.compile(r"[0-9０-９]")
# 真的在算：运算符或等号的左边有东西（"-5" 是一个数，"20%" 是一个百分数，都不是算式）。
# 在原话上判断：规范化会把 20% 写成 (20/100)，看起来就像在算了
_OPERATION = re.compile(r"[0-9０-９a-zA-Z)）}²³%]\s*[+\-*/^=×÷−·＝＋－]")
MAX_SPANS = 6
MAX_ROOTS = 4

# 选择题的选项标记："A. 1"、"b．3"、"C、x=2"、"(D) 4"、"A) 5"。要在行首、空白或冒号逗号分号后面，免得把 f(A) 当成选项
_OPTION_MARK = re.compile(r"(?:^|(?<=[\s：:，,；;。]))[（(]?[A-Fa-f][）).．、]\s*")


def without_options(text: str) -> str:
    """去掉文字里选择题的选项，只留题干等其余部分。

    选项一行一个（行首就是标记），或者挤在一行里（"A. 1  B. 3  C. 5  D. 7"，同一行有两个以上标记）；
    都从第一个标记起去掉这一行的其余部分。认错了只会让"公开的数"变少、守卫更严，不会放过答案。
    """
    kept = []
    for line in text.split("\n"):
        marks = list(_OPTION_MARK.finditer(line))
        if marks and (not line[: marks[0].start()].strip() or len(marks) >= 2):
            line = line[: marks[0].start()]
        kept.append(line)
    return "\n".join(kept)


def results(text: str) -> list[ProtectedAnswer]:
    """一段学生的话里能算出结果的式子，每个一条受保护的答案。算不出来的跳过，不报错。"""
    out: list[ProtectedAnswer] = []
    for span in _spans(text)[:MAX_SPANS]:
        try:
            values = _values(span)
        except Exception as error:  # 学生写什么都有，SymPy 遇到怪输入什么异常都可能抛：当作算不出来
            log.debug("cannot compute %r: %r", span, error)
            continue
        if values:
            out.append(ProtectedAnswer(f"student:{span}", tuple(dict.fromkeys(values))))
    return out


def _spans(text: str) -> list[str]:
    spans = []
    for match in _SPAN.finditer(text):
        raw = match.group().strip(" ,.$")
        if _DIGIT.search(raw) and _OPERATION.search(raw):
            spans.append(normalize_math(raw).strip(" ,."))
    return spans


def _values(span: str) -> list[str]:
    left, equals, right = span.partition("=")
    if equals and not right.strip():
        span, equals = left, ""  # "3+5×2=" "3+5×2=？"：问的是左边的值
    expr = to_expr(span)
    symbols = sorted(expr.free_symbols, key=str)
    if not equals:
        if symbols:
            return []  # "2x+3"：没说要求什么
        exact, decimal = evaluate(span)
        return _number_forms(exact, decimal)
    if len(symbols) != 1 or sympy.simplify(expr) == 0:
        # 没有未知数（"3+5=8"、"(-1)×(-1)=1"）、好几个未知数、恒等式（"(a+b)²=a²+2ab+b²"）：不是要解的方程
        return []
    name = str(symbols[0])
    roots = solve(span, name)
    if not roots or len(roots) > MAX_ROOTS:
        return []
    out: list[str] = []
    for root in roots:
        out += [f"{name}={root}".replace(" ", ""), *_number_forms(root, _decimal(root))]
    return out


def _decimal(value: str) -> float | None:
    try:
        return float(sympy.sympify(value).evalf())
    except (TypeError, ValueError, sympy.SympifyError):
        return None


def _number_forms(exact: str, decimal: float | None) -> list[str]:
    """一个结果的几种写法：精确值（分数、根号），以及有限小数时的小数。"""
    forms = [exact.replace(" ", "")]
    if decimal is not None and abs(decimal - round(decimal, 4)) < 1e-12:
        forms.append(f"{decimal:g}")
    return forms
