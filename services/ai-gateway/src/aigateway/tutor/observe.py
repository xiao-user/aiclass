"""回合的“观察”阶段：判学生的作答，把真实证据记下来。判定本身不写学情。"""

from __future__ import annotations

import asyncio
import logging
from typing import TYPE_CHECKING

from ..education.guards import AnswerLeakGuard, GuardContext, KeywordModeration
from ..harness import Trace
from ..harness.guards import run_output_guards
from ..harness.models.base import Tier
from ..protocol.tutor import (
    STUDENT_INPUT,
    ChoiceInput,
    NumberInput,
    StudentInput,
    TextInput,
    TutorContext,
)
from .answers import AnyAnswer, TextAnswer
from .judging import JUDGE_SKILL, JudgeInput, Judgment
from .script import ScriptStep
from .teaching import TeachingEvidence

if TYPE_CHECKING:
    from .agent import Turn, TutorAgent

log = logging.getLogger(__name__)

JUDGE_TIMEOUT_S = 15.0


def _uncertain(feedback: str = "") -> Judgment:
    return Judgment(verdict="uncertain", confidence=0, feedback=feedback)


async def judge(agent: TutorAgent, turn: Turn, student_input: StudentInput) -> Judgment:
    """开放式读题与文字作答的语义判定（ai-gateway.md 5.4）。已提交的判定直接复用，不再问模型。"""
    focus = agent.focus()
    step = focus.step
    question = focus.question
    expected = (
        step.accept.accepted
        if isinstance(step.accept, TextAnswer)
        else step.accept.protected_values()
    )
    identity = {
        "question": question,
        "input": student_input.to_wire(),
        "context": TutorContext.model_validate(agent.context.to_wire()).to_wire(),
        "problem": focus.problem.to_wire(),
        "focus_id": focus.id,
        "step_id": step.id,
        "expected": list(expected),
    }
    saved = agent.deps.judgments.load(agent.owner, agent.id, agent.input_count)
    if saved is not None and saved.get("identity") == identity:
        try:
            return Judgment.model_validate(saved["judgment"])
        except (KeyError, ValueError):
            pass

    def remember(result: Judgment) -> Judgment:
        turn.judgment = {"identity": identity, "judgment": result.model_dump()}
        return result

    harness = agent.deps.harness
    if not harness.available(Tier.light):
        return remember(
            _uncertain("这一步的文字回答暂时无法确认，请稍后重试，或用选项和数字继续作答。")
        )
    text = (
        student_input.text
        if isinstance(student_input, TextInput)
        else getattr(student_input, "value", "")
    )
    try:
        async with asyncio.timeout(JUDGE_TIMEOUT_S):
            result = await harness.run(
                JUDGE_SKILL,
                JudgeInput(
                    focus.stem,
                    question,
                    text,
                    expected,
                    TutorContext.model_validate(agent.context.to_wire()),
                    focus.conversation,
                    figures=agent.deps.plans.figure_data(focus.problem),
                    has_figure=bool(focus.problem.figures),
                    focus_id=focus.id,
                    objective=focus.objective,
                ),
                trace=Trace("tutor.judge", session_id=agent.id),
            )
        if turn.cancelled:
            return result
        guarded = run_output_guards(
            result.feedback,
            (KeywordModeration(), AnswerLeakGuard()),
            GuardContext(protected=agent.engine.protected_answers(), public_text=focus.stem),
        )
        return remember(result.model_copy(update={"feedback": guarded.text}))
    except Exception as error:
        log.warning("tutor.judge failed for %s: %r", agent.id, error)
        return remember(_uncertain("暂时没能确认这一步的回答，请稍后重试；你的进度保留着。"))


def record_evidence(agent: TutorAgent, student_input: StudentInput, judgment: Judgment | None):
    """把本次作答和它的判定存成证据；决策只能引用这些真实证据。"""
    engine = agent.engine
    engine.remember_resource()
    if not isinstance(student_input, ChoiceInput | NumberInput | TextInput):
        return
    step = engine.step
    if judgment is not None:
        verdict = judgment.verdict if judgment.confidence >= 0.7 else "uncertain"
    elif engine.needs_judgment(student_input) or not step.accept.can_evaluate(student_input):
        verdict = "uncertain"
    else:
        verdict = "correct" if step.accept.matches(student_input) else "incorrect"
    focus = agent.focus()
    engine.teaching.add(
        TeachingEvidence(
            id=f"answer:{agent.input_count + 1}",
            resource_id=step.id,
            question=focus.question,
            focus_id=focus.id,
            input=student_input.to_wire(),
            verdict=verdict,
            assisted=engine.current_assisted,
        )
    )


def entry_evidence(agent: TutorAgent) -> None:
    """练习入口带来的作答：只作诊断证据，不能直接完成；已有的帮助不会被忘记。"""
    engine = agent.engine
    attempt = agent.context.initial_attempt
    if engine.teaching.evidence:
        return
    hints = max(agent.context.practice_hints_used, attempt.hints_used if attempt else 0)
    if attempt is None:
        engine.record_entry_attempt(incorrect=False, hints_used=hints)
        return
    entry = (
        ChoiceInput(key=attempt.value)
        if attempt.kind == "choice"
        else NumberInput(value=attempt.value)
        if attempt.kind == "number"
        else TextInput(text=attempt.value)
    )
    final = engine.script.steps[-1]
    evaluable = (
        engine.script.can_solve
        and not engine.script.uncertain
        and not isinstance(final.accept, AnyAnswer | TextAnswer)
        and final.accept.can_evaluate(entry)
    )
    verdict = (
        ("correct" if final.accept.matches(entry) else "incorrect") if evaluable else "uncertain"
    )
    engine.teaching.add(
        TeachingEvidence(
            id="practice-entry",
            resource_id="original",
            focus_id=f"original:{agent.problem.id}",
            question=agent.problem.stem,
            input=entry.to_wire(),
            verdict=verdict,
            assisted=hints > 0,
            submitted=attempt.reported_correct is not None,
        )
    )
    engine.record_entry_attempt(
        incorrect=verdict == "incorrect" and attempt.reported_correct is not None,
        hints_used=hints,
    )


def entry_resource(agent: TutorAgent) -> ScriptStep:
    """没有模型决策时的起点：按入口作答匹配常见错误，否则第一个不是“读题”的资源。"""
    engine = agent.engine
    if engine.teaching.evidence:
        entry = engine.teaching.evidence[-1]
        if entry.verdict == "correct":
            return engine.script.steps[-1]
        answer = STUDENT_INPUT.validate_python(entry.input)
        for step in engine.script.steps:
            if any(m.match.matches(answer) for m in step.mistakes):
                return step
    return next(
        (step for step in engine.script.steps if step.phase.value != "understand"),
        engine.script.steps[0],
    )
