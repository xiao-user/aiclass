import pytest

from aigateway.harness.tools import MathError, equivalent, evaluate, normalize_math, solve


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
