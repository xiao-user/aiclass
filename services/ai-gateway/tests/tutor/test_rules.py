"""提示阶梯与答案判定：与客户端 hint_policy_test.dart、answer_matcher_test.dart 相同的用例。"""

from datetime import timedelta

import pytest

from aigateway.protocol.base import HintLockReason, HintStrictness
from aigateway.protocol.tutor import ChoiceInput, NumberInput, TextInput
from aigateway.tutor.answers import AnswerSpec, ExpressionAnswer, NumberAnswer, parse_student_number
from aigateway.tutor.hint_policy import HintPolicy


def evaluate(strictness, *, used=0, attempts=0, since_hint_attempts=0, since=0):
    return HintPolicy(strictness).evaluate(
        used_level=used,
        attempts_in_step=attempts,
        attempts_since_last_hint=since_hint_attempts,
        since_last_hint=timedelta(seconds=since),
    )


def test_standard_l1_always_available():
    assert evaluate(HintStrictness.standard).available


def test_standard_l2_requires_try_and_reports_countdown():
    locked = evaluate(HintStrictness.standard, used=1, since=20)
    assert not locked.available
    assert locked.locked_reason == HintLockReason.try_first
    assert locked.unlock_after_seconds == 40
    assert evaluate(HintStrictness.standard, used=1, since_hint_attempts=1).available


def test_standard_l2_unlocks_after_60_seconds():
    assert evaluate(HintStrictness.standard, used=1, since=61).available


def test_standard_l4_needs_two_attempts():
    locked = evaluate(HintStrictness.standard, used=3, attempts=1, since_hint_attempts=1)
    assert locked.locked_reason == HintLockReason.need_attempts
    assert locked.attempts_needed == 1
    assert evaluate(HintStrictness.standard, used=3, attempts=2, since_hint_attempts=1).available


def test_exhausted_after_four_levels():
    state = evaluate(HintStrictness.standard, used=4, attempts=5)
    assert not state.available
    assert state.locked_reason == HintLockReason.max_reached


def test_lenient_any_level_anytime():
    assert evaluate(HintStrictness.lenient, used=3).available


def test_strict_l4_needs_three_attempts():
    locked = evaluate(HintStrictness.strict, used=3, attempts=2, since_hint_attempts=1)
    assert locked.attempts_needed == 1
    assert evaluate(HintStrictness.strict, used=3, attempts=3, since_hint_attempts=1).available


@pytest.mark.parametrize(
    ("raw", "expected"),
    [
        ("120", 120),
        ("4.8", 4.8),
        ("-1", -1),
        ("24/5", 4.8),
        ("１２０元", 120),
        ("−1", -1),
        (" 96 元 ", 96),
        ("不知道", None),
        ("3/0", None),
        ("", None),
    ],
)
def test_parse_student_number(raw, expected):
    assert parse_student_number(raw) == expected


@pytest.mark.parametrize(
    ("raw", "expected"),
    [
        ("4√6", 9.797958971132712),
        ("√2", 1.4142135623730951),
        ("4√6米", 9.797958971132712),
        ("4\\sqrt{6}", 9.797958971132712),
        ("5π", 15.707963267948966),
        ("2.5×10^4", 25000),
        ("3×4", 12),
        ("2^3", 8),
        ("√", None),
        ("π是什么", None),
    ],
)
def test_gateway_also_reads_radicals_pi_and_powers(raw, expected):
    """网关的扩展（客户端模拟服务没有）：真题里常见的 4√6、5π、2.5×10^4，学生用符号键输入。"""
    assert parse_student_number(raw) == expected


def test_a_radical_answer_can_be_typed_with_the_symbol_keys():
    spec = NumberAnswer(9.797958971132712, tolerance=1e-3)
    for typed in ("4√6", "4*sqrt(6)", "4\\sqrt{6}", "9.798"):
        assert spec.matches(TextInput(text=typed)) and spec.matches(NumberInput(value=typed))
    for typed in ("2√6", "9.8", "4√5"):
        assert spec.can_evaluate(TextInput(text=typed)) and not spec.matches(TextInput(text=typed))


def test_number_answer_with_tolerance_and_text_input():
    spec = NumberAnswer(4.615, tolerance=0.01)
    assert spec.matches(NumberInput(value="4.62"))
    assert spec.matches(TextInput(text="60/13"))
    assert not spec.matches(NumberInput(value="4.7"))
    assert not spec.can_evaluate(TextInput(text="不会"))


def test_choice_ignores_case():
    spec = AnswerSpec.from_json({"choice": "b"})
    assert spec.matches(ChoiceInput(key="B"))
    assert not spec.matches(ChoiceInput(key="a"))


def test_expression_answer_uses_sympy_equivalence():
    spec = ExpressionAnswer("(x-3)(x+3)")
    assert spec.matches(TextInput(text="x^2-9"))
    assert spec.matches(TextInput(text="(x+3)(x-3)"))
    assert not spec.matches(TextInput(text="(x-3)^2"))
    assert not spec.matches(TextInput(text="不会"))


@pytest.mark.parametrize(
    "raw,expected",
    [
        ("－7+10=3", 3),
        ("-7+10", 3),
        ("x=-7+10=3", 3),
        ("(1+2)*2=6", 6),
        ("1+1=3", None),
        ("-7+10=4", None),
        ("不是3", None),
        ("3不对", None),
        ("4√6=4√6", 9.797958971132712),
    ],
)
def test_complete_calculation_is_verified_not_just_last_number(raw, expected):
    assert parse_student_number(raw) == expected


def test_contradictory_numeric_chain_is_evaluable_but_wrong():
    spec = NumberAnswer(3.0)
    bad = TextInput(text="1+1=3")
    assert spec.can_evaluate(bad) and not spec.matches(bad)
