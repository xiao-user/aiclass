"""出题模板（item model）：一个细则的一类题——参数、参数的约束、答案怎么算、干扰项怎么来、题干怎么写。

docs/tech/ai-item-generation.md 2.2。模板是代码，答案由 SymPy 算，模型不碰答案；模型最多改写题干的说法（wording.py）。

两种模板：
- **值类**：答案是一个数或式子（`Draft.answer`）。可以出成填空（学生输入），也可以出成选择题：
  选项 = 答案 + 由易错规则算出来的干扰项（`Draft.distractors`，每个干扰项对应 skill_graph.json 里这个细则的一条易错）
- **选项类**：题目本来就是"下列哪一个"（`Draft.options`，每个选项带对不对）；`check` 是独立判断一个选项对不对的程序，
  核验时每个选项都过一遍
"""

from __future__ import annotations

import random
import re
from collections.abc import Callable, Mapping
from dataclasses import dataclass, field
from typing import Any, Literal

import sympy

BLANK = "{blank}"  # 题干里答题的位置：填空换成 ____，选择题换成（　　）
FILL_BLANK = "____"
CHOICE_BLANK = "（　　）"
OPTION_KEYS = ("a", "b", "c", "d")

Kind = Literal["fill", "choice"]


@dataclass(frozen=True)
class Option:
    """选项类模板的一个选项：显示的文字（可带 $…$）、对不对、错的话对应哪条易错。"""

    text: str
    correct: bool
    why: str | None = None


@dataclass(frozen=True)
class Draft:
    """模板按一组参数出的一道题（还没定是填空还是选择）。"""

    stem: str  # 题干，答题的位置写 {blank}；不含选项
    solution: tuple[str, ...]  # 解析的步骤（程序写的，作答后随判分下发）
    params: Mapping[str, Any]
    answer: sympy.Expr | None = None  # 值类：答案（数或式子）
    answer_kind: Literal["number", "expression"] = "number"
    distractors: Mapping[str, sympy.Expr] = field(default_factory=dict)  # 值类：易错 → 错的值
    options: tuple[Option, ...] = ()  # 选项类
    context: str | None = None  # 应用题的情境（必须在模板的白名单里）
    decimals: int | None = None  # 值类的数要写成几位小数（取近似数）；不写就按分数写

    def show(self, value: sympy.Expr) -> str:
        """一个值的写法：答案、选项都用它。"""
        if self.decimals is not None:
            return f"{float(value):.{self.decimals}f}"
        return latex(value)


@dataclass(frozen=True)
class ItemModel:
    id: str
    skill: str  # 主要考的细则（skill_graph.json 的 id）
    band: int  # 设计的难度档 1～3；上线后按作答校准
    make: Callable[[random.Random], Draft]
    uses: tuple[str, ...] = ()  # 解答里还用到的细则，必须在 skill 的先学闭包里
    kinds: tuple[Kind, ...] = ("fill", "choice")
    contexts: tuple[str, ...] = ()  # 应用题情境白名单（空 = 不是应用题）
    check: Callable[[Mapping[str, Any], str], bool] | None = None  # 选项类：程序判断一个选项对不对

    def draft(self, seed: int) -> Draft:
        """同一个种子永远出同一道题。"""
        return self.make(random.Random(f"{self.id}:{seed}"))


REGISTRY: dict[str, ItemModel] = {}


def item_model(
    id: str,
    *,
    skill: str,
    band: int,
    uses: tuple[str, ...] = (),
    kinds: tuple[Kind, ...] = ("fill", "choice"),
    contexts: tuple[str, ...] = (),
    check: Callable[[Mapping[str, Any], str], bool] | None = None,
) -> Callable[[Callable[[random.Random], Draft]], ItemModel]:
    def register(make: Callable[[random.Random], Draft]) -> ItemModel:
        if id in REGISTRY:
            raise ValueError(f"duplicate item model {id}")
        model = ItemModel(id, skill, band, make, uses, kinds, contexts, check)
        REGISTRY[id] = model
        return model

    return register


# ---------------------------------------------------------------- 数和式子怎么写


def latex(expr: sympy.Expr) -> str:
    """显示用，也是判分用的标准答案写法：SymPy 的 LaTeX，单个字符的指数去掉花括号（a^{2} → a^2），
    这样判分的解析器（mathtools.normalize_math）能读回来；读回来的值必须相等，核验时会查（checks.py）。"""
    text = sympy.latex(sympy.nsimplify(expr) if expr.is_number else expr)
    return re.sub(r"\^\{(-?\w)\}", r"^\1", text)


def numbers_in(text: str) -> list[str]:
    """一段题干里出现的数（不含正负号，正负号在公式里，公式整段原样保留另外查），按出现的顺序。"""
    return re.findall(r"\d+(?:\.\d+)?", text)


def math_segments(text: str) -> list[str]:
    """题干里的公式段（$…$），按出现的顺序。措辞改写前后要一字不差。"""
    return re.findall(r"\$[^$]*\$", text)


def signed(value: int) -> str:
    """接在别的项后面的数：正数写 +3，负数写 -3（LaTeX 里用）。"""
    return f"+{value}" if value >= 0 else f"{value}"


def paren(value: int) -> str:
    """作为乘数、被减数写进式子时，负数加括号：(-3)。"""
    return f"({value})" if value < 0 else f"{value}"
