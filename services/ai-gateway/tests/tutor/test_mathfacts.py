"""程序先验算新微问题里的式子（审核少一次调用工具的模型往返）；算不了的返回 None，走带工具的审核。"""

import pytest

from aigateway.tutor.mathfacts import MAX_FORMULAS, question_facts


@pytest.mark.parametrize(
    ("question", "facts"),
    [
        ("先不看原题：$(-2)^2$ 等于多少？", ("(-2)^2 = 4",)),
        ("$-3^2$ 等于多少？", ("-3^2 = -9",)),  # 括号的位置决定结果，程序按数学规则算
        ("用分配律把 2 乘进括号：$2(x-1)=$ ？", ("2(x-1) = 2*x - 2",)),  # 末尾的"="不算式子的一部分
        ("先看个更小的方程：$x+5=26$，那么 $x$ 等于多少？", ("x+5=26 的解：x = 21",)),
        ("$x^2-5x+6=0$ 的两个根是？", ("x^2-5x+6=0 的解：x = 2 或 3",)),
        (
            "$\\frac{1}{2}+\\frac{1}{3}$ 等于多少？",
            ("\\frac{1}{2}+\\frac{1}{3} = 5/6（约 0.8333）",),
        ),
        ("$1+1$ 和 $1+1$ 一样吗？", ("1+1 = 2",)),  # 重复的式子只算一次
    ],
)
def test_formulas_the_program_can_compute_are_returned_with_their_results(question, facts):
    assert question_facts(question) == facts


@pytest.mark.parametrize(
    "question",
    [
        "-3 的相反数是多少？",  # 没有式子
        "$5$ 的相反数是多少？",  # 只有一个数
        "$x$ 等于多少？",  # 只有一个字母
        "$\\text{原价}=120$ 元",  # 带文字，不是式子
        "去括号：$2(x-3)=2x-6$ 对吗？",  # 恒等式：解不是一个具体的数
        "$2^2=5$ 对吗？",  # 没有未知数的等式
        "已知 $x+y=3$，求 $x$。",  # 两个未知数
        "$1+1$ 和 $2+2$ 和 $3+3$ 和 $4+4$ 和 $5+5$ 和 $6+6$ 和 $7+7$",  # 式子太多
        "先算 $1+1$，再看 $\\text{图}$",  # 有一个算不出来，整体不用程序结果
    ],
)
def test_anything_the_program_cannot_fully_compute_goes_back_to_the_tool_review(question):
    assert question_facts(question) is None


def test_the_formula_limit_is_exclusive():
    within = " ".join(f"${n}+{n}$" for n in range(1, MAX_FORMULAS + 1))
    assert question_facts(within) is not None
    assert question_facts(within + f" ${MAX_FORMULAS + 1}+1$") is None
