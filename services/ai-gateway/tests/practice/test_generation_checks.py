"""核验链的程序层抓得住故意埋的错（docs/tech/ai-item-generation.md 6.1 里程序能判的那几类，目标 100%）。

每个测试拿一道核验通过的题，改坏一处，看对应的那一层报出来。要靠模型才判得了的三类（删条件、超纲、答案不唯一）
在真实模型试点里量，不在这里。
"""

from dataclasses import replace

from aigateway.practice.generation import REGISTRY, render
from aigateway.practice.generation.checks import (
    check_faithful,
    check_program,
    check_safety,
    check_structure,
)
from aigateway.practice.generation.models import CHOICE_BLANK, FILL_BLANK, Option

DIAGONALS = REGISTRY["m8a-triangle.polygon-concept/diagonals"]
ORIGIN = REGISTRY["m9a-rotation.origin-symmetric/point"]
ESTIMATE = REGISTRY["m8b-data-analysis.estimate-population/proportion"]


def fill():
    return render(DIAGONALS, 3, "fill")


def value_choice():
    return render(DIAGONALS, 3, "choice")


def native_choice():
    return render(ORIGIN, 3, "choice")


def test_the_untouched_problems_pass():
    for c in (fill(), value_choice(), native_choice()):
        assert check_structure(c) == check_program(c) == check_safety(c) == []


def test_a_wrong_answer_key_in_a_fill_problem_is_caught():
    c = fill()
    assert check_program(replace(c, answer_value=str(int(c.answer_value) + 1)))


def test_a_wrong_answer_key_in_a_choice_problem_is_caught():
    c = value_choice()
    other = next(k for k, _ in c.options if k != c.answer_value)
    assert check_program(replace(c, answer_value=other))


def test_two_right_options_are_caught():
    c = value_choice()
    right = dict(c.options)[c.answer_value].strip("$")
    wrong_key = next(k for k, _ in c.options if k != c.answer_value)
    twice = tuple(
        (k, f"$\\frac{{{2 * int(right)}}}{{2}}$" if k == wrong_key else t) for k, t in c.options
    )
    assert check_program(replace(c, options=twice))


def test_a_distractor_that_equals_another_in_a_different_form_is_caught():
    c = value_choice()
    keys = [k for k, _ in c.options if k != c.answer_value]
    first = dict(c.options)[keys[0]].strip("$")
    same = tuple((k, f"${first}.0$" if k == keys[1] else t) for k, t in c.options)
    assert check_program(replace(c, options=same))


def test_a_native_option_the_program_does_not_agree_with_is_caught():
    c = native_choice()
    wrong = tuple(
        Option(o.text, not o.correct) if not o.correct else o for o in c.draft.options[:2]
    )
    broken = replace(c.draft, options=(*wrong, *c.draft.options[2:]))
    assert check_program(replace(c, draft=broken))


def test_unbalanced_dollar_signs_are_caught():
    c = fill()
    assert check_structure(replace(c, stem=c.stem.replace("$", "", 1)))
    assert check_structure(replace(c, analysis=c.analysis + "$"))


def test_a_stem_that_writes_out_its_own_answer_is_caught():
    c = fill()
    leaked = c.stem.replace(FILL_BLANK, f"$={c.answer_value}$，即 {FILL_BLANK}")
    assert check_structure(replace(c, stem=leaked))
    choice = native_choice()
    right = dict(choice.options)[choice.answer_value]
    assert check_structure(replace(choice, stem=choice.stem + f"（也就是 {right}）"))


def test_a_missing_or_doubled_answer_place_is_caught():
    c = fill()
    assert check_structure(replace(c, stem=c.stem.replace(FILL_BLANK, "")))
    assert check_structure(replace(c, stem=c.stem + FILL_BLANK))


def test_a_context_outside_the_white_list_is_caught():
    c = render(ESTIMATE, 2, "fill")
    assert check_safety(replace(c, draft=replace(c.draft, context="去网吧打游戏")))


def test_a_blocked_word_is_caught():
    c = fill()
    assert check_safety(replace(c, stem="赌博" + c.stem))


def test_rewording_must_keep_every_formula_and_number():
    c = fill()
    template = c.template_stem
    assert check_faithful(template, "在一个凸 " + template.split("一个 ")[1], FILL_BLANK) == []
    assert check_faithful(template, template.replace("$", "", 2), FILL_BLANK)  # 公式改了
    n = c.draft.params["n"]
    assert check_faithful(template, template.replace(f"${n}$", f"${n + 1}$"), FILL_BLANK)
    assert check_faithful(template + "，其中 3 条是边", template, FILL_BLANK)  # 公式外的数少了
    assert check_faithful(template, template.replace(FILL_BLANK, CHOICE_BLANK), FILL_BLANK)


def test_a_template_that_is_not_deterministic_is_caught():
    c = fill()
    assert check_program(replace(c, draft=replace(c.draft, stem=c.draft.stem + " ")))
