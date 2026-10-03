"""数学工具：精确计算、解方程、判断两个表达式是否相等。

模型和学生写的式子都会经过这里，所以解析前先做白名单检查：
SymPy 的 parse_expr 内部使用 eval，只允许数字、单字母变量、少数函数名和运算符。
"""

from __future__ import annotations

import asyncio
import re

import sympy
from pydantic import BaseModel, Field
from sympy.parsing.sympy_parser import (
    convert_xor,
    implicit_multiplication_application,
    parse_expr,
    standard_transformations,
)

from .base import Tool

_TRANSFORMS = (*standard_transformations, implicit_multiplication_application, convert_xor)
_FUNCTIONS = {
    "sqrt": sympy.sqrt,
    "sin": sympy.sin,
    "cos": sympy.cos,
    "tan": sympy.tan,
    "log": sympy.log,
    "ln": sympy.log,
    "abs": sympy.Abs,
    "pi": sympy.pi,
}
_ALLOWED = re.compile(r"^[0-9a-zA-Z+\-*/^().,=\s%]*$")
_IDENTIFIER = re.compile(r"[a-zA-Z]+")
_MAX_LENGTH = 200
_TIMEOUT_S = 2.0


class MathError(ValueError):
    pass


def normalize_math(text: str) -> str:
    """把学生、模型、LaTeX 的各种写法统一成 SymPy 能读的式子。"""
    s = text.strip().strip("$")
    for full, half in (("（", "("), ("）", ")"), ("，", ","), ("＝", "=")):
        s = s.replace(full, half)
    s = "".join(chr(ord(c) - 0xFEE0) if 0xFF01 <= ord(c) <= 0xFF5E else c for c in s)
    # 学生用符号键输入的 √6、4√6、√x（根号后面不带括号）：补上括号，免得读成 "sqrt6" 这个名字
    s = re.sub(r"√\s*(\d+(?:\.\d+)?|[A-Za-z])", r"sqrt(\1)", s)
    replacements = {
        "×": "*",
        "·": "*",
        "÷": "/",
        "−": "-",
        "—": "-",
        "π": "pi",
        "√": "sqrt",
        "²": "^2",
        "³": "^3",
        "\\times": "*",
        "\\cdot": "*",
        "\\div": "/",
        "\\pi": "pi",
        "\\left": "",
        "\\right": "",
        "\\%": "%",
    }
    for old, new in replacements.items():
        s = s.replace(old, new)
    # \frac{a}{b} → (a)/(b)，可以嵌套，所以反复替换
    frac = re.compile(r"\\[dt]?frac\{([^{}]*)\}\{([^{}]*)\}")
    while frac.search(s):
        s = frac.sub(r"((\1)/(\2))", s)
    s = re.sub(r"\\sqrt\{([^{}]*)\}", r"sqrt(\1)", s)
    s = s.replace("{", "(").replace("}", ")")
    s = re.sub(r"(\d+(?:\.\d+)?)%", r"(\1/100)", s)
    return s


def to_expr(text: str) -> sympy.Expr:
    s = normalize_math(text)
    if not s:
        raise MathError("empty expression")
    if len(s) > _MAX_LENGTH:
        raise MathError("expression too long")
    if not _ALLOWED.match(s) or "__" in s:
        raise MathError(f"unsupported characters in {text!r}")
    if re.search(r"\^\s*\(?\s*\d{3,}", s) or re.search(r"\d{16,}", s):
        raise MathError("number too large")
    for word in _IDENTIFIER.findall(s):
        # 隐式乘法：xy 视为 x*y；超过 3 个字母又不是函数名的，不是数学式
        if len(word) > 3 and word not in _FUNCTIONS:
            raise MathError(f"unknown name {word!r}")
    local = dict(_FUNCTIONS)
    try:
        if "=" in s:
            left, _, right = s.partition("=")
            expr = parse_expr(left, local_dict=local, transformations=_TRANSFORMS) - parse_expr(
                right, local_dict=local, transformations=_TRANSFORMS
            )
        else:
            expr = parse_expr(s, local_dict=local, transformations=_TRANSFORMS)
    except Exception as error:
        # SymPy 的解析器遇到括号不成对之类的输入，会抛 IndexError、AttributeError 等五花八门的异常：
        # 学生和模型写的式子什么都有，统一当作"算不出来"
        raise MathError(f"cannot parse {text!r}") from error
    if isinstance(expr, tuple | sympy.Tuple):
        # "10, 12" 这样几个答案并列，会解析成元组：不是一个式子，后面没法算、没法比
        raise MathError(f"several values in {text!r}")
    if not isinstance(expr, sympy.Basic):
        # 只写了个函数名（"sqrt"、学生只按了根号键）：解析出来是函数，不是式子
        raise MathError(f"not an expression: {text!r}")
    return expr


def evaluate(text: str) -> tuple[str, float | None]:
    expr = sympy.nsimplify(to_expr(text), rational=True)
    simplified = sympy.simplify(expr)
    try:
        decimal = float(simplified.evalf())
    except TypeError:
        decimal = None
    return str(simplified), decimal


def solve(equation: str, variable: str = "x") -> list[str]:
    symbol = sympy.Symbol(variable)
    # 小数转成精确分数再解：0.8x = 96 的解是 120，而不是 120.000000000000
    exact = sympy.nsimplify(to_expr(equation), rational=True)
    return [str(s) for s in sympy.solve(exact, symbol)]


def equivalent(a: str, b: str) -> bool:
    """两个式子（或数值）是否相等。等式按"移项后是否互为倍数"判断，例如 2x=4 与 x=2。"""
    left, right = to_expr(a), to_expr(b)
    if ("=" in normalize_math(a)) != ("=" in normalize_math(b)):
        return False
    if "=" in normalize_math(a):
        if right == 0:
            return left == 0
        ratio = sympy.simplify(left / right)
        return bool(ratio.is_number and ratio != 0)
    difference = sympy.simplify(left - right)
    if difference == 0:
        return True
    try:
        return abs(float(difference.evalf())) < 1e-9
    except TypeError:
        return False


async def _in_thread(fn, *args):
    return await asyncio.wait_for(asyncio.to_thread(fn, *args), timeout=_TIMEOUT_S)


class CalcArgs(BaseModel):
    expression: str = Field(description="要计算的式子，例如 80*(1+20%) 或 \\frac{3}{4}+1")


class SolveArgs(BaseModel):
    equation: str = Field(description="方程，例如 0.8x = 80*(1+20%)")
    variable: str = Field(default="x", description="未知数")


class EquivalentArgs(BaseModel):
    a: str
    b: str


async def _calc(args: CalcArgs) -> dict:
    exact, decimal = await _in_thread(evaluate, args.expression)
    return {"exact": exact, "decimal": decimal}


async def _solve(args: SolveArgs) -> dict:
    return {"solutions": await _in_thread(solve, args.equation, args.variable)}


async def _equivalent(args: EquivalentArgs) -> dict:
    return {"equivalent": await _in_thread(equivalent, args.a, args.b)}


MATH_TOOLS = (
    Tool("calc", "精确计算一个式子的值（分数保留精确值，同时给出小数）", CalcArgs, _calc),
    Tool("solve", "解方程，返回所有解", SolveArgs, _solve),
    Tool("equivalent", "判断两个式子或两个方程是否等价", EquivalentArgs, _equivalent),
)
