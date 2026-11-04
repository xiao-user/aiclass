"""答案依据，而不是“没发现分歧”等于已验证。两个模型一致也不等于数学证明。"""

from __future__ import annotations

import ast
import operator
import re
from fractions import Fraction
from typing import TYPE_CHECKING, Literal

from pydantic import BaseModel

from ..harness.tools.mathtools import normalize_math

if TYPE_CHECKING:
    from .authoring import PlannedAnswer


class AnswerAssessment(BaseModel):
    status: Literal["verified", "unverified", "conflict", "reference"] = "unverified"
    source: str = "legacy_or_missing"
    version: str = "1"

    @property
    def eligible(self) -> bool:
        return self.status == "verified"


def assess_calculation(question: str, answer: PlannedAnswer) -> AnswerAssessment:
    """只核验问题全文直接给出的四则运算；不接受另写的 witness 代替原问题。

    不支持应用题、证明、等式推导、含未知量/图片的题。它们应回到已有检查点。
    使用有界 AST + Fraction，避免将模型表达式交给 eval 或无界符号求值。
    """
    value = answer.value
    if answer.kind == "choice":
        value = next((c.text for c in answer.choices if c.key.lower() == value.lower()), "")
    if answer.kind not in ("choice", "number", "expression"):
        return AnswerAssessment(source="outside_calculation_scope")
    return assess_literal(question, value)


def assess_literal(question: str, value: str) -> AnswerAssessment:
    """核验题目全文与参考值；供备课及旧脚本恢复共用。"""
    plain = normalize_math(question).replace("$", "").strip()
    matched = re.fullmatch(
        r"(?:请)?(?:计算|求)?\s*([\d\s.+*/()\-]+?)\s*"
        r"(?:等于多少|是多少|的值|=\s*(?:多少)?)?\s*[。？?！!]?",
        plain,
    )
    if matched is None or len(matched[1]) > 80:
        return AnswerAssessment(source="outside_calculation_scope")
    try:
        expected = _arithmetic(matched[1])
        actual = _arithmetic(normalize_math(value).replace("$", ""))
    except (ValueError, SyntaxError, ZeroDivisionError, OverflowError):
        return AnswerAssessment(source="outside_calculation_scope")
    return AnswerAssessment(
        status="verified" if actual == expected else "conflict", source="literal_arithmetic"
    )


def _arithmetic(text: str) -> Fraction:
    if len(text) > 80 or re.fullmatch(r"[\d\s.+*/()\-]+", text) is None:
        raise ValueError("not a literal calculation")
    tree = ast.parse(text.strip(), mode="eval")
    if len(list(ast.walk(tree))) > 40:
        raise ValueError("calculation too large")
    operations = {
        ast.Add: operator.add,
        ast.Sub: operator.sub,
        ast.Mult: operator.mul,
        ast.Div: operator.truediv,
    }

    def read(node) -> Fraction:
        if isinstance(node, ast.Constant) and type(node.value) in (int, float):
            literal = ast.get_source_segment(text.strip(), node)
            if literal is None or len(literal) > 12:
                raise ValueError("literal too large")
            return Fraction(literal)
        if isinstance(node, ast.UnaryOp) and isinstance(node.op, ast.UAdd | ast.USub):
            return read(node.operand) * (-1 if isinstance(node.op, ast.USub) else 1)
        if isinstance(node, ast.BinOp) and type(node.op) in operations:
            return operations[type(node.op)](read(node.left), read(node.right))
        raise ValueError("unsupported arithmetic")

    return read(tree.body)
