"""题目里的原话（tutor/quotes.py）：`mark` 的原话在题干 / 选项里只认一处，返回题目里的原样写法。"""

import pytest

from aigateway.protocol.problem import Problem
from aigateway.tutor.quotes import MAX_QUOTE, ProblemQuotes, QuoteMatch, fold, formula_spans

DISCOUNT = Problem.model_validate(
    {
        "id": "p1",
        "stem": "某商店将进价为 80 元的商品按标价的八折出售，仍可获利 $20\\%$。求该商品的标价是多少元？",
    }
)
CHOICE = Problem.model_validate(
    {
        "id": "p2",
        "type": "choice",
        "stem": "下列各数中，绝对值最小的数是（　　）",
        "options": [
            {"key": "a", "text": "-5"},
            {"key": "b", "text": "$\\frac{1}{2}$"},
            {"key": "c", "text": "-1"},
            {"key": "d", "text": "$\\sqrt{2}$"},
        ],
    }
)


def find(problem, quote, option=None):
    return ProblemQuotes(problem).find(quote, option)


def test_a_quote_copied_exactly_comes_back_as_it_is():
    assert find(DISCOUNT, "按标价的八折出售") == QuoteMatch("按标价的八折出售")


def test_spaces_and_full_width_digits_do_not_matter_but_the_original_is_returned():
    assert find(DISCOUNT, "进价为80元") == QuoteMatch("进价为 80 元")
    assert find(DISCOUNT, "进价为８０元") == QuoteMatch("进价为 80 元")


def test_a_quote_reaching_into_a_formula_takes_the_whole_formula():
    assert find(DISCOUNT, "仍可获利20%") == QuoteMatch("仍可获利 $20\\%$")
    assert find(DISCOUNT, "$20\\%$") == QuoteMatch("$20\\%$")
    assert find(DISCOUNT, "20%") == QuoteMatch("$20\\%$")


def test_latex_commands_and_symbols_are_the_same_thing():
    angle = Problem.model_validate(
        {"id": "p3", "stem": "已知 $\\angle A = 40^\\circ$，求 $\\angle A$ 的余角。"}
    )
    assert find(angle, "∠A=40°") == QuoteMatch("$\\angle A = 40^\\circ$")
    times = Problem.model_validate({"id": "p4", "stem": "计算：$3\\times 4 + 5$ 的值。"})
    assert find(times, "3×4+5") == QuoteMatch("$3\\times 4 + 5$")


def test_a_quote_that_appears_twice_is_not_a_place():
    twice = Problem.model_validate({"id": "p5", "stem": "甲有 3 本书，乙有 3 本书，一共几本？"})
    assert find(twice, "有 3 本书") is None
    assert find(twice, "甲有 3 本书") == QuoteMatch("甲有 3 本书")


def test_a_quote_may_not_cut_a_number_or_a_letter_word():
    assert find(DISCOUNT, "8") is None
    decimal = Problem.model_validate({"id": "p6", "stem": "打 0.8 折以后卖 64 元"})
    assert find(decimal, "8") is None
    assert find(decimal, "0.8") == QuoteMatch("0.8")
    letters = Problem.model_validate({"id": "p7", "stem": "在 $\\triangle ABC$ 中，$AB=5$"})
    assert find(letters, "BC") is None
    assert find(letters, "AB=5") == QuoteMatch("$AB=5$")


def test_a_quote_not_in_the_problem_is_dropped():
    assert find(DISCOUNT, "进价为 90 元") is None
    assert find(DISCOUNT, "") is None


def test_a_quote_longer_than_the_limit_is_dropped():
    long = Problem.model_validate({"id": "p8", "stem": "长" * 30 + "短" * 30})
    assert find(long, "长" * 30 + "短" * (MAX_QUOTE - 30)) is not None
    assert find(long, "长" * 30 + "短" * (MAX_QUOTE - 29)) is None


def test_options_are_searched_and_named():
    assert find(CHOICE, "$\\frac{1}{2}$") == QuoteMatch("$\\frac{1}{2}$", "b")
    assert find(CHOICE, "\\frac{1}{2}", option="B") == QuoteMatch("$\\frac{1}{2}$", "b")
    assert find(CHOICE, "B. $\\frac{1}{2}$") == QuoteMatch("$\\frac{1}{2}$", "b")


def test_the_same_text_in_two_options_needs_the_option_letter():
    twice = Problem.model_validate(
        {
            "id": "p9",
            "type": "choice",
            "stem": "哪个对？",
            "options": [{"key": "a", "text": "大于 1"}, {"key": "b", "text": "大于 1 的数"}],
        }
    )
    assert find(twice, "大于 1") is None
    assert find(twice, "大于 1", option="a") == QuoteMatch("大于 1", "a")


def test_a_wrong_option_letter_still_finds_a_unique_quote():
    assert find(CHOICE, "绝对值最小的数", option="c") == QuoteMatch("绝对值最小的数")


def test_an_option_label_in_the_quote_is_dropped_even_when_the_letter_is_given():
    assert find(CHOICE, "B. $\\frac{1}{2}$", option="b") == QuoteMatch("$\\frac{1}{2}$", "b")
    assert find(CHOICE, "A. -5", option="a") == QuoteMatch("-5", "a")


def test_quotes_inside_a_table_are_not_marked():
    table = Problem.model_validate(
        {
            "id": "p10",
            "stem": "下表是某班的成绩：\n| 等级 | 人数 |\n| --- | --- |\n| 优秀 | 12 |\n求优秀率。",
        }
    )
    assert find(table, "优秀 | 12") is None
    assert find(table, "12") is None
    assert find(table, "求优秀率") == QuoteMatch("求优秀率")


def test_folding_keeps_track_of_where_each_character_came_from():
    folded = fold("获利 $20\\%$。")
    assert folded.chars == "获利20%。"
    assert (folded.starts[4], folded.ends[4]) == (6, 8)


def test_formula_spans_include_both_dollars_and_skip_unclosed_ones():
    assert formula_spans("a $x$ b $$y$$ c") == [(2, 5), (8, 13)]
    assert formula_spans("价格是 \\$5，$x") == []


@pytest.mark.parametrize(
    "quote",
    ["求该商品的标价是多少元", "求该商品的标价是多少元？", "标价是多少元"],
)
def test_the_question_can_be_marked(quote):
    assert find(DISCOUNT, quote) is not None
