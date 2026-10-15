import copy

import pytest

from aigateway.protocol.problem import Problem, ProblemOption
from aigateway.protocol.tutor import ChoiceInput, NumberInput, TextInput
from aigateway.tutor.skills import LessonPlan, PlanError, plan_to_script

BASE = {
    "steps": [
        {
            "phase": "answer",
            "question": "Is the final result 90?",
            "answer": {
                "kind": "choice",
                "value": "a",
                "choices": [{"key": "a", "text": "yes"}, {"key": "b", "text": "no"}],
            },
            "hints": ["Is it 90?", "Recompute the price."],
            "on_correct": "Correct",
        }
    ],
    "final_answer": "90",
    "final_value": "90",
    "summary_title": "pricing",
    "method_points": ["inverse operation"],
}
PROBLEM = Problem(
    id="price", stem="Cost 60; selling at 80% of list yields 20% profit. Find list price."
)


def test_confirmation_cannot_solve_original_but_numeric_submission_can():
    final = plan_to_script(LessonPlan.model_validate(BASE), PROBLEM).steps[-1]
    assert final.awaiting.kind == "number"
    assert not final.accept.can_evaluate(ChoiceInput(key="a"))
    assert final.accept.matches(NumberInput(value="90"))
    assert not final.accept.matches(NumberInput(value="57.6"))
    assert "90" not in final.hints[0]


def test_unverified_confirmation_is_rejected():
    raw = copy.deepcopy(BASE)
    raw["final_value"] = "a"
    with pytest.raises(PlanError):
        plan_to_script(LessonPlan.model_validate(raw), PROBLEM)


def test_actual_choice_question_remains_choice():
    final = plan_to_script(
        LessonPlan.model_validate(BASE),
        Problem(
            id="c",
            type="choice",
            stem="Choose",
            options=[ProblemOption(key="a", text="yes"), ProblemOption(key="b", text="no")],
        ),
    ).steps[-1]
    assert final.awaiting.kind == "choice" and final.accept.matches(ChoiceInput(key="a"))


def test_existing_numeric_resource_keeps_unit():
    raw = copy.deepcopy(BASE)
    raw["steps"][-1]["answer"] = {"kind": "number", "value": "90", "unit": "yuan"}
    final = plan_to_script(LessonPlan.model_validate(raw), PROBLEM).steps[-1]
    assert final.awaiting.unit == "yuan"


def test_multipart_requires_complete_response():
    raw = copy.deepcopy(BASE)
    raw.update(final_values=["20", "21"], final_answer="Perimeter 20; area 21")
    final = plan_to_script(
        LessonPlan.model_validate(raw), Problem(id="m", stem="Rectangle. (1) Perimeter; (2) Area")
    ).steps[-1]
    assert final.awaiting.kind == "text" and final.accept.accepted == ("Perimeter 20; area 21",)


def test_expression_answer_is_still_an_expression():
    raw = copy.deepcopy(BASE)
    raw["final_value"] = "x+2"
    final = plan_to_script(LessonPlan.model_validate(raw), PROBLEM).steps[-1]
    assert final.awaiting.kind == "text" and final.accept.matches(TextInput(text="2+x"))
