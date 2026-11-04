"""账本：程序守的规则（判定、记账、提示解锁、是否解出、变式、进度、结果）。"""

from dataclasses import replace
from datetime import datetime, timedelta

import pytest

from aigateway.protocol.base import HintStrictness
from aigateway.protocol.problem import Problem
from aigateway.protocol.tutor import ChoiceInput, CommandInput, NumberInput, TextInput
from aigateway.tutor.assessment import AnswerAssessment
from aigateway.tutor.authoring import LessonPlan, plan_to_script
from aigateway.tutor.hint_policy import HintPolicy
from aigateway.tutor.ledger import HelpExposure, HelpHistory, Ledger, judge

from ..tutor_kit import SHIRT, SHIRT_PLAN, plan

T0 = datetime(2026, 10, 17, 20)
STANDARD = HintPolicy(HintStrictness.standard)


def script(data=SHIRT_PLAN, problem=SHIRT):
    # 账本只验证事实投影；数学依据由独立验收覆盖，不能从结构合法性推出。
    return replace(
        plan_to_script(LessonPlan.model_validate(data), Problem.model_validate(problem)),
        assessment=AnswerAssessment(status="verified", source="test_fixture"),
        variant_assessment=AnswerAssessment(status="verified", source="test_fixture"),
    )


def test_program_judges_what_it_can_and_leaves_the_rest():
    lesson = script()
    p1, _p2, final = lesson.steps
    assert judge(p1, ChoiceInput(key="a")) == "correct"
    assert judge(p1, TextInput(text="A")) == "correct"  # 输入选项字母也算
    assert judge(final, NumberInput(value="160元")) == "correct"
    assert judge(final, NumberInput(value="128÷0.8=160")) == "correct"
    assert judge(final, NumberInput(value="102.4")) == "incorrect"
    assert judge(final, TextInput(text="我觉得是一百六")) is None  # 一句话：程序判不了
    assert judge(final, CommandInput(command="rephrase")) is None
    text_final = script(plan(answers=[{"kind": "text", "value": "相等"}])).finals[0]
    assert judge(text_final, TextInput(text="它们相等")) is None  # 文字答案交给文字核对


def test_answers_are_recorded_per_checkpoint():
    lesson, ledger = script(), Ledger()
    p1, _, final = lesson.steps
    ledger.answered(p1, "incorrect")
    ledger.answered(p1, "partial")  # 部分正确按没做对记
    ledger.answered(p1, "unsure")  # 没把握不记
    assert ledger.record("p1").attempts == 2 and ledger.wrong_attempts == 2
    ledger.answered(p1, "correct")
    assert ledger.passed("p1") and not ledger.finals_passed(lesson)
    ledger.answered(final, "correct")
    assert ledger.finals_passed(lesson)


def test_every_final_check_must_pass():
    problem = {**SHIRT, "stem": "（1）求标价；（2）求便宜了多少元。"}
    lesson = script(
        plan(answers=[{"kind": "number", "value": "160"}, {"kind": "number", "value": "32"}]),
        problem,
    )
    ledger = Ledger()
    ledger.answered(lesson.finals[1], "correct")
    assert not ledger.finals_passed(lesson)
    ledger.answered(lesson.finals[0], "correct")
    assert ledger.finals_passed(lesson)


def test_hints_unlock_by_the_parents_strictness_for_each_checkpoint_separately():
    ledger = Ledger()
    ledger.show("p1", T0)
    first = ledger.grant_hint(STANDARD, T0)
    assert first.available and ledger.record("p1").hint_level == 1
    locked = ledger.grant_hint(STANDARD, T0 + timedelta(seconds=10))
    assert not locked.available and locked.locked_reason == "try_first"
    assert ledger.grant_hint(STANDARD, T0 + timedelta(seconds=61)).available  # 停留 60 秒自动解锁
    ledger.show("p2", T0)  # 换一问：从 L1 开始，各记各的
    assert ledger.hint_state(STANDARD, T0).next_level == 1
    ledger.show("p1", T0)
    assert ledger.hint_state(STANDARD, T0 + timedelta(seconds=200)).next_level == 3
    assert ledger.hints_used == 2 and ledger.max_hint_level == 2


def test_the_full_solution_needs_two_attempts_in_standard_mode():
    lesson, ledger = script(), Ledger()
    final = lesson.finals[0]
    ledger.show(final.id, T0)
    for minute in range(3):
        assert ledger.grant_hint(STANDARD, T0 + timedelta(minutes=minute + 1)).available
    l4 = ledger.grant_hint(STANDARD, T0 + timedelta(minutes=5))
    assert not l4.available and l4.locked_reason == "need_attempts" and l4.attempts_needed == 2
    ledger.answered(final, "incorrect")
    ledger.answered(final, "incorrect")
    assert ledger.grant_hint(STANDARD, T0 + timedelta(minutes=6)).available
    assert ledger.max_hint_level == 4


def test_help_reprojection_is_idempotent_and_does_not_spend_requested_hint_level():
    ledger = Ledger()
    ledger.show("p1", T0)
    history = HelpHistory(blocks={"b1": HelpExposure(step_id="p1", level=1)})
    history.reconcile(ledger)
    history.reconcile(ledger)
    assert (ledger.hints_used, ledger.max_hint_level, ledger.record("p1").hint_level) == (1, 1, 0)


def test_variant_is_independent_practice():
    lesson, ledger = script(), Ledger()
    step = lesson.variant.step
    ledger.solve()
    ledger.start_variant(step.id, T0)
    ledger.answered(step, "incorrect")
    assert ledger.in_variant and ledger.wrong_attempts == 0  # 变式的错不算原题的
    ledger.answered(step, "incorrect")
    assert ledger.completed and ledger.variant.correct is False
    assert ledger.variant.answer_correct is False


def test_variant_solved_with_deep_hints_is_not_independent():
    lesson, ledger = script(), Ledger()
    step = lesson.variant.step
    ledger.solve()
    ledger.start_variant(step.id, T0)
    for minute in range(3):
        ledger.grant_hint(HintPolicy(HintStrictness.lenient), T0 + timedelta(minutes=minute))
    ledger.answered(step, "correct")
    assert ledger.variant.answer_correct is True and ledger.variant.correct is False
    assert ledger.hints_used == 0 and ledger.variant.hints_used == 3  # 变式的提示另记


def test_skipped_variant_is_reviewable_but_not_wrong_evidence():
    lesson, ledger = script(), Ledger()
    ledger.solve()
    ledger.start_variant(lesson.variant.step.id, T0)
    ledger.skip_variant()
    outcome = ledger.outcome(lesson, Problem.model_validate(SHIRT))
    assert outcome.variant_correct is None
    assert outcome.variant_outcome.correct is None and outcome.variant_outcome.evidence_eligible


def test_progress_counts_prepared_checkpoints_and_fills_up_when_solved():
    lesson, ledger = script(), Ledger()
    assert ledger.progress(lesson).model_dump() == {"done": 0, "total": 3}
    ledger.answered(lesson.steps[1], "correct")
    assert ledger.progress(lesson).done == 1
    ledger.solve()
    assert ledger.progress(lesson).model_dump() == {"done": 3, "total": 3}


def test_outcome_reports_help_and_cause_only_when_the_student_struggled():
    lesson, ledger = script(), Ledger()
    problem = Problem.model_validate(SHIRT)
    ledger.solve()
    ledger.finish()
    clean = ledger.outcome(lesson, problem, error_cause="method", diagnosis="把八折用错了")
    assert clean.solved and clean.evidence_eligible
    assert clean.suggested_error_cause is None and clean.diagnosis is None
    assert clean.variant_outcome is None  # 没进过变式
    ledger.wrong_attempts = ledger.verified_wrong_attempts = 1
    struggled = ledger.outcome(lesson, problem, error_cause="method", diagnosis="把八折用错了")
    assert struggled.suggested_error_cause == "method" and struggled.diagnosis == "把八折用错了"


@pytest.mark.parametrize(("uncertain", "eligible"), [(False, True), (True, False)])
def test_uncertain_lessons_never_count_as_evidence(uncertain, eligible):
    from dataclasses import replace

    lesson, ledger = replace(script(), uncertain=uncertain), Ledger()
    ledger.solve()
    ledger.finish()
    assert ledger.outcome(lesson, Problem.model_validate(SHIRT)).evidence_eligible is eligible


def test_entry_attempt_counts_as_one_wrong_try_and_keeps_practice_hints():
    ledger = Ledger()
    ledger.entry(incorrect=True, hints=2)
    assert (ledger.wrong_attempts, ledger.hints_used, ledger.max_hint_level) == (1, 2, 2)
