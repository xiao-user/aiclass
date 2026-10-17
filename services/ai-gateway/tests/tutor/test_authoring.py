"""教研分析 → 检查点（docs/tech/learning-agent-runtime.md 5.1）：最终核对由程序按核验过的答案生成。"""

import copy

import pytest
from pydantic import ValidationError

from aigateway.protocol.problem import Problem
from aigateway.protocol.tutor import ChoiceInput, NumberInput, TextInput
from aigateway.tutor.answers import ChoiceAnswer, ExpressionAnswer, NumberAnswer, TextAnswer
from aigateway.tutor.authoring import (
    PLAN_SKILL,
    LessonPlan,
    PlanError,
    find_leaks,
    plan_to_script,
)
from aigateway.tutor.prompts import problem_text
from aigateway.tutor.script import TutorScript

from ..tutor_kit import ABS, ABS_PLAN, SHIRT, SHIRT_PLAN, plan


def lesson(data=SHIRT_PLAN, problem=SHIRT) -> TutorScript:
    return plan_to_script(LessonPlan.model_validate(data), Problem.model_validate(problem))


# ---------------------------------------------------------------- 最终核对由程序生成


def test_choice_problem_final_check_is_the_problem_itself_with_its_own_options():
    script = lesson(ABS_PLAN, ABS)
    [final] = script.finals
    assert final.id == "final" and final.phase == "answer"
    assert final.awaiting.kind == "choice"
    assert [(c.key, c.text) for c in final.awaiting.choices] == [
        (o["key"], o["text"]) for o in ABS["options"]
    ]
    assert final.accept == ChoiceAnswer(frozenset({"b"}))
    # 问法是程序的一句话，不是模型写的、不带答案
    assert final.ask == [{"type": "question", "markdown": "回到原题：选出正确的选项。"}]
    # 错误选项指向误解库，答出它时看到误解的反馈
    wrong = final.mistake_for(ChoiceInput(key="a"))
    assert wrong.misconception == "m1" and "-5" in wrong.feedback
    assert final.mistake_for(ChoiceInput(key="c")).misconception == "m2"
    assert final.mistake_for(ChoiceInput(key="d")) is None
    assert final.hints == ABS_PLAN["final_hints"]


def test_option_text_instead_of_the_letter_is_understood():
    data = plan(ABS_PLAN, answers=[{"kind": "choice", "value": "B."}])
    assert lesson(data, ABS).finals[0].accept == ChoiceAnswer(frozenset({"b"}))


def test_number_answer_final_check_is_a_number_input_with_its_unit():
    script = lesson()
    [final] = script.finals
    assert final.awaiting.kind == "number" and final.awaiting.unit == "元"
    assert final.accept.matches(NumberInput(value="160元"))
    assert final.mistake_for(NumberInput(value="102.4")).misconception == "m1"
    assert script.summary.final_values == ("160",)
    assert script.summary.suggested_error_cause == "method"  # 第一条误解的类别


def test_expression_answer_is_checked_as_an_expression():
    data = plan(answers=[{"kind": "expression", "value": "x=160"}])
    [final] = lesson(data).finals
    assert isinstance(final.accept, ExpressionAnswer) and final.awaiting.kind == "text"
    assert final.accept.matches(TextInput(text="160=x"))


def test_text_answer_is_left_to_the_text_check():
    data = plan(answers=[{"kind": "text", "value": "相等|对顶角"}])
    [final] = lesson(data).finals
    assert isinstance(final.accept, TextAnswer) and final.awaiting.kind == "text"


def test_each_subquestion_gets_its_own_final_check():
    problem = {**SHIRT, "stem": "（1）求标价；（2）求打折后便宜了多少元。"}
    data = plan(
        answers=[{"kind": "number", "value": "160"}, {"kind": "number", "value": "32"}],
        final_answer="（1）160 元；（2）32 元",
    )
    finals = lesson(data, problem).finals
    assert [f.id for f in finals] == ["final-1", "final-2"]
    assert "第（2）问" in finals[1].ask[0]["markdown"]
    with pytest.raises(PlanError, match="2 个小问"):
        lesson(plan(answers=[{"kind": "number", "value": "160"}]), problem)


@pytest.mark.parametrize(
    ("problem", "answers", "message"),
    [
        (ABS, [{"kind": "number", "value": "0.5"}], "选择题"),
        (ABS, [{"kind": "choice", "value": "e"}], "不在题目的选项里"),
        (SHIRT, [{"kind": "choice", "value": "a"}], "没有选项"),
    ],
)
def test_answers_that_do_not_fit_the_problem_are_sent_back(problem, answers, message):
    data = plan(ABS_PLAN if problem is ABS else SHIRT_PLAN, answers=answers)
    with pytest.raises(PlanError, match=message):
        lesson(data, problem)


@pytest.mark.parametrize(
    "answer",
    [
        {"kind": "number", "value": "标价"},
        {"kind": "choice", "value": "选项二"},
        {"kind": "text", "value": " | "},
    ],
)
def test_final_answers_the_program_cannot_judge_fail_validation(answer):
    with pytest.raises(ValidationError):
        LessonPlan.model_validate(plan(answers=[answer]))


# ---------------------------------------------------------------- 教学检查点


def test_teaching_checkpoints_keep_their_order_hints_and_misconception_links():
    script = lesson()
    p1, p2 = script.teaching
    assert (p1.id, p1.phase, p1.awaiting.kind) == ("p1", "strategy", "choice")
    assert p1.mistake_for(ChoiceInput(key="b")).misconception == "m2"
    assert p2.accept == NumberAnswer(0.8, tolerance=pytest.approx(8e-05))
    assert [m.id for m in script.misconceptions] == ["m1", "m2"]
    assert script.misconception("m1").repair.startswith("先问清")


def test_a_checkpoint_whose_question_gives_away_its_answer_is_not_used():
    data = copy.deepcopy(SHIRT_PLAN)
    data["steps"].append(
        {
            "phase": "solve",
            "question": "解方程 $0.8x=128$，结果是 160 吗？",
            "answer": {"kind": "number", "value": "160"},
            "hints": ["两边除以 0.8", "得到 x"],
            "on_correct": "对",
        }
    )
    leaks = find_leaks(LessonPlan.model_validate(data), Problem.model_validate(SHIRT))
    assert [leak.step for leak in leaks] == [3]
    script = lesson(data)
    assert [s.id for s in script.teaching] == ["p1", "p2"]  # 泄漏的那一问不用，其余照编号


def test_a_checkpoint_that_is_the_original_question_in_disguise_is_not_used():
    # 真实备课写过：“四个数的绝对值分别是 5、1/2、1、√2，其中最小的是哪个？”——答案就是原题答案，
    # 学生答完它还要在最终核对里再答一遍
    data = copy.deepcopy(ABS_PLAN)
    data["steps"].append(
        {
            "phase": "solve",
            "question": "比一比四个数的绝对值，最小的是哪个？",
            "answer": {
                "kind": "choice",
                "value": "a",
                "choices": [{"key": "a", "text": "1/2"}, {"key": "b", "text": "1"}],
            },
            "hints": ["比大小", "最小的"],
            "on_correct": "对",
        }
    )
    assert [s.id for s in lesson(data, ABS).teaching] == ["p1", "p2"]
    numeric = copy.deepcopy(SHIRT_PLAN)
    numeric["steps"][1]["answer"] = {"kind": "number", "value": "160"}
    assert [s.id for s in lesson(numeric).teaching] == ["p1"]


def test_hints_below_l4_never_reveal_the_original_answer():
    data = copy.deepcopy(SHIRT_PLAN)
    data["steps"][0]["hints"] = ["想想八折", "标价是 160 元", "八折是 0.8", "完整：160 元"]
    p1 = lesson(data).teaching[0]
    assert p1.hints == ["想想八折", "八折是 0.8", "完整：160 元"]


def test_unknown_misconception_ids_in_mistakes_are_dropped():
    data = copy.deepcopy(SHIRT_PLAN)
    data["steps"][0]["mistakes"][0]["misconception"] = "m9"
    assert lesson(data).teaching[0].mistakes[0].misconception is None


def test_figure_facts_are_kept_only_for_problems_with_figures():
    data = plan(figure_facts="数轴上 m 在 -2 和 -1 之间")
    assert lesson(data).figure_facts == ""
    with_figure = {**SHIRT, "figures": [{"id": "f1", "url": "/v1/problems/figures/a.jpg"}]}
    assert lesson(data, with_figure).figure_facts == "数轴上 m 在 -2 和 -1 之间"


def test_choice_variant_has_its_own_options_once_and_a_stable_identity():
    script = lesson(ABS_PLAN, ABS)
    variant = script.variant
    assert variant.problem.type == "choice"
    assert [o.text for o in variant.problem.options] == ABS_PLAN["variant"]["options"]
    assert [c.text for c in variant.step.awaiting.choices] == ABS_PLAN["variant"]["options"]
    assert "A." not in variant.problem.stem
    assert variant.final_answer.startswith("A.")
    assert variant.problem.id == lesson(ABS_PLAN, ABS).variant.problem.id


def test_variant_choice_answer_must_be_one_of_its_options():
    # 程序要能判对错：正确选项不在选项里，和备课的每一步一样退回让模型改
    data = plan(
        variant={
            "answer": {"kind": "choice", "value": "c"},
            "options": ["6", "7"],
            "stem": "3+4的结果是（　　）",
            "question": "选出结果",
            "solution_steps": ["把两个数相加"],
        }
    )
    with pytest.raises(ValidationError, match="不在选项中"):
        LessonPlan.model_validate(data)


def test_variant_options_only_belong_to_a_choice_variant():
    # 填数的同类题没有选项：模型顺手写了 options 也不会变成题目卡上的选项列表
    data = plan(
        variant={
            "answer": {"kind": "number", "value": "7"},
            "options": ["6", "7"],
            "stem": "3+4等于几？",
            "question": "结果是多少？",
            "solution_steps": ["把两个数相加"],
        }
    )
    script = lesson(data)
    assert script.variant.problem.options == []
    assert script.variant.step.awaiting.choices == []


def test_lesson_round_trips_through_its_checkpoint_json():
    script = lesson(ABS_PLAN, ABS)
    again = TutorScript.from_json(script.to_json())
    assert again.to_json() == script.to_json()
    assert again.finals[0].mistake_for(ChoiceInput(key="a")).misconception == "m1"


# ---------------------------------------------------------------- 给模型看的东西


def test_the_planner_writes_the_answer_before_the_teaching():
    fields = list(LessonPlan.model_fields)
    assert fields.index("final_answer") < fields.index("answers") < fields.index("misconceptions")
    assert fields.index("misconceptions") < fields.index("steps")
    instructions = PLAN_SKILL.system_prompt()
    assert "最终核对由程序用原题生成" in instructions
    assert "每个错误选项都要对应一条误解" in instructions


def test_a_choice_problem_is_shown_with_stem_and_options_apart():
    text = problem_text(Problem.model_validate(ABS))
    assert text.startswith("题干：") and "选项（单独列出，不在题干里）" in text
