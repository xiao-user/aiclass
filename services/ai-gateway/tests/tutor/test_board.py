"""板书的状态机（tutor/board.py）：一拍能不能上板，动作怎么收，数字和结论怎么核对。"""

import pytest

from aigateway.protocol.problem import Problem
from aigateway.tutor.board import (
    MAX_ACTS,
    MAX_BEATS,
    MAX_CARDS,
    MAX_CONTENT,
    MAX_LINES_PER_CARD,
    MAX_SAY,
    Board,
    Verified,
    equality_problem,
)
from aigateway.tutor.quotes import ProblemQuotes

SHIRT = Verified(numbers=(160.0,))
ABS = Verified(letters=frozenset({"b"}))


def card(card_id="c1", kind="step", title=None, at=0):
    return {
        "do": "card",
        "at": at,
        "card": card_id,
        "kind": kind,
        **({"title": title} if title else {}),
    }


def write(line, content, kind="formula", at=0):
    return {"do": "write", "at": at, "line": line, "kind": kind, "content": content}


def beat(say="先看已知条件。", *acts):
    return {"say": say, "acts": list(acts)}


# ---------------------------------------------------------------- 结构：动作不合格只丢动作


def test_a_beat_with_cards_and_lines_goes_onto_the_board():
    board = Board()
    result = board.admit(
        beat("设标价为 $x$ 元。", card("c1", "step", "第一步"), write("l1", "0.8x=128"))
    )
    assert result.beat == {
        "say": "设标价为 $x$ 元。",
        "acts": [
            {"do": "card", "at": 0, "card": "c1", "kind": "step", "title": "第一步"},
            {"do": "write", "at": 0, "line": "l1", "kind": "formula", "content": "0.8x=128"},
        ],
    }
    assert result.notes == ()
    assert (board.cards, board.lines, board.beats) == (["c1"], {"l1": 0}, 1)


def test_marks_may_point_at_lines_from_earlier_beats_or_the_same_beat():
    board = Board()
    board.admit(beat("a", card(), write("l1", "0.8x=128")))
    later = board.admit(
        beat(
            "b",
            write("l2", "x=160"),
            {"do": "highlight", "line": "l1", "at": 1},
            {"do": "circle", "line": "l2"},
        )
    )
    assert [a["do"] for a in later.beat["acts"]] == ["write", "highlight", "circle"]


@pytest.mark.parametrize("mark", ["highlight", "underline", "circle"])
def test_a_mark_pointing_at_nothing_is_dropped_but_the_beat_stays(mark):
    board = Board()
    result = board.admit(beat("先看这一行。", card(), {"do": mark, "line": "l9"}))
    assert result.beat is not None
    assert [a["do"] for a in result.beat["acts"]] == ["card"]
    assert "not on the board" in result.notes[0]


def test_a_repeated_line_id_or_card_id_is_dropped():
    board = Board()
    board.admit(beat("a", card("c1"), write("l1", "1+1=2")))
    result = board.admit(beat("b", card("c1"), write("l1", "2+2=4"), write("l2", "3+3=6")))
    assert [a.get("line") or a["card"] for a in result.beat["acts"]] == ["l2"]
    assert len(result.notes) == 2


def test_an_unknown_act_or_a_non_object_act_is_dropped():
    board = Board()
    result = board.admit(
        beat("a", card(), {"do": "sparkle", "line": "l1"}, "oops", write("l1", "1+1=2"))
    )
    assert [a["do"] for a in result.beat["acts"]] == ["card", "write"]
    assert len(result.notes) == 2


def test_writing_without_a_card_opens_a_step_card_first():
    board = Board()
    result = board.admit(beat("一二三四五六", write("l1", "1+1=2", at=3)))
    assert result.beat["acts"][0] == {"do": "card", "at": 3, "card": "auto", "kind": "step"}
    assert board.cards == ["auto"]


def test_a_card_with_an_unknown_kind_becomes_a_step_card():
    board = Board()
    result = board.admit(beat("a", card("c1", "banana")))
    assert result.beat["acts"][0]["kind"] == "step"


def test_at_is_clamped_into_the_sentence_and_junk_becomes_zero():
    board = Board()
    result = board.admit(
        beat(
            "六个字的话呀。", card(at=99), write("l1", "1+1=2", at=-4), write("l2", "2+2=4", at="x")
        )
    )
    assert [a["at"] for a in result.beat["acts"]] == [7, 0, 0]


def test_a_formula_line_loses_its_dollar_signs():
    board = Board()
    result = board.admit(beat("a", card(), write("l1", "$0.8x=128$")))
    assert result.beat["acts"][1]["content"] == "0.8x=128"


def test_a_line_with_no_content_or_too_much_is_dropped():
    board = Board()
    result = board.admit(beat("a", card(), write("l1", ""), write("l2", "字" * (MAX_CONTENT + 1))))
    assert [a["do"] for a in result.beat["acts"]] == ["card"]


def test_the_limits_on_acts_cards_and_lines():
    board = Board()
    many = [card(f"c{i}") for i in range(MAX_ACTS + 3)]
    assert len(board.admit(beat("a", *many)).beat["acts"]) == MAX_ACTS

    board = Board()
    for i in range(MAX_CARDS):
        board.admit(beat("a", card(f"c{i}")))
    result = board.admit(beat("b", card("one-too-many")))
    assert result.beat["acts"] == [] and board.cards[-1] == f"c{MAX_CARDS - 1}"

    board = Board()
    board.admit(beat("a", card()))
    for i in range(MAX_LINES_PER_CARD):
        board.admit(beat("a", write(f"l{i}", f"{i}+1={i + 1}")))
    result = board.admit(beat("b", write("extra", "1+1=2")))
    assert "extra" not in board.lines and result.beat["acts"] == []


def test_a_new_card_starts_a_fresh_line_count():
    board = Board()
    board.admit(beat("a", card("c1")))
    for i in range(MAX_LINES_PER_CARD):
        board.admit(beat("a", write(f"a{i}", f"{i}+1={i + 1}")))
    board.admit(beat("b", card("c2"), write("b0", "1+1=2")))
    assert board.lines["b0"] == 1


# ---------------------------------------------------------------- 整拍：话本身不合格就丢


@pytest.mark.parametrize("raw", [None, "字符串", [], {"acts": []}, {"say": "  "}, {"say": 3}])
def test_things_that_are_not_a_beat_are_dropped(raw):
    assert Board().admit(raw).beat is None


def test_a_beat_that_cannot_be_read_in_one_go_is_dropped():
    assert Board().admit(beat("字" * (MAX_SAY + 1))).beat is None
    assert Board().admit(beat("字" * MAX_SAY)).beat is not None


def test_no_more_than_the_maximum_number_of_beats():
    board = Board()
    for i in range(MAX_BEATS):
        assert board.admit(beat(f"第 {i} 拍")).beat is not None
    assert board.full and board.admit(beat("再来一拍")).beat is None


@pytest.mark.parametrize(
    "say",
    [
        "$x=3$？不对——重新算。",
        "算错了，应该是 4。",
        "等等，我再算一次。",
        "请以验证为准。",
    ],
)
def test_self_correction_in_the_words_drops_the_beat(say):
    result = Board().admit(beat(say, card(), write("l1", "1+1=2")))
    assert result.beat is None and "self-correction" in result.notes[0]


def test_self_correction_on_the_board_drops_the_beat_too():
    result = Board().admit(beat("看这一行。", card(), write("l1", "等一下，这里不对", "text")))
    assert result.beat is None


def test_a_dropped_beat_leaves_nothing_on_the_board():
    board = Board()
    board.admit(beat("等一下，算错了。", card("c1"), write("l1", "1+1=2")))
    assert (board.cards, board.lines, board.beats) == ([], {}, 0)
    assert board.admit(beat("a", card("c1"), write("l1", "1+1=2"))).beat is not None


def test_a_question_in_the_words_drops_the_beat():
    assert Board().admit(beat("你觉得为什么呢？")).beat is None
    assert Board().admit(beat("先看条件。你觉得呢?")).beat is None
    assert Board().admit(beat("为什么要这样？因为八折是 0.8。")).beat is not None


def test_moderation_applies_to_words_titles_and_lines():
    board = Board(blocked=lambda text: "赌博" in text)
    assert board.admit(beat("赌博不好。")).beat is None
    assert board.admit(beat("a", card(title="赌博"))).beat is None
    assert board.admit(beat("a", card(), write("l1", "赌博", "text"))).beat is None
    assert board.admit(beat("a", card(), write("l1", "1+1=2"))).beat is not None


# ---------------------------------------------------------------- 数字：纯数字的连等式必须相等


@pytest.mark.parametrize(
    "text",
    [
        "80 \\times 0.8 = 64",
        "128 \\div 0.8 = 160",
        "\\frac{1}{2} + \\frac{1}{3} = \\frac{5}{6}",
        "1 + 1 = 2 = 4 \\div 2",
        "20\\% = 0.2",
        "\\frac{1}{3} = 0.33",  # 四舍五入
        "\\frac{2}{3} = 0.66",  # 截断也认
        "|-5| = 5",
        "2^3 = 8",
        "(-3) \\times (-4) = 12",
        "$80 \\times 0.8 = 64$，所以售价是 64 元。",
    ],
)
def test_true_numeric_equalities_pass(text):
    assert equality_problem(text) is None


@pytest.mark.parametrize(
    "text",
    [
        "80 \\times 0.8 = 62",
        "\\frac{1}{2} + \\frac{1}{3} = \\frac{2}{5}",
        "1 + 1 = 2 = 5",
        "80 \\times 0.8 = 64.04",
        "$128 \\div 0.8 = 150$",
        "先算 $3 \\times 4 = 11$ 再加上 2",
    ],
)
def test_false_numeric_equalities_are_found(text):
    assert equality_problem(text) is not None


@pytest.mark.parametrize(
    "text",
    [
        "0.8x = 128",  # 有未知数
        "x = 128 \\div 0.8",
        "80 \\times 0.8 = 64\\text{元}",  # 带单位
        "\\frac{1}{3} \\approx 0.33",  # 约等于
        "3 < 5",
        "3 \\neq 5",
        "标价是 160 元",
        "把 $x=160$ 代入",
        "S = \\frac{1}{2} \\times 4 \\times 5 = 10",  # S 是字母
        "1 +",
        "= 5",
        "",
    ],
)
def test_what_cannot_be_judged_is_let_through(text):
    assert equality_problem(text) is None


def test_a_wrong_equality_in_a_formula_line_or_in_the_words_drops_the_beat():
    assert Board().admit(beat("a", card(), write("l1", "80 \\times 0.8 = 62"))).beat is None
    assert Board().admit(beat("算出来 $80 \\times 0.8 = 62$。")).beat is None
    assert Board().admit(beat("a", card(), write("l1", "80 \\times 0.8 = 62", "text"))).beat is None
    assert Board().admit(beat("a", card(), write("l1", "80 \\times 0.8 = 64"))).beat is not None


# ---------------------------------------------------------------- 结论：和核验过的答案一致


def test_a_conclusion_card_that_states_another_number_is_dropped():
    board = Board(verified=SHIRT)
    result = board.admit(beat("所以标价是 150 元。", card("c9", "result", "结论")))
    assert result.beat is None and "conclusion" in result.notes[0]


def test_a_conclusion_that_matches_is_confirmed():
    board = Board(verified=SHIRT)
    assert not board.confirmed
    result = board.admit(beat("所以标价是 160 元。", card("c9", "result", "结论")))
    assert result.beat is not None and board.confirmed


def test_a_result_card_line_without_a_leading_word_confirms_but_never_denies():
    board = Board(verified=SHIRT)
    board.admit(beat("结论在这里。", card("c9", "result"), write("l9", "标价是 160 元", "text")))
    assert board.confirmed

    board = Board(verified=SHIRT)
    kept = board.admit(
        beat("检查一下售价。", card("c9", "result"), write("l9", "售价是 128 元", "text"))
    )
    assert kept.beat is not None and not board.confirmed


def test_the_result_phase_lasts_until_the_end_of_the_board():
    board = Board(verified=SHIRT)
    board.admit(beat("a", card("c9", "result")))
    assert board.in_result
    assert board.admit(beat("所以最后得到 150。")).beat is None


def test_intermediate_conclusions_outside_the_result_card_are_not_compared():
    board = Board(verified=SHIRT)
    assert board.admit(
        beat("所以 $0.8x=128$，也就是 128 是售价。", card(), write("l1", "0.8x=128"))
    ).beat
    assert not board.confirmed


def test_a_plain_sentence_that_says_the_answer_is_compared_anywhere():
    board = Board(verified=SHIRT)
    assert board.admit(beat("答案是 150 元。")).beat is None
    assert board.admit(beat("最终标价是 160 元。")).beat is not None and board.confirmed


def test_choice_conclusions_compare_letters():
    board = Board(verified=ABS)
    assert board.admit(beat("故选 C。", card("c1", "result"))).beat is None
    assert board.admit(beat("故选 B。", card("c2", "result"))).beat is not None
    assert board.confirmed


def test_a_conclusion_with_several_numbers_passes_if_one_is_the_answer():
    board = Board(verified=SHIRT)
    assert (
        board.admit(beat("所以标价是 160 元，比售价多 32 元。", card("c9", "result"))).beat
        is not None
    )


def test_an_answer_that_cannot_be_checked_is_not_compared():
    board = Board(verified=Verified())
    assert board.admit(beat("所以答案是 150。", card("c9", "result"))).beat is not None
    assert not board.confirmed


def test_conclusions_written_as_roots_are_not_compared():
    board = Board(verified=SHIRT)
    assert board.admit(beat("所以答案是 $\\sqrt{2}$。", card("c9", "result"))).beat is not None


# ---------------------------------------------------------------- 题目上的标注（mark）

DISCOUNT_QUOTES = ProblemQuotes(
    Problem.model_validate(
        {
            "id": "p",
            "stem": "某商店将进价为 80 元的商品按标价的八折出售，仍可获利 $20\\%$。求该商品的标价是多少元？",
        }
    )
)
CHOICE_QUOTES = ProblemQuotes(
    Problem.model_validate(
        {
            "id": "q",
            "type": "choice",
            "stem": "下列各数中，绝对值最小的数是（　　）",
            "options": [{"key": "a", "text": "-5"}, {"key": "b", "text": "$\\frac{1}{2}$"}],
        }
    )
)


def test_a_mark_on_the_problem_comes_out_in_the_problems_own_words():
    board = Board(quotes=DISCOUNT_QUOTES)
    result = board.admit(
        beat(
            "进价是 80 元，按八折卖。",
            {"do": "mark", "at": 2, "quote": "进价为80元"},
            {"do": "mark", "at": 8, "quote": "八折出售"},
        )
    )
    assert result.beat["acts"] == [
        {"do": "mark", "at": 2, "quote": "进价为 80 元"},
        {"do": "mark", "at": 8, "quote": "八折出售"},
    ]
    assert result.notes == ()


def test_a_mark_in_an_option_keeps_the_option_key():
    result = Board(quotes=CHOICE_QUOTES).admit(
        beat("看选项 B。", {"do": "mark", "at": 3, "quote": "\\frac{1}{2}", "option": "B"})
    )
    assert result.beat["acts"] == [
        {"do": "mark", "at": 3, "quote": "$\\frac{1}{2}$", "option": "b"}
    ]


def test_a_mark_that_is_not_in_the_problem_once_is_dropped_but_the_beat_stays():
    board = Board(quotes=DISCOUNT_QUOTES)
    result = board.admit(
        beat(
            "先看标价。",
            card(),
            {"do": "mark", "quote": "标价"},  # 出现了两次
            {"do": "mark", "quote": "进价为 90 元"},  # 题目里没有
        )
    )
    assert [a["do"] for a in result.beat["acts"]] == ["card"]
    assert len(result.notes) == 2 and all("exactly once" in note for note in result.notes)


def test_a_mark_without_a_problem_or_a_quote_is_dropped():
    assert (
        "without a problem"
        in Board().admit(beat("先看题目。", {"do": "mark", "quote": "标价"})).notes[0]
    )
    empty = Board(quotes=DISCOUNT_QUOTES).admit(beat("先看题目。", {"do": "mark"}))
    assert empty.beat["acts"] == [] and "no quote" in empty.notes[0]


def test_a_marked_quote_is_not_checked_as_a_conclusion():
    # 结论卡里标出题目里的 80，不拿它去和核验过的答案（100）比
    board = Board(verified=Verified(numbers=(100.0,)), quotes=DISCOUNT_QUOTES)
    result = board.admit(
        beat(
            "所以标价是 100 元。",
            card("c9", "result"),
            write("l9", "标价是 100 元", "text"),
            {"do": "mark", "quote": "进价为 80 元"},
        )
    )
    assert result.beat is not None and board.confirmed
    assert result.beat["acts"][-1] == {"do": "mark", "at": 0, "quote": "进价为 80 元"}
