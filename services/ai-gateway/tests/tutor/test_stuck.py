"""卡住了怎么办的规则（stuck.py + 账本）：连续答错的记法、什么时候必须停下来问、询问有哪些选项、证据资格。"""

from datetime import datetime

import pytest

from aigateway.protocol.base import HintStrictness, TutorPhase
from aigateway.protocol.problem import Problem
from aigateway.tutor import stuck
from aigateway.tutor.authoring import LessonPlan, plan_to_script
from aigateway.tutor.hint_policy import HintPolicy
from aigateway.tutor.ledger import Ledger

from ..tutor_kit import SHIRT, SHIRT_PLAN

T0 = datetime(2026, 10, 29, 20)


def lesson():
    return plan_to_script(LessonPlan.model_validate(SHIRT_PLAN), Problem.model_validate(SHIRT))


def stuck_ledger(wrong: int, *, objective: bool = False) -> Ledger:
    ledger, step = Ledger(), lesson().steps[0]
    for _ in range(wrong):
        ledger.answered(step, "incorrect", objective=objective)
    return ledger


# ---------------------------------------------------------------- 连续答错的记法


def test_a_correct_answer_anywhere_clears_the_streak_but_not_the_total():
    p1, p2, _final = lesson().steps
    ledger = Ledger()
    ledger.answered(p1, "incorrect")
    ledger.answered(p2, "partial")  # 部分正确也算没做对
    ledger.answered(p2, "unsure")  # 没把握不记
    assert (ledger.consecutive_wrong, ledger.wrong_attempts) == (2, 2)
    ledger.answered(p1, "correct")
    assert (ledger.consecutive_wrong, ledger.wrong_attempts) == (0, 2)


def test_the_variant_has_its_own_rules_and_never_feeds_the_streak():
    ledger, variant_step = Ledger(), lesson().steps[0]
    ledger.start_variant("variant", T0)
    ledger.answered(variant_step, "incorrect")
    assert ledger.consecutive_wrong == 0 and ledger.wrong_attempts == 0


def test_the_wrong_answer_that_brought_him_from_practice_counts():
    ledger = Ledger()
    ledger.entry(incorrect=True, hints=0)
    assert (ledger.consecutive_wrong, ledger.wrong_attempts) == (1, 1)
    ledger.entry(incorrect=False, hints=1)
    assert ledger.consecutive_wrong == 1


def test_an_old_checkpoint_without_the_new_fields_loads_with_defaults():
    saved = Ledger().model_dump(mode="json")
    for name in ("consecutive_wrong", "check_ins", "wrong_at_check_in", "checkin"):
        saved.pop(name)
    ledger = Ledger.model_validate(saved)
    assert (ledger.consecutive_wrong, ledger.check_ins, ledger.wrong_at_check_in) == (0, 0, 0)
    assert ledger.checkin is False


# ---------------------------------------------------------------- 什么时候必须停下来问


@pytest.mark.parametrize(("wrong", "expected"), [(4, False), (5, True), (9, True)])
def test_the_program_stops_the_lesson_at_five_wrong_answers_in_a_row(wrong, expected):
    assert stuck.forced(stuck_ledger(wrong)) is expected


def test_it_does_not_ask_again_until_five_more_wrong_answers_after_the_last_question():
    ledger = stuck_ledger(5)
    ledger.begin_check_in()
    assert (ledger.check_ins, ledger.wrong_at_check_in) == (1, 5)
    ledger.resume()
    assert stuck.forced(ledger) is False
    step = lesson().steps[0]
    for _ in range(4):
        ledger.answered(step, "incorrect")
    assert stuck.forced(ledger) is False
    ledger.answered(step, "incorrect")
    assert stuck.forced(ledger) is True


def test_a_wrong_streak_broken_by_a_right_answer_needs_a_fresh_five():
    ledger, (p1, p2, _final) = stuck_ledger(4), lesson().steps
    ledger.answered(p2, "correct")
    for _ in range(4):
        ledger.answered(p1, "incorrect")
    assert ledger.wrong_attempts == 8 and stuck.forced(ledger) is False


def test_while_the_question_is_on_screen_nothing_forces_another():
    ledger = stuck_ledger(7)
    ledger.begin_check_in()
    assert stuck.forced(ledger) is False and stuck.allowed(ledger) is False


@pytest.mark.parametrize(("wrong", "expected"), [(1, False), (2, True), (3, True)])
def test_the_agent_needs_grounds_of_its_own_to_ask_early(wrong, expected):
    assert stuck.allowed(stuck_ledger(wrong)) is expected


def test_the_agent_needs_two_more_wrong_answers_after_its_last_question():
    ledger = stuck_ledger(3)
    ledger.begin_check_in()
    ledger.resume()
    step = lesson().steps[0]
    ledger.answered(step, "incorrect")
    assert stuck.allowed(ledger) is False
    ledger.answered(step, "incorrect")
    assert stuck.allowed(ledger) is True


# ---------------------------------------------------------------- 询问有哪些选项


def test_the_question_is_a_plain_three_way_choice_outside_the_lesson():
    step = stuck.checkin_step(TutorPhase.solve, explain=True)
    assert [(c.key, c.text) for c in step.awaiting.choices] == [
        ("retry", "我再试试"),
        ("explain", "看这道题的完整讲解"),
        ("stop", "今天先到这里"),
    ]
    assert step.awaiting.kind.value == "choice" and step.phase == TutorPhase.solve
    assert step.ask == [{"type": "question", "markdown": stuck.ASK}]
    assert step.id not in {s.id for s in lesson().steps} and not step.generated


def test_the_full_solution_option_leaves_when_it_cannot_be_given():
    step = stuck.checkin_step(TutorPhase.solve, explain=False)
    assert [c.key for c in step.awaiting.choices] == ["retry", "stop"]


@pytest.mark.parametrize(
    ("strictness", "wrong", "offered"),
    [
        (HintStrictness.lenient, 2, True),
        (HintStrictness.standard, 1, False),
        (HintStrictness.standard, 2, True),
        (HintStrictness.strict, 2, False),
        (HintStrictness.strict, 3, True),
    ],
)
def test_the_full_solution_waits_for_the_tries_the_parent_asked_for(strictness, wrong, offered):
    ledger = stuck_ledger(wrong)
    assert stuck.can_explain(ledger, HintPolicy(strictness), "final") is offered


def test_a_full_solution_already_seen_is_not_offered_again():
    ledger = stuck_ledger(5)
    ledger.grant_full_solution("final")
    assert stuck.can_explain(ledger, HintPolicy(HintStrictness.standard), "final") is False
    assert (ledger.hints_used, ledger.max_hint_level) == (1, 4)
    assert ledger.record("final").hint_level == 4


# ---------------------------------------------------------------- 证据资格


@pytest.mark.parametrize(
    ("solved", "wrong", "uncertain", "objective", "expected"),
    [
        (True, 0, False, False, True),
        (True, 3, False, False, True),
        (False, 5, False, True, True),  # 有依据的错答可以支持“没做出来”
        (False, 5, False, False, False),  # 模型参考下尝试过，不等于客观错误
        (False, 0, False, False, False),
        (True, 0, True, False, False),
        (False, 5, True, True, False),
    ],
)
def test_unsolved_lessons_count_as_evidence_only_with_a_verified_judgment(
    solved, wrong, uncertain, objective, expected
):
    ledger = stuck_ledger(wrong, objective=objective)
    ledger.solved = solved
    assert ledger.counts_as_evidence(uncertain) is expected
