"""从原题独立计算真值，覆盖窄验证器边界和六道示例题，避免复制脚本答案作 oracle。"""

import json
from fractions import Fraction
from pathlib import Path

import pytest

from aigateway.education.guards import AnswerLeakGuard, GuardContext, ProtectedAnswer
from aigateway.tutor.assessment import assess_calculation
from aigateway.tutor.authoring import PlannedAnswer
from aigateway.tutor.script import TutorScript


@pytest.mark.parametrize(
    ("question", "value", "status"),
    [
        ("$2+2$ 等于多少？", "4", "verified"),
        ("$2+2$ 等于多少？", "5", "conflict"),
        ("请计算 128÷(4/5)。", "160", "verified"),
        ("计算 0.1+0.2 的值。", "0.3", "verified"),
        ("计算 -(2+3)*4", "-20", "verified"),
        ("小明有2个苹果，再买2个，给出2+2的值", "4", "unverified"),
        ("计算 1/0", "0", "unverified"),
        ("计算 2**100000", "4", "unverified"),
        ("计算 __import__('os')", "4", "unverified"),
        ("计算 2+2 的值，再判断这些三角形是否全等", "4", "unverified"),
    ],
)
def test_literal_calculation_scope(question, value, status):
    answer = PlannedAnswer(kind="number", value=value)
    assert assess_calculation(question, answer).status == status


@pytest.mark.parametrize(
    ("text", "value", "public", "blocked"),
    [
        ("答案是 2。", "2", "一个数除以2等于1", True),
        ("题目给出除以2等于1。", "2", "一个数除以2等于1", False),
        ("答案是 B。", "b", "", True),
        ("所以选 B。", "b", "", True),
        ("选项 B 中给出的只是一个条件。", "b", "", False),
        ("设 b 表示底边。", "b", "", False),
    ],
)
def test_explicit_answer_assertions_without_blocking_conditions(text, value, public, blocked):
    ctx = GuardContext(protected=[ProtectedAnswer("final", (value,))], public_text=public)
    assert (AnswerLeakGuard().check(text, ctx).action != "allow") is blocked


def test_demo_answers_against_independent_math():
    root = Path(__file__).resolve().parents[4]
    records = json.loads((root / "apps/pad/assets/data/demo_tutor_scripts.json").read_text())
    scripts = {
        item["problem"]["id"]: TutorScript.from_json(item["tutor"]) for item in records["problems"]
    }
    discount = scripts["demo-discount"]
    # 原题售价 80*(1+20%)，标价再除八折；变式进价150、利润20%、九折。
    assert discount.finals[0].accept.value == float(Fraction(80) * Fraction(6, 5) / Fraction(4, 5))
    assert discount.variant.step.accept.value == float(
        Fraction(150) * Fraction(6, 5) / Fraction(9, 10)
    )
    quadratic = scripts["demo-quadratic"]
    # x²-4x+3=(x-2)²-1=(x-1)(x-3)；变式 x²-6x+5=(x-3)²-4。
    for x in (-1, 0, 1, 2, 3, 5):
        assert x * x - 4 * x + 3 == (x - 2) ** 2 - 1 == (x - 1) * (x - 3)
    vertex = next(
        c for c in quadratic.finals[0].awaiting.choices if c.key in quadratic.finals[0].accept.keys
    )
    assert "2" in vertex.text and "-1" in vertex.text
    assert quadratic.finals[1].accept.value == 3
    assert quadratic.variant.step.accept.value == 5 - 3**2
    triangle = scripts["demo-right-triangle"]
    # 同一面积的两种表示；6²+8²=10²，5²+12²=13²。
    assert 6**2 + 8**2 == 10**2 and 5**2 + 12**2 == 13**2
    assert triangle.finals[0].accept.value == float(Fraction(6 * 8, 10))
    assert (
        abs(triangle.variant.step.accept.value - float(Fraction(5 * 12, 13)))
        < triangle.variant.step.accept.tolerance
    )
    for script in scripts.values():
        assert script.assessment.source == script.variant_assessment.source == "demo_ground_truth"
