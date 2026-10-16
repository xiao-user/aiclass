"""讲题引擎：与客户端 mock_tutor_engine_test.dart 相同的用例，外加网关新增的行为。"""

import pytest

from aigateway.content import load_scripted_problems
from aigateway.protocol.base import (
    AwaitingKind,
    ErrorCause,
    FeedbackTone,
    HintStrictness,
    TutorCommand,
    TutorPhase,
)
from aigateway.protocol.blocks import (
    FeedbackBlock,
    HintBlock,
    QuestionBlock,
    StepsBlock,
    SummaryBlock,
    VariantBlock,
)
from aigateway.protocol.tutor import (
    ChoiceInput,
    CommandInput,
    HintRequestInput,
    NumberInput,
    TextInput,
)
from aigateway.tutor.engine import TutorEngine
from aigateway.tutor.hint_policy import HintPolicy
from aigateway.tutor.judging import Judgment
from aigateway.tutor.script import ScriptSummary, TutorScript, offline_script, understand_step

A, B, C = ChoiceInput(key="a"), ChoiceInput(key="b"), ChoiceInput(key="c")
HINT = HintRequestInput(level=0)


def number(v: str) -> NumberInput:
    return NumberInput(value=v)


@pytest.fixture
def engine_for(content_dir, clock):
    scripted = {s.problem.id: s for s in load_scripted_problems(content_dir)}

    def make(problem_id, strictness=HintStrictness.standard, **kwargs):
        item = scripted[problem_id]
        return TutorEngine(
            session_id="session",
            problem=item.problem,
            script=item.script,
            policy=HintPolicy(strictness),
            now=clock,
            **kwargs,
        )

    return make


def text_of(block):
    return getattr(block, "markdown", "")


def test_every_script_opens_with_a_question(content_dir, engine_for):
    for item in load_scripted_problems(content_dir):
        plan = engine_for(item.problem.id).plan_start()
        assert any(isinstance(b, QuestionBlock) for b in plan.blocks), item.problem.id
        assert plan.awaiting.kind != AwaitingKind.none
        assert plan.hint.available


def test_all_correct_path_to_variant_and_independent_completion(engine_for):
    engine = engine_for("demo-discount")
    engine.plan_start()
    assert engine.plan(B).phase == TutorPhase.strategy
    assert engine.plan(number("96")).phase == TutorPhase.solve
    assert engine.plan(A).phase == TutorPhase.answer

    to_variant = engine.plan(number("120元"))
    assert to_variant.phase == TutorPhase.variant
    assert sum(isinstance(b, SummaryBlock) for b in to_variant.blocks) == 1
    assert sum(isinstance(b, VariantBlock) for b in to_variant.blocks) == 1

    done = engine.plan(number("200"))
    assert done.phase == TutorPhase.completed
    outcome = done.outcome
    assert outcome.max_hint_level < 3 and outcome.solved
    assert outcome.variant_correct is True
    assert outcome.wrong_attempts == 0
    assert outcome.final_answer
    assert outcome.suggested_error_cause is None


def test_input_after_completion_keeps_the_phase_and_adds_no_new_outcome(engine_for):
    engine = engine_for("demo-discount")
    engine.plan_start()
    for step in (B, number("96"), A, number("120元")):
        engine.plan(step)
    assert engine.plan(number("200")).outcome is not None
    before = engine.export_state()

    late = engine.plan(number("1"))
    assert late.phase == TutorPhase.completed
    assert late.outcome is None
    assert late.awaiting.kind == AwaitingKind.none
    assert any("讲完" in text_of(b) for b in late.blocks)
    after = engine.export_state()
    assert engine.completed and after["main_solved"] == before["main_solved"]
    assert after["wrong_attempts"] == before["wrong_attempts"]


def test_targeted_feedback_for_common_mistake(engine_for):
    engine = engine_for("demo-discount")
    engine.plan_start()
    engine.plan(B)
    plan = engine.plan(number("64"))
    feedback = next(b for b in plan.blocks if isinstance(b, FeedbackBlock))
    assert feedback.tone == FeedbackTone.corrective
    assert "八折" in feedback.markdown
    assert plan.awaiting.kind == AwaitingKind.number


def test_hint_ladder_and_answer_request(engine_for):
    engine = engine_for("demo-discount")
    engine.plan_start()

    first = engine.plan(HINT)
    assert isinstance(first.blocks[0], HintBlock) and first.blocks[0].level == 1
    assert not first.hint.available
    assert isinstance(engine.plan(HINT).blocks[0], FeedbackBlock)

    engine.plan(A)  # 尝试一次（答错）
    second = engine.plan(HINT)
    assert second.blocks[0].level == 2

    engine.plan(C)
    asked = engine.plan(TextInput(text="直接告诉我答案吧"))
    assert "不会直接告诉你答案" in text_of(asked.blocks[0])
    assert [b.level for b in asked.blocks if isinstance(b, HintBlock)] == [3]


def test_next_hint_unlocks_after_60_seconds(engine_for, clock):
    engine = engine_for("demo-discount")
    engine.plan_start()
    engine.plan(HINT)
    assert isinstance(engine.plan(HINT).blocks[0], FeedbackBlock)
    clock.advance(61)
    assert isinstance(engine.plan(HINT).blocks[0], HintBlock)


def test_l3_hint_means_not_independent_and_gives_error_cause(engine_for):
    engine = engine_for("demo-discount", HintStrictness.lenient)
    engine.plan_start()
    for item in (HINT, HINT, HINT, B, number("96"), A, number("120")):
        engine.plan(item)
    outcome = engine.plan(number("200")).outcome
    assert outcome.max_hint_level == 3
    assert outcome.suggested_error_cause == ErrorCause.method


def test_variant_wrong_twice_shows_solution(engine_for):
    engine = engine_for("demo-quadratic")
    engine.plan_start()
    for item in (A, number("2"), number("-1"), A, number("1"), number("3")):
        engine.plan(item)
    engine.plan(number("5"))
    done = engine.plan(number("7"))
    assert done.outcome.variant_correct is False
    assert any(isinstance(b, StepsBlock) for b in done.blocks)


def test_i_solved_it_jumps_to_last_step(engine_for):
    engine = engine_for("demo-right-triangle")
    engine.plan_start()
    jumped = engine.plan(CommandInput(command=TutorCommand.i_solved_it))
    assert jumped.phase == TutorPhase.answer
    assert engine.plan(number("24/5")).phase == TutorPhase.variant


# ---------------------------------------------------------------- 网关新增


def test_checkpoint_restores_teaching_state_but_not_turn_ids(engine_for):
    engine = engine_for("demo-discount", HintStrictness.lenient)
    engine.plan_start()
    restore = engine.checkpoint()
    first = engine.plan(HINT)
    restore()
    again = engine.plan(HINT)
    assert again.blocks[0].level == first.blocks[0].level == 1
    assert again.turn_id != first.turn_id


def test_protected_answers_cover_final_and_remaining_steps(engine_for):
    engine = engine_for("demo-discount")
    engine.plan_start()
    engine.plan(B)
    labels = {p.label: p.values for p in engine.protected_answers()}
    assert "120" in labels["final"]
    assert any("96" in values for values in labels.values())
    engine.plan(number("96"))
    assert not any("96" in values for values in (p.values for p in engine.protected_answers()))


def test_rephrase_goes_to_model_without_spending_a_hint(engine_for):
    engine = engine_for("demo-discount", assist_available=True)
    engine.plan_start()
    plan = engine.plan(CommandInput(command=TutorCommand.rephrase))
    assert plan.assist and plan.assist.kind == "rephrase"
    assert plan.hint.used_level == 0


def test_unreadable_answer_asks_model_for_help(engine_for):
    engine = engine_for("demo-discount")
    engine.plan_start()
    engine.plan(B)
    plan = engine.plan(TextInput(text="为什么要乘 1.2 啊"))
    assert plan.assist and plan.assist.kind == "cannot_evaluate"
    assert "只需要输入一个数" in text_of(plan.blocks[0])


def test_extend_appends_planned_steps_after_understanding(content_dir, clock):
    discount = next(
        s for s in load_scripted_problems(content_dir) if s.problem.id == "demo-discount"
    )
    engine = TutorEngine(
        session_id="s",
        problem=discount.problem,
        script=TutorScript(
            intro=[], steps=[understand_step()], summary=ScriptSummary(title="t", points=[])
        ),
        policy=HintPolicy(HintStrictness.standard),
        now=clock,
    )
    engine.plan_start()
    engine.extend(discount.script)
    assert (
        engine.plan(
            TextInput(text="已知进价和利润率，求标价"), Judgment(verdict="correct", confidence=0.95)
        ).phase
        == TutorPhase.understand
    )
    assert engine.plan(B).phase == TutorPhase.strategy


def test_offline_script_is_a_single_reading_step(content_dir, clock):
    engine = TutorEngine(
        session_id="s",
        problem=load_scripted_problems(content_dir)[0].problem,
        script=offline_script(),
        policy=HintPolicy(HintStrictness.standard),
        now=clock,
    )
    start = engine.plan_start()
    assert start.awaiting.kind == AwaitingKind.text
    done = engine.plan(TextInput(text="已知进价，求标价"))
    assert done.phase == TutorPhase.completed


def test_route_away_and_back_preserves_attempts_and_hint_unlocks(engine_for):
    engine = engine_for("demo-discount")
    _, s2, s3, _ = engine.script.steps
    engine.select_resource(s2)
    engine.plan(HINT)
    engine.plan(number("64"))
    engine.select_resource(s3)
    engine.select_resource(s2)
    saved = engine.export_state()
    assert saved["attempts_in_step"] == 1 and saved["hint_level"] == 1
    assert engine.plan(HINT).hint.used_level == 2
    # 经原有顺序推进后，再选择这个资源也不能重置提示。
    engine.plan(number("96"))
    engine.select_resource(s2)
    assert engine.export_state()["hint_level"] == 2
    assert engine.export_state()["attempts_in_step"] == 1


def test_inserting_micro_question_while_on_final_resets_only_new_resource(engine_for):
    from dataclasses import replace

    from aigateway.tutor.script import ScriptStep

    engine = engine_for("demo-discount")
    final = engine.script.steps[-1]
    engine.select_resource(final)
    engine.plan(HINT)
    engine.plan(number("76.8"))
    micro = replace(engine.script.steps[1], id="micro", phase=TutorPhase.strategy)
    engine.select_resource(micro)
    assert engine.step.id == "micro"
    assert engine.export_state()["hint_level"] == 0
    assert engine.export_state()["attempts_in_step"] == 0
    engine.select_resource(final)
    assert engine.export_state()["hint_level"] == 1
    assert engine.export_state()["attempts_in_step"] == 1
    assert engine.plan(HINT).hint.used_level == 2
    assert isinstance(micro, ScriptStep)


def test_adaptive_checkpoint_rolls_back_new_resources_and_all_decisions(engine_for):
    from dataclasses import replace

    engine = engine_for("demo-discount")
    checkpoint = engine.checkpoint()
    engine.select_resource(replace(engine.script.steps[1], id="micro"))
    engine.teaching.generated = 1
    engine.teaching.decisions.append({"source": "model"})
    checkpoint()
    assert not engine.teaching.decisions and engine.teaching.generated == 0
    assert "micro" not in {step.id for step in engine.script.steps}
    assert engine.step.id == "s1"


def test_adaptive_jump_protects_unanswered_resources_before_current_index(engine_for):
    engine = engine_for("demo-discount")
    engine.teaching.calls = 1
    engine.select_resource(engine.script.steps[-1])
    protected = {answer.label for answer in engine.protected_answers()}
    assert "step:s2" in protected and "step:s3" in protected and "final" in protected
