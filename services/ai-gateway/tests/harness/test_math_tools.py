import pytest

from aigateway.harness.tools import MathError, equivalent, evaluate, normalize_math, solve
from aigateway.harness.tools.mathtools import to_expr


@pytest.mark.parametrize(
    ("raw", "expected"),
    [
        ("80×(1＋20%)", "80*(1+(20/100))"),
        ("\\frac{3}{4}+1", "((3)/(4))+1"),
        ("$x^2-9$", "x^2-9"),
        ("√(16)", "sqrt(16)"),
    ],
)
def test_normalize(raw, expected):
    assert normalize_math(raw) == expected


def test_evaluate_exact_and_decimal():
    assert evaluate("80*(1+20%)") == ("96", 96.0)
    exact, decimal = evaluate("\\frac{3}{4}+1")
    assert exact == "7/4"
    assert decimal == pytest.approx(1.75)


def test_solve_linear_equation():
    assert solve("0.8x = 80*(1+20%)") == ["120"]
    assert sorted(solve("x^2-4x+3=0")) == ["1", "3"]


def test_equivalent():
    assert equivalent("2x=4", "x=2")
    assert equivalent("(x-3)(x+3)", "x^2-9")
    assert equivalent("0.5", "1/2")
    assert not equivalent("x=2", "x=3")
    assert not equivalent("x=2", "2")


def test_several_values_are_not_one_expression():
    # "各多少名"的题，模型常把两个答案写成 10, 12。以前抛出的不是 MathError，备课直接失败
    with pytest.raises(MathError):
        evaluate("10, 12")
    with pytest.raises(MathError):
        equivalent("10, 12", "10, 12")


@pytest.mark.parametrize(
    "unsafe",
    [
        "__import__('os')",
        "().__class__",
        "open('x')",
        "exec(1)",
        "9^99999",
        "x" * 300,
    ],
)
def test_rejects_unsafe_or_huge_input(unsafe):
    with pytest.raises(MathError):
        evaluate(unsafe)


@pytest.mark.parametrize(
    "text", ["((x", "(2a-b))", "2a-b)(", "x^^2", ")(", "3**", "((((", "sin(", "1/(2"]
)
def test_unparseable_input_is_a_math_error_not_a_crash(text):
    # 括号不成对时 SymPy 的解析器会抛 IndexError：学生输入什么都不能让这一轮崩掉
    with pytest.raises(MathError):
        to_expr(text)
    with pytest.raises(MathError):
        equivalent(text, "x")


def test_square_root_sign_without_brackets_is_understood():
    # 符号键输入的 √6、4√6、√x，根号后面常常不带括号
    assert normalize_math("4√6") == "4sqrt(6)"
    assert normalize_math("√x+1") == "sqrt(x)+1"
    assert normalize_math("√(2)") == "sqrt(2)"
    assert evaluate("4√6")[1] == pytest.approx(9.797958971132712)
    assert equivalent("2√3", r"2\sqrt{3}") and equivalent("√12", "2√3")
