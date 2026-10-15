"""真实完成、语义判题与变式证据的业务回归。"""

import pytest

from aigateway.protocol.base import AwaitingKind, HintStrictness, TutorCommand, TutorPhase
from aigateway.protocol.problem import Problem
from aigateway.protocol.tutor import (
    AwaitingInput,
    CommandInput,
    HintRequestInput,
    NumberInput,
    TextInput,
)
from aigateway.tutor.answers import NumberAnswer
from aigateway.tutor.engine import TutorEngine
from aigateway.tutor.hint_policy import HintPolicy
from aigateway.tutor.judging import Judgment
from aigateway.tutor.script import (
    ScriptStep,
    ScriptSummary,
    ScriptVariant,
    TutorScript,
    offline_script,
    understand_step,
)


def make_engine(clock, *, uncertain=False):
    script = TutorScript(
        intro=[],
        steps=[
            understand_step(),
            ScriptStep(
                id="answer",
                phase=TutorPhase.answer,
                ask=[{"type": "question", "markdown": "结果是多少？"}],
                awaiting=AwaitingInput(kind=AwaitingKind.number),
                accept=NumberAnswer(5),
            ),
        ],
        summary=ScriptSummary("加法", ["把两个数相加"], final_answer="5"),
        variant=ScriptVariant(
            Problem(id="variant", stem="3+4是多少？"),
            ScriptStep(
                id="variant",
                phase=TutorPhase.variant,
                ask=[{"type": "question", "markdown": "结果是多少？"}],
                awaiting=AwaitingInput(kind=AwaitingKind.number),
                accept=NumberAnswer(7),
                hints=["先看加号", "把两个数相加", "试试数一数", "3+4=7"],
            ),
            solution=[{"type": "steps", "items": ["3+4=7"]}],
        ),
        uncertain=uncertain,
    )
    return TutorEngine(
        session_id="integrity",
        problem=Problem(id="p", stem="2+3是多少？"),
        script=script,
        policy=HintPolicy(HintStrictness.lenient),
        now=clock,
    )


def advance_to_variant(engine):
    engine.plan_start()
    engine.plan(TextInput(text="已知两个加数，求和"), Judgment(verdict="correct", confidence=0.9))
    return engine.plan(NumberInput(value="5"))


def test_only_reading_is_not_a_solved_problem(clock):
    engine = make_engine(clock)
    engine.script = offline_script()
    result = engine.plan(TextInput(text="随便说一句"))
    assert not result.outcome.solved and not result.outcome.evidence_eligible
    assert result.outcome.final_answer is None


def test_nonempty_text_without_semantic_judgment_cannot_advance(clock):
    engine = make_engine(clock)
    assert engine.plan(TextInput(text="随便说一句")).phase == TutorPhase.understand


@pytest.mark.parametrize(
    "verdict,confidence", [("uncertain", 1), ("off_topic", 1), ("correct", 0.5)]
)
def test_unconfirmed_or_off_topic_input_does_not_advance_or_count_wrong(clock, verdict, confidence):
    engine = make_engine(clock)
    result = engine.plan(TextInput(text="为什么"), Judgment(verdict=verdict, confidence=confidence))
    assert result.phase == TutorPhase.understand
    engine.plan(TextInput(text="已知加数，求和"), Judgment(verdict="correct", confidence=0.95))
    engine.plan(NumberInput(value="5"))
    assert engine.plan(NumberInput(value="7")).outcome.wrong_attempts == 0


def test_partial_answer_needs_completion_and_counts_help(clock):
    engine = make_engine(clock)
    result = engine.plan(
        TextInput(text="已知2"), Judgment(verdict="partial", confidence=0.9, feedback="还缺所求。")
    )
    assert result.phase == TutorPhase.understand
    assert result.blocks[0].markdown == "还缺所求。"
    advance_to_variant(engine)
    assert engine.plan(NumberInput(value="7")).outcome.wrong_attempts == 1


def test_semantic_model_cannot_override_numeric_judgment(clock):
    engine = make_engine(clock)
    engine.plan(TextInput(text="已知加数，求和"), Judgment(verdict="correct", confidence=0.9))
    assert (
        engine.plan(NumberInput(value="999"), Judgment(verdict="correct", confidence=1)).phase
        == TutorPhase.answer
    )


def test_failed_variant_has_separate_problem_answer_and_attempts(clock):
    engine = make_engine(clock)
    advance_to_variant(engine)
    engine.plan(NumberInput(value="8"))
    outcome = engine.plan(NumberInput(value="9")).outcome
    assert outcome.solved and outcome.wrong_attempts == 0
    assert outcome.variant_outcome.correct is False
    assert outcome.variant_outcome.problem.id == "variant"
    assert outcome.variant_outcome.final_answer == "7"
    assert outcome.variant_outcome.wrong_attempts == 2
    assert outcome.variant_outcome.method_points == ["3+4=7"]
    assert outcome.to_wire()["variantOutcome"]["problem"]["stem"] == "3+4是多少？"


def test_variant_hints_are_not_original_hints(clock):
    engine = make_engine(clock)
    advance_to_variant(engine)
    for _ in range(3):
        engine.plan(HintRequestInput())
    outcome = engine.plan(NumberInput(value="7")).outcome
    assert outcome.max_hint_level == 0 and outcome.hints_used == 0
    assert outcome.variant_outcome.correct is True
    assert outcome.variant_outcome.max_hint_level == 3
    assert outcome.variant_outcome.hints_used == 3
    assert outcome.variant_correct is False  # 兼容字段仍表示通过独立巩固


def test_skipped_variant_is_reviewable_but_not_wrong_evidence(clock):
    engine = make_engine(clock)
    advance_to_variant(engine)
    variant = engine.plan(CommandInput(command=TutorCommand.skip_variant)).outcome.variant_outcome
    assert variant.correct is None and variant.evidence_eligible
    assert variant.final_answer == "7"


def test_uncertain_solution_cannot_update_mastery(clock):
    engine = make_engine(clock, uncertain=True)
    advance_to_variant(engine)
    outcome = engine.plan(NumberInput(value="7")).outcome
    assert outcome.solved and not outcome.evidence_eligible
    assert not outcome.variant_outcome.evidence_eligible


def test_cancel_restores_variant_counters_and_main_completion(clock):
    engine = make_engine(clock)
    advance_to_variant(engine)
    rollback = engine.checkpoint()
    engine.plan(HintRequestInput())
    engine.plan(NumberInput(value="8"))
    rollback()
    outcome = engine.plan(NumberInput(value="7")).outcome
    assert outcome.variant_outcome.hints_used == 0
    assert outcome.variant_outcome.wrong_attempts == 0
