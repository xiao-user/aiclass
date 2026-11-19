"""讲题保护的答案里，分数是一个数：答案是分数照样拦得住，也不拿它的分子、分母去拦别的话。"""

from dataclasses import replace

from aigateway.education.guards import AnswerLeakGuard, GuardContext, ProtectedAnswer
from aigateway.protocol.problem import Problem
from aigateway.tutor.agent import final_numbers
from aigateway.tutor.authoring import LessonPlan, plan_to_script
from aigateway.tutor.hints import _numbers, unknown_numbers, visible_text

from ..tutor_kit import ABS, ABS_PLAN, SHIRT, SHIRT_PLAN


def lesson(data, raw):
    problem = Problem.model_validate(raw)
    return plan_to_script(LessonPlan.model_validate(data), problem), problem


def final_guard(script, problem):
    numbers = final_numbers(script, problem)
    ctx = GuardContext(protected=[ProtectedAnswer("final", numbers)], public_text=problem.stem)
    return numbers, ctx


def test_fraction_option_of_a_choice_answer_is_protected_as_one_number():
    numbers, ctx = final_guard(*lesson(ABS_PLAN, ABS))
    assert numbers == ("1/2",)
    guard = AnswerLeakGuard()
    assert guard.check("|-1| 和 |1| 都等于 1。", ctx).action == "allow"
    assert guard.check("所以绝对值最小的是 $\\frac{1}{2}$。", ctx).action == "rewrite"


def test_latex_final_value_is_protected_as_one_number():
    script, problem = lesson(SHIRT_PLAN, SHIRT)
    script = replace(script, summary=replace(script.summary, final_values=("-\\frac{1}{5}",)))
    numbers, ctx = final_guard(script, problem)
    assert numbers == ("-\\frac{1}{5}",)
    guard = AnswerLeakGuard()
    assert guard.check("互为倒数的两个数相乘等于 1。", ctx).action == "allow"
    assert guard.check("所以答案是 -1/5。", ctx).action == "rewrite"


def test_hints_may_repeat_the_numerator_or_denominator_of_a_fraction_in_the_problem():
    script, _ = lesson(ABS_PLAN, ABS)
    options = [{**o, "text": "$\\frac{1}{6}$"} if o["key"] == "b" else o for o in ABS["options"]]
    problem = Problem.model_validate({**ABS, "options": options})
    public = visible_text(problem, script.steps[0])
    ctx = GuardContext(protected=[ProtectedAnswer("step", ("6",))], public_text=public)
    assert AnswerLeakGuard().check("分母 6 表示平均分成 6 份。", ctx).action == "allow"
    allowed = _numbers("把 $\\frac{1}{6}$ 化成小数")
    assert not unknown_numbers("分母 6 表示平均分成 6 份。", allowed)
    assert not unknown_numbers("也就是 1/6。", allowed)
    assert "5/6" in unknown_numbers("先算 5/6。", allowed)
    assert not unknown_numbers("先算 $x-\\frac{1}{2}$。", _numbers("求 $x - \\frac{1}{2}$ 的值"))
