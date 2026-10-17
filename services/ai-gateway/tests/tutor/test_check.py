"""打字写的最终答案：核对之前，程序先看话里有没有这一问的核验值（check.py 的底线）。"""

import pytest

from aigateway.protocol.base import AwaitingKind, TutorPhase
from aigateway.protocol.tutor import AwaitingInput, InputChoice
from aigateway.tutor.answers import ChoiceAnswer, ExpressionAnswer, NumberAnswer, TextAnswer
from aigateway.tutor.check import expected_of, mentions
from aigateway.tutor.script import ScriptStep


def final(accept, kind=AwaitingKind.number, choices=(), unit=None) -> ScriptStep:
    return ScriptStep(
        id="final",
        phase=TutorPhase.answer,
        ask=[{"type": "question", "markdown": "回到原题：请提交这道题的最终答案。"}],
        awaiting=AwaitingInput(kind=kind, choices=list(choices), unit=unit),
        accept=accept,
    )


ABS_OPTIONS = [
    InputChoice(key="a", text="-5"),
    InputChoice(key="b", text="$\\frac{1}{2}$"),
    InputChoice(key="c", text="-1"),
    InputChoice(key="d", text="$\\sqrt{2}$"),
]


@pytest.mark.parametrize(
    ("text", "seen"),
    [
        ("周长是20厘米", True),
        ("（1）周长是20厘米；（2）面积是21平方厘米。", True),
        ("我算出来是 20", True),
        ("x=20", True),
        ("（20）", False),  # 小问编号不是答案
        ("第20题我不会", False),
        ("周长是 21 厘米", False),
        ("周长是-20", False),  # 正负号要一致
    ],
)
def test_numbers_are_found_by_value_not_by_digits(text, seen):
    assert mentions(final(NumberAnswer(20.0)), text) is seen


@pytest.mark.parametrize(
    ("text", "seen"),
    [
        ("相反数是-5", True),
        ("x=−5", True),  # 全角 / 数学负号
        ("是 －5", True),
        ("3-5", False),  # 减法里的 5 不是 -5
        ("是 5", False),
    ],
)
def test_negative_numbers_keep_their_sign(text, seen):
    assert mentions(final(NumberAnswer(-5.0)), text) is seen


@pytest.mark.parametrize("text", ["1/2", "$\\frac{1}{2}$", "0.5", "等于二分之一，也就是 1/2"])
def test_fractions_and_decimals_are_the_same_number(text):
    assert mentions(final(NumberAnswer(0.5)), text)


@pytest.mark.parametrize(
    ("text", "seen"),
    [
        ("选B", True),
        ("答案是 b", True),
        ("1/2 的绝对值最小", True),  # 最近一次真实会话里学生打的
        ("$\\frac{1}{2}$ 最小", True),
        ("-1/2 最小", False),
        ("是 -5 吧", False),
        ("我觉得是 A", False),
    ],
)
def test_a_choice_is_seen_by_its_letter_or_its_content(text, seen):
    step = final(ChoiceAnswer(frozenset({"b"})), AwaitingKind.choice, ABS_OPTIONS)
    assert mentions(step, text) is seen


def test_a_text_option_is_seen_when_its_words_are_written():
    options = [InputChoice(key="a", text="长和宽的和"), InputChoice(key="b", text="绕一圈的总长度")]
    step = final(ChoiceAnswer(frozenset({"b"})), AwaitingKind.choice, options)
    assert mentions(step, "周长是绕一圈的总长度")
    assert not mentions(step, "周长是长和宽的和")


@pytest.mark.parametrize(
    ("text", "seen"),
    [
        ("解得 x=7", True),
        ("x = 7，代回去也对", True),
        ("2x=14", True),
        ("x=8", False),
        ("7", False),
    ],
)
def test_expressions_are_compared_by_equivalence(text, seen):
    assert mentions(final(ExpressionAnswer("x=7"), AwaitingKind.text), text) is seen


def test_text_answers_use_their_key_words():
    step = final(TextAnswer(("全等",)), AwaitingKind.text)
    assert mentions(step, "所以两个三角形全等")
    assert not mentions(step, "所以两个三角形相似")


def test_the_checker_sees_the_verified_value_in_a_readable_form():
    assert expected_of(final(NumberAnswer(20.0), unit="厘米")) == ("20厘米",)
    assert expected_of(final(NumberAnswer(1 / 3))) == ("1/3（约 0.333333）",)
    choice = final(ChoiceAnswer(frozenset({"b"})), AwaitingKind.choice, ABS_OPTIONS)
    assert expected_of(choice) == ("选 B（$\\frac{1}{2}$）",)
