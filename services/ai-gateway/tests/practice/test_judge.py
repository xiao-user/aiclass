"""练习的判分：选择题比选项；数值按等价判；式子按 SymPy 判；标准答案的写法有各种样子。"""

import pytest

from aigateway.bank import Reference
from aigateway.practice.judge import accepts, answer_label, judge
from aigateway.protocol.problem import ProblemOption


@pytest.mark.parametrize(
    ("given", "expected"),
    [("b", True), ("B", True), (" b ", True), ("a", False), ("", False)],
)
def test_choice(given, expected):
    assert judge(Reference("choice", "b"), given) is expected


@pytest.mark.parametrize(
    ("reference", "given", "expected"),
    [
        ("8/3", "8/3", True),
        ("8/3", "2.6666667", True),
        ("8/3", "2.67", False),  # 约等于不算，除非标准答案本身就是 2.67
        ("2.67", "2.67", True),
        ("1.6", "1.60", True),
        ("1.6", "8/5", True),
        ("-3", "−3", True),  # 减号的另一种写法
        ("3\\sqrt{3}", "3√3", True),
        ("3\\sqrt{3}", "5.196152423", True),
        ("3\\sqrt{3}", "6√3", False),
        ("40/3\\pi", "40π/3", True),
        ("50", "50°", True),  # 度数符号
        ("50", "50度", True),
        ("50", "50^\\circ", True),
        ("160", "160元", True),
        ("160", "１６０", True),  # 全角
        ("50", "", False),
        ("50", "五十", False),
    ],
)
def test_number(reference, given, expected):
    assert judge(Reference("number", reference), given) is expected


@pytest.mark.parametrize(
    ("reference", "given", "expected"),
    [
        ("y=-\\frac{1}{2}x^{2}+10x", "y=-1/2x^2+10x", True),
        ("-m-n", "-n-m", True),
        ("(2a-b)(2a-b-1)", "(2a-b-1)(2a-b)", True),
        ("-m-n", "m+n", False),
        ("x=2", "2", False),  # 方程和数值不是一回事
        ("3 n+7", "3n+7", True),
    ],
)
def test_expression(reference, given, expected):
    assert judge(Reference("expression", reference), given) is expected


def test_garbage_does_not_crash():
    for given in ("((", "1/0", "abc def ghi", "$$$", "9" * 400):
        assert judge(Reference("number", "5"), given) is False
        assert judge(Reference("expression", "x+1"), given) is False


def test_an_answer_of_the_wrong_kind_is_not_accepted():
    assert accepts(Reference("choice", "b"), "choice")
    assert not accepts(Reference("choice", "b"), "number")
    assert accepts(Reference("number", "5"), "number") and accepts(
        Reference("number", "5"), "expression"
    )
    assert not accepts(Reference("number", "5"), "choice")


def test_the_answer_label_is_ready_to_show():
    options = [ProblemOption(key="a", text="$3$"), ProblemOption(key="b", text="$4$")]
    assert answer_label(Reference("choice", "b"), options) == "B. $4$"
    assert answer_label(Reference("choice", "c"), options) == "C"  # 选项缺了，至少给字母
    assert answer_label(Reference("number", "8/3"), []) == "$8/3$"
    assert answer_label(Reference("expression", "-m-n"), []) == "$-m-n$"
