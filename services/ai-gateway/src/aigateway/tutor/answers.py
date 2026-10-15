"""判断学生作答是否正确。与客户端 answer_matcher.dart 保持一致。

脚本中的写法：{"choice": "b"}、{"choices": ["a", "c"]}、{"number": 96, "tolerance": 0.01}、
{"text": ["进价"]}、{"any": true}；网关还支持 {"expression": "x=2"}（按 SymPy 判断等价）。
"""

from __future__ import annotations

import re
from abc import ABC, abstractmethod
from dataclasses import dataclass
from typing import Any

from ..harness.tools.mathtools import MathError, equivalent, evaluate
from ..protocol.tutor import ChoiceInput, NumberInput, StudentInput, TextInput


class AnswerSpec(ABC):
    @staticmethod
    def from_json(json: dict[str, Any]) -> AnswerSpec:
        if "choice" in json:
            return ChoiceAnswer(frozenset({str(json["choice"]).lower()}))
        if "choices" in json:
            return ChoiceAnswer(frozenset(str(c).lower() for c in json["choices"]))
        if "number" in json:
            return NumberAnswer(float(json["number"]), float(json.get("tolerance", 1e-6)))
        if "expression" in json:
            return ExpressionAnswer(str(json["expression"]))
        if "text" in json:
            return TextAnswer(tuple(str(t) for t in json["text"]))
        return AnyAnswer()

    @abstractmethod
    def can_evaluate(self, input: StudentInput) -> bool:
        """这条输入能不能拿来判断（例如期望数字，学生却输入了一句话）。"""

    @abstractmethod
    def matches(self, input: StudentInput) -> bool: ...

    def protected_values(self) -> tuple[str, ...]:
        """这一步的答案（学生作答前不能出现在 AI 的话里）。"""
        return ()


@dataclass(frozen=True)
class ChoiceAnswer(AnswerSpec):
    keys: frozenset[str]

    def can_evaluate(self, input: StudentInput) -> bool:
        return isinstance(input, ChoiceInput) or (
            isinstance(input, TextInput) and bool(re.fullmatch(r"[A-Fa-f]", input.text.strip()))
        )

    def matches(self, input: StudentInput) -> bool:
        key = (
            input.key
            if isinstance(input, ChoiceInput)
            else (input.text.strip() if isinstance(input, TextInput) else "")
        )
        return key.lower() in self.keys

    def protected_values(self) -> tuple[str, ...]:
        return tuple(
            f"{prefix}{key}"
            for key in self.keys
            for prefix in ("选", "选择", "选项是", "答案是", "答案为")
        )


@dataclass(frozen=True)
class NumberAnswer(AnswerSpec):
    value: float
    tolerance: float = 1e-6

    def can_evaluate(self, input: StudentInput) -> bool:
        return _number_of(input) is not None

    def matches(self, input: StudentInput) -> bool:
        n = _number_of(input)
        return n is not None and abs(n - self.value) <= self.tolerance

    def protected_values(self) -> tuple[str, ...]:
        v = self.value
        return (str(int(v)) if v.is_integer() else f"{v:g}",)


@dataclass(frozen=True)
class ExpressionAnswer(AnswerSpec):
    """式子或方程，例如 (x-3)(x+3)、x=2。数值输入也可以判断。"""

    expression: str

    def can_evaluate(self, input: StudentInput) -> bool:
        return isinstance(input, TextInput | NumberInput)

    def matches(self, input: StudentInput) -> bool:
        text = input.text if isinstance(input, TextInput) else getattr(input, "value", "")
        try:
            return equivalent(text, self.expression)
        except MathError:
            return False

    def protected_values(self) -> tuple[str, ...]:
        return (self.expression,)


@dataclass(frozen=True)
class TextAnswer(AnswerSpec):
    accepted: tuple[str, ...]

    def can_evaluate(self, input: StudentInput) -> bool:
        return isinstance(input, TextInput)

    def matches(self, input: StudentInput) -> bool:
        if not isinstance(input, TextInput):
            return False
        text = normalize_answer(input.text)
        return any(normalize_answer(a) in text for a in self.accepted)


@dataclass(frozen=True)
class AnyAnswer(AnswerSpec):
    """任何非空回答都算完成（例如"用自己的话说说题意"）。"""

    def can_evaluate(self, input: StudentInput) -> bool:
        return isinstance(input, TextInput | NumberInput)

    def matches(self, input: StudentInput) -> bool:
        if isinstance(input, TextInput):
            return bool(input.text.strip())
        if isinstance(input, NumberInput):
            return bool(input.value.strip())
        return False


def _number_of(input: StudentInput) -> float | None:
    if isinstance(input, NumberInput):
        return parse_student_number(input.value)
    if isinstance(input, TextInput):
        return parse_student_number(input.text)
    return None


_TRAILING_UNIT = re.compile(r"[^0-9./\-]+$")
_FRACTION = re.compile(r"^(-?\d+(?:\.\d+)?)/(\d+(?:\.\d+)?)$")
_DECIMAL = re.compile(r"^-?\d+(?:\.\d+)?$")


# 含根号、π、乘方、乘号的数值答案（4√6、5π、2.5×10^4）：学生用符号键输入，交给 SymPy 算出数值再比。
# 这是网关的扩展（客户端模拟服务的 answer_matcher 只认小数和分数；演示题里没有这类答案）
_SYMBOLIC = re.compile(r"[√π^×÷·]|\\(?:sqrt|pi|frac|times|cdot|div)|sqrt|pi")
# 末尾的单位：只认常见单位用字（米、厘、平方、元、度……），"π是什么"这样的一句话不是数
_UNIT_TAIL = re.compile(r"[米厘分毫千公里元角度个人块平方立升克秒时天岁次本件只条张辆顷吨斤]+$")


def _symbolic_number(text: str) -> float | None:
    try:
        _, decimal = evaluate(_UNIT_TAIL.sub("", text))  # "4√6米" 去掉单位再算
    except MathError:
        return None
    return decimal


def parse_student_number(raw: str) -> float | None:
    """解析学生输入的数字：支持全角字符、负号、小数、分数（3/4）、带单位（96元），
    以及带根号、π、乘方的写法（4√6、5π、2.5×10^4）。"""
    normalized = normalize_answer(raw)
    if _SYMBOLIC.search(normalized):
        value = _symbolic_number(normalized)
        if value is not None:
            return value
    s = _TRAILING_UNIT.sub("", normalized)
    if not s:
        return None
    fraction = _FRACTION.match(s)
    if fraction:
        denominator = float(fraction.group(2))
        return None if denominator == 0 else float(fraction.group(1)) / denominator
    if not _DECIMAL.match(s):
        return None
    return float(s)


def normalize_answer(raw: str) -> str:
    out: list[str] = []
    for ch in raw.strip():
        code = ord(ch)
        if 0xFF01 <= code <= 0xFF5E:  # 全角 ASCII 转半角
            out.append(chr(code - 0xFEE0))
        elif code in (0x2212, 0x2014):  # − —
            out.append("-")
        elif code == 0x3002:  # 。
            out.append(".")
        elif code not in (0x20, 0x3000):
            out.append(ch)
    return "".join(out).lower()
