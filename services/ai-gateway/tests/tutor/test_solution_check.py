"""同类题讲解的一致性检查：自我纠正、结论和 answer 对不上（docs/product/features/tutor.md「同类题的讲解」）。

反例都是 2026-10-29 从存档里挑出来的真实讲解；正例是同一批存档里没毛病的写法，防止误报。"""

import pytest

from aigateway.tutor.authoring import LessonPlan, variant_problem
from aigateway.tutor.solution_check import solution_problem

from ..tutor_kit import SHIRT_PLAN, plan

# ---------------------------------------------------------------- 真实的坏讲解

LOOP = [
    "逐次计算：96→48→24→12→6→3→8→4→2→1→6→3→…",
    "循环段是 6,3,8,4,2,1（6 个数），从第 3 次输出开始循环",
    "(100−2)÷6=16 余 2，取循环段第 2 个数 3？不对——注意循环从第 3 次的 6 开始，第 100 次对应 (100-2) mod 6 = 2，循环段第 2 个数是 3",
    "重新核对：序列 48,24,12,6,3,8,4,2,1,6,…，第 9 次是 6，循环从第 3 次（值 6）起，周期 6；"
    "(100-2) mod 6 = 2，循环段 6,3,8,4,2,1 第 2 个是 3？——正确序列验证：第 100 次输出为 3。",
    "所以第 100 次输出的结果是 3（请以逐次验证为准）",
]
NUMBER_LINE = [
    "$B_1=2\\to B_2=-2\\to B_3=Q+(-1-(-2))$ 距离 $=1$，$B_3=-1+1=0$？不对——距离为 $|{-2}-(-1)|=1$，"
    "另一侧 $B_3=-1-1=-2$ 与已有重复？重新算：$B_3=-1+1=0$ 在 Q 右侧，按题意各点不同，$B_{10}=-10$？"
]
TWO_DIGIT = [
    "十位数字是 y=8，表示 8 个十，即 80。",
    "个位数字是 x=7，保持不变。",
    "两位数 = 10y + x = 10×8 + 7 = 87……等等，代入 x=7、y=8 应得 87；核对题中『个位是 x』即可得 87。",
]
INTEGERS = [
    "整数包括正整数、0、负整数。",
    "逐一判断：-3 是负整数，5 是正整数，0 是整数。",
    "1/2 是分数，不是整数。",
    "所以整数有 -3、0、5，共 3 个。",
]
COEFFICIENT = [
    "用分配律拆项：$\\frac{2x+5y}{4}=\\frac{2}{4}x+\\frac{5}{4}y$",
    "含 $y$ 的项是 $\\frac{5}{4}y$",
    "所以系数是 $\\frac{5}{4}$",
]
COMPASS = [
    "圆规开口没有改变，所以两脚间的距离等于 AB 的长",
    "量 A′B′ 时，另一针尖落在 B′ 的左侧（内侧），说明从 A′ 量出的开口长度超过了 A′B′，即 A′B′ 比 AB 短",
    "所以 AB>A′B′，选 A",
]


@pytest.mark.parametrize(
    ("steps", "phrase"),
    [(LOOP, "？不对"), (NUMBER_LINE, "？不对"), (TWO_DIGIT, "……等等")],
)
def test_a_solution_that_corrects_itself_is_sent_back(steps, phrase):
    problem = solution_problem("number", "6", steps)
    assert problem is not None and phrase in problem and "自我纠正" in problem


@pytest.mark.parametrize(
    "step",
    [
        "$x=3$。等等，应该是 4",
        "先得 3，再核对一遍，重新核对后是 4",
        "先得 3，重新算一遍是 4",
        "我再算一次，是 4",
        "结果是 4（请以验证为准）",
        "刚才算错了，应该是 4",
        "等一下，换个方法",
        "3——不对，是 4",
    ],
)
def test_each_way_of_changing_ones_mind_is_caught(step):
    assert solution_problem("number", "4", [step]) is not None


def test_the_conclusion_that_contradicts_the_answer_is_sent_back_with_the_sentence():
    # 答案写的是 2，讲解却数出 3 个整数：学生答 3 会被判错
    problem = solution_problem("number", "2", INTEGERS)
    assert problem is not None
    assert "所以整数有 -3、0、5，共 3 个" in problem and "answer（2）" in problem


def test_a_fraction_conclusion_is_compared_as_a_number():
    problem = solution_problem("number", "-0.4", COEFFICIENT)
    assert problem is not None and "frac{5}{4}" in problem
    assert solution_problem("number", "5/4", COEFFICIENT) is None
    assert solution_problem("number", "1.25", COEFFICIENT) is None


def test_the_option_a_solution_picks_must_be_the_answer():
    problem = solution_problem("choice", "b", COMPASS)
    assert problem is not None and "选的是 A" in problem and "answer（B）" in problem
    assert solution_problem("choice", "a", COMPASS) is None


# ---------------------------------------------------------------- 没毛病的写法不报


def test_a_negative_fraction_keeps_its_sign():
    steps = ["负数是小于 0 的数", "$-\\frac{3}{5}$ 小于 0", "所以负数是 $-\\frac{3}{5}$。"]
    assert solution_problem("number", "-0.6", steps) is None
    assert solution_problem("number", "-3/5", steps) is None
    assert solution_problem("number", "0.6", steps) is not None


@pytest.mark.parametrize(
    ("value", "steps"),
    [
        ("200", ["设标价为 $x$ 元", "$0.9x=180$", "$x=200$"]),  # 没有结论句：不判断
        ("135", ["九折就是乘以 0.9", "$150 \\times 0.9 = 135$"]),
        ("6", ["先算 $2\\times3=6$", "所以结果是 6。"]),
        ("6", ["所以 $x=2$，周长是 $2(2+1)=6$"]),  # 结论句里有几个数，答案是其中一个
        ("1200", ["所以一共是 1,200 元"]),  # 千分位
        ("200", ["所以三个数是 100,200,300，中间的是 200"]),  # 逗号隔开的几个数
        ("3.3333", ["所以结果约是 3.33"]),  # 四舍五入的写法
        ("10/3", ["所以结果约是 3.33"]),
        ("1.414", ["所以边长是 $\\sqrt{2}$"]),  # 根号、科学记数法不比较
        ("300000", ["所以结果是 $3\\times10^{5}$"]),
        ("6", ["代入检验：左边 $=10$，右边 $=10$，得到 10=10，成立"]),  # “得到”不是结论词
        ("12", ["所以面积是 $12\\text{ cm}^2$"]),
        ("135", ["所以售价是 135 元（原价 150 元）"]),
    ],
)
def test_consistent_or_unjudgeable_conclusions_pass(value, steps):
    assert solution_problem("number", value, steps) is None


@pytest.mark.parametrize(
    "steps",
    [
        ["选项 A 不对，因为它把分子分母搞反了", "选项 B 不对，因为符号错了", "所以选 C"],
        ["逐个核对：A 不对，B 不对", "答案是 C"],
        ["所以选项 C 正确"],  # 写法认不出：不判断
        ["排除 A、B、D，故选 C"],
        ["所以选 C，而不是选 A"],  # 提到别的选项不算
        ["所以应选 AB 这条线段，对应选项 C"],  # “选 AB”是两个点，不是选项 A
    ],
)
def test_option_walkthroughs_are_not_mistaken_for_corrections(steps):
    assert solution_problem("choice", "c", steps) is None


def test_etc_inside_a_sentence_is_not_a_correction():
    steps = ["整数、分数等等，都是有理数", "所以共有 3 个有理数"]
    assert solution_problem("number", "3", steps) is None


def test_expressions_and_texts_only_get_the_correction_check():
    assert solution_problem("expression", "2x+1", ["所以结果是 2x+3"]) is None
    assert solution_problem("expression", "2x+1", ["先写成 2x+3？不对——重新算"]) is not None
    assert solution_problem("text", "对称", ["没有结论句"]) is None


# ---------------------------------------------------------------- 接到备课上


def _with_variant(**fields) -> LessonPlan:
    variant = dict(SHIRT_PLAN["variant"], **fields)
    return LessonPlan.model_validate(plan(variant=variant))


def test_a_plan_without_a_variant_has_nothing_to_check():
    assert variant_problem(LessonPlan.model_validate(plan(variant=None))) is None


def test_the_shirt_plan_fixture_is_consistent():
    assert variant_problem(LessonPlan.model_validate(SHIRT_PLAN)) is None


def test_a_choice_answer_is_compared_by_its_letter_in_either_case():
    options = ["$\\frac{1}{3}$", "2", "3"]
    steps = ["比较大小", "所以选 B"]
    for written in ("b", "B"):
        data = _with_variant(
            answer={"kind": "choice", "value": written}, options=options, solution_steps=steps
        )
        assert variant_problem(data) is None
    bad = _with_variant(
        answer={"kind": "choice", "value": "a"}, options=options, solution_steps=steps
    )
    assert "选的是 B" in (variant_problem(bad) or "")


def test_the_variant_of_a_plan_is_checked_against_its_own_number():
    bad = _with_variant(solution_steps=["设标价为 $x$ 元", "$0.9x=180$", "所以标价是 210 元"])
    assert "210" in (variant_problem(bad) or "")
