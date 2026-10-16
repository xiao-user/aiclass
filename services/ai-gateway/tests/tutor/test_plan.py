"""备课结果的程序校验（docs/tech/ai-gateway.md 5.2）：能自动纠正的照收，判不了的让模型改。"""

import pytest
from pydantic import ValidationError

from aigateway.protocol.base import TutorPhase
from aigateway.protocol.problem import Problem, ProblemOption
from aigateway.protocol.tutor import NumberInput
from aigateway.tutor.answers import ExpressionAnswer
from aigateway.tutor.skills import LessonPlan, PlannedAnswer, _accept, plan_to_script


def test_expression_marked_as_number_is_judged_as_expression():
    # GLM-5.3-Flash 实测：问"用 x 表示生产螺母的人数"，答案 22-x 却标成 number
    answer = PlannedAnswer.model_validate({"kind": "number", "value": "22-x"})
    assert answer.kind == "expression"
    assert isinstance(_accept(answer), ExpressionAnswer)


def test_json_number_is_accepted_as_value():
    assert PlannedAnswer.model_validate({"kind": "number", "value": -11}).value == "-11"


def test_extra_method_points_and_mistakes_are_dropped():
    step = {
        "phase": "answer",
        "question": "x 等于多少？",
        "answer": {"kind": "number", "value": "-11"},
        "hints": ["去分母", "移项"],
        "mistakes": [{"answer": str(n), "feedback": "再算算"} for n in range(5)],
        "on_correct": "对！",
    }
    plan = LessonPlan.model_validate(
        {
            "steps": [step],
            "final_answer": "x=-11",
            "summary_title": "解含分母的方程",
            "method_points": ["去分母", "去括号", "移项", "系数化为 1", "验算"],
        }
    )
    assert plan.method_points == ["去分母", "去括号", "移项", "系数化为 1"]
    assert len(plan.steps[0].mistakes) == 3


@pytest.mark.parametrize(
    "answer",
    [
        {"kind": "number", "value": "原价乘以 0.8 的结果"},
        {"kind": "number", "value": "10, 12"},
        {"kind": "choice", "value": "c", "choices": [{"key": "a", "text": "0.8"}]},
    ],
)
def test_answer_the_program_cannot_judge_is_rejected(answer):
    # 校验失败时 Harness 会带着错误让模型改一次
    with pytest.raises(ValidationError):
        PlannedAnswer.model_validate(answer)


# ---------------------------------------------------------------- 选择题的最后一步用题目自己的选项


def choice_plan(final_choices: list[dict]) -> LessonPlan:
    return LessonPlan.model_validate(
        {
            "steps": [
                {
                    "phase": "strategy",
                    "question": "这是在作哪个角的平分线？",
                    "answer": {
                        "kind": "choice",
                        "value": "a",
                        "choices": [{"key": "a", "text": "顶角"}, {"key": "b", "text": "底角"}],
                    },
                    "hints": ["看弧的位置。", "弧在顶点上。"],
                    "on_correct": "对。",
                },
                {
                    "phase": "answer",
                    "question": "∠DAC 是多少度？",
                    "answer": {"kind": "choice", "value": "c", "choices": final_choices},
                    "hints": ["顶角是 70°。", "平分后是一半。"],
                    "on_correct": "对！",
                },
            ],
            "final_answer": "选 C",
            "final_value": "c",
            "summary_title": "角平分线",
            "method_points": ["角平分线"],
        }
    )


BANK_PROBLEM = Problem(
    id="cmm-4215",
    stem="如图，求 $\\angle DAC$ 的度数为（　　）",
    options=[
        ProblemOption(key=k, text=f"$ {n}^{{\\circ}} $".replace(" ", ""))
        for k, n in zip("abcd", (45, 40, 35, 30), strict=True)
    ],
)


def test_final_choice_step_shows_the_problems_own_options_verbatim():
    # 模型抄选项时改写了写法（$35^\circ$ 而不是 $35^{\circ}$）、字母大小写不同：以题目的为准
    copied = [
        {"key": k.upper(), "text": f"${n}^\\circ$"}
        for k, n in zip("abcd", (45, 40, 35, 30), strict=True)
    ]
    script = plan_to_script(choice_plan(copied), BANK_PROBLEM)
    shown = [(c.key, c.text) for c in script.steps[-1].awaiting.choices]
    assert shown == [(o.key, o.text) for o in BANK_PROBLEM.options]
    # 中间步骤的选项（模型自己出的）不动
    assert [c.text for c in script.steps[0].awaiting.choices] == ["顶角", "底角"]


def test_options_with_different_letters_are_left_as_the_model_wrote_them():
    # 模型少写了一个选项：字母对不上，不强行替换（替换了正确选项的字母可能就不对了）
    three = [
        {"key": "a", "text": "$45^\\circ$"},
        {"key": "b", "text": "$40^\\circ$"},
        {"key": "c", "text": "$35^\\circ$"},
    ]
    script = plan_to_script(choice_plan(three), BANK_PROBLEM)
    assert [c.key for c in script.steps[-1].awaiting.choices] == ["a", "b", "c"]


def test_generated_choice_variant_keeps_its_own_options_and_identity():
    raw = choice_plan([{"key": "a", "text": "120"}, {"key": "c", "text": "160"}]).model_dump()
    raw["variant"] = {
        "stem": "3+4的结果是（ ）",
        "question": "选出结果",
        "solution_steps": ["把两个数相加"],
        "answer": {
            "kind": "choice",
            "value": "b",
            "choices": [{"key": "a", "text": "6"}, {"key": "b", "text": "7"}],
        },
    }
    first = plan_to_script(LessonPlan.model_validate(raw), Problem(id="p", stem="原题"))
    assert [(o.key, o.text) for o in first.variant.problem.options] == [("a", "6"), ("b", "7")]
    assert first.variant.final_answer == "B. 7"
    raw["variant"]["answer"]["choices"][1]["text"] = "8"
    second = plan_to_script(LessonPlan.model_validate(raw), Problem(id="p", stem="原题"))
    assert first.variant.problem.id != second.variant.problem.id


def test_plan_without_a_final_answer_check_is_rejected():
    raw = choice_plan([{"key": "a", "text": "120"}, {"key": "c", "text": "160"}]).model_dump()
    raw["steps"][-1]["phase"] = "solve"
    with pytest.raises(ValidationError, match="最后一步必须是 answer"):
        LessonPlan.model_validate(raw)


# ---------------------------------------------------------------- 最后一步必须核对原题的最终答案

EQUATION = Problem(id="eq", stem="解方程 3x+5=26。")


def equation_plan(
    *, last_question: str, last_value: str, last_hints: tuple[str, str]
) -> LessonPlan:
    return LessonPlan.model_validate(
        {
            "steps": [
                {
                    "phase": "solve",
                    "question": "两边同时减 5 后，3x 等于多少？",
                    "answer": {"kind": "number", "value": "21"},
                    "hints": ["把 5 移到右边。", "算 26 减 5。"],
                    "on_correct": "对。",
                },
                {
                    "phase": "answer",
                    "question": last_question,
                    "answer": {"kind": "number", "value": last_value},
                    "hints": list(last_hints),
                    "mistakes": [{"answer": "31", "feedback": "这是 26 加 5 的结果。"}],
                    "on_correct": "对！",
                },
            ],
            "final_answer": "x=7",
            "final_value": "7",
            "summary_title": "解一元一次方程",
            "method_points": ["移项"],
        }
    )


def test_final_step_that_asks_a_check_value_is_replaced_by_the_original_final_answer():
    # 真实模型把最后一步设计成"代回检验"要学生算 26：学生交出真正的最终答案 7 反而被判错
    plan = equation_plan(
        last_question="最后检验：把 x=7 代回原方程，3×7+5 等于多少？",
        last_value="26",
        last_hints=("代入 x=7 检验。", "3×7+5 的结果是 26。"),
    )
    final = plan_to_script(plan, EQUATION).steps[-1]
    assert final.phase == TutorPhase.answer
    assert final.ask[0]["markdown"] == "请提交这道题的最终答案，我来核对。"
    assert final.accept.matches(NumberInput(value="7"))
    assert not final.accept.matches(NumberInput(value="26"))
    assert final.mistakes == []  # 原来那条常见错误针对的是别的量
    assert "x=7" not in " ".join(final.hints[:3])  # 提示里不能直接写出最终答案


def test_final_step_that_already_asks_the_final_answer_is_kept():
    plan = equation_plan(
        last_question="x 等于多少？", last_value="7.0", last_hints=("先做除法。", "21 除以 3。")
    )
    final = plan_to_script(plan, EQUATION).steps[-1]
    assert final.ask[0]["markdown"] == "x 等于多少？"
    assert final.accept.matches(NumberInput(value="7"))
    assert len(final.mistakes) == 1


def test_summary_keeps_the_verified_final_values_for_answer_protection():
    plan = equation_plan(
        last_question="x 等于多少？", last_value="7", last_hints=("先做除法。", "21 除以 3。")
    )
    assert plan_to_script(plan, EQUATION).summary.final_values == ("7",)
    raw = plan.model_dump()
    raw.update(final_values=["7", "-2"], final_answer="x=7 或 x=-2")
    many = plan_to_script(LessonPlan.model_validate(raw), EQUATION).summary
    assert many.final_values == ("7", "-2")


def test_choice_problem_has_no_verified_numbers_to_protect():
    # 选择题的核验值是选项字母，不是数：留空，答案保护退回到答案那句话里的数
    script = plan_to_script(choice_plan([{"key": "c", "text": "35"}]), BANK_PROBLEM)
    assert script.summary.final_values == ()
