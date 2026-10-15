"""判断学生作答是否正确。与客户端 answer_matcher.dart 保持一致。

脚本中的写法：{"choice": "b"}、{"choices": ["a", "c"]}、{"number": 96, "tolerance": 0.01}、
{"text": ["进价"]}、{"any": true}；网关还支持 {"expression": "x=2"}（按 SymPy 判断等价）。
"""

from __future__ import annotations

import math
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
        if isinstance(input, TextInput | NumberInput):
            return _numeric_attempt(input.text if isinstance(input, TextInput) else input.value)[0]
        return False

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
        if not isinstance(input, TextInput | NumberInput):
            return False
        text = input.text if isinstance(input, TextInput) else input.value
        try:
            return equivalent(text, text)
        except MathError:
            return False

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


_FRACTION = re.compile(r"^(-?\d+(?:\.\d+)?)/(\d+(?:\.\d+)?)$")
_DECIMAL = re.compile(r"^[+-]?\d+(?:\.\d+)?$")
_UNIT_TAIL = re.compile(
    r"(?:[米厘分毫千公里元角度个人块平方立升克秒时天岁次本件只条张辆顷吨斤]+|cm|mm|km|kg|m|g|s|h)$"
)


def _scalar_number(text: str) -> float | None:
    if _DECIMAL.fullmatch(text):
        value = float(text)
        return value if math.isfinite(value) else None
    fraction = _FRACTION.fullmatch(text)
    if fraction:
        denominator = float(fraction[2])
        return float(fraction[1]) / denominator if denominator else None
    try:
        _, value = evaluate(text)
        return value if value is not None and math.isfinite(value) else None
    except MathError:
        return None


def _numeric_attempt(raw: str) -> tuple[bool, float | None]:
    text = _UNIT_TAIL.sub("", normalize_answer(raw).strip("$"))
    if not text or len(text) > 200:
        return False, None
    parts = text.split("=")
    # A variable label may precede a numeric result, but every calculation must agree.
    if len(parts) > 1 and re.fullmatch(r"[a-z]", parts[0]):
        parts = parts[1:]
    if len(parts) > 8:
        return False, None
    values = [_scalar_number(part) for part in parts]
    if not values or any(value is None for value in values):
        return False, None
    if any(not math.isclose(value, values[-1], rel_tol=1e-9, abs_tol=1e-9) for value in values):
        return True, None  # Parsed, contradictory calculation: a real wrong answer.
    return True, values[-1]


def parse_student_number(raw: str) -> float | None:
    """Numeric answer or verified calculation; never extract an unchecked final digit."""
    return _numeric_attempt(raw)[1]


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
