"""Tutor 领域检查点：脚本与引擎状态只在服务端保存，不下发答案。"""

from datetime import datetime

from pydantic import BaseModel, Field

from .answers import AnyAnswer, ChoiceAnswer, ExpressionAnswer, NumberAnswer, TextAnswer
from .script import ScriptStep, TutorScript
from .teaching import TeachingState


class EngineState(BaseModel):
    step_index: int = Field(ge=0)
    in_variant: bool
    completed: bool
    turn_counter: int = Field(ge=0)
    block_counter: int = Field(ge=0)
    attempts_in_step: int = Field(ge=0)
    attempts_since_hint: int = Field(ge=0)
    hint_level: int = Field(ge=0, le=4)
    last_hint_at: datetime | None
    step_started_at: datetime
    hints_used: int = Field(ge=0)
    max_hint_level: int = Field(ge=0, le=4)
    wrong_attempts: int = Field(ge=0)
    variant_attempts: int = Field(ge=0)
    variant_hint_level: int = Field(ge=0, le=4)
    variant_correct: bool | None
    variant_answer_correct: bool | None
    variant_hints_used: int = Field(ge=0)
    teaching: TeachingState = Field(default_factory=TeachingState)
    main_solved: bool


def script_json(script: TutorScript) -> dict:
    summary = script.summary
    result = {
        "intro": script.intro,
        "steps": [_step_json(step) for step in script.steps],
        "summary": {
            "title": summary.title,
            "points": summary.points,
            "finalAnswer": summary.final_answer,
            "suggestedErrorCause": summary.suggested_error_cause,
            "extra": summary.extra,
            "finalValues": list(summary.final_values),
        },
        "canSolve": script.can_solve,
        "uncertain": script.uncertain,
        "knowledgePointIds": script.knowledge_point_ids,
    }
    if script.variant is not None:
        variant = script.variant
        result["variant"] = {
            "problem": variant.problem.to_wire(),
            "step": _step_json(variant.step),
            "solution": variant.solution,
            "finalAnswer": variant.final_answer,
        }
    return result


def _step_json(step: ScriptStep) -> dict:
    return {
        "id": step.id,
        "phase": step.phase.value,
        "ask": step.ask,
        "awaiting": step.awaiting.to_wire(),
        "accept": _answer_json(step.accept),
        "mistakes": [
            {"match": _answer_json(m.match), "feedback": m.feedback} for m in step.mistakes
        ],
        "onCorrect": step.on_correct,
        "onWrong": step.on_wrong,
        "rephrase": step.rephrase,
        "hints": step.hints,
    }


def _answer_json(answer) -> dict:
    match answer:
        case ChoiceAnswer(keys=keys):
            return {"choices": sorted(keys)}
        case NumberAnswer(value=value, tolerance=tolerance):
            return {"number": value, "tolerance": tolerance}
        case ExpressionAnswer(expression=expression):
            return {"expression": expression}
        case TextAnswer(accepted=accepted):
            return {"text": list(accepted)}
        case AnyAnswer():
            return {"any": True}
    raise TypeError(f"unsupported checkpoint answer: {type(answer).__name__}")
