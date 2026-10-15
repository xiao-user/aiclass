"""评测工具：正确率、"答错且没提醒"、题面说漏答案、按年级均匀取题。"""

import io
import json

from PIL import Image

from aigateway.bank import BankRecord, Reference, dump_records
from aigateway.bank.entries import RecordAnswer, RecordFigure, RecordSource
from aigateway.evals import EvalCase, evaluate, load_cases
from aigateway.evals.cases import pick
from aigateway.figures import FigureLibrary
from aigateway.harness import Harness
from aigateway.harness.models import ModelRouter, ScriptedModel, Tier
from aigateway.harness.tools import MATH_TOOLS, ToolRegistry
from aigateway.ops import UsageMeter
from aigateway.protocol.base import Grade, ProblemType
from aigateway.protocol.problem import Problem, ProblemFigure, ProblemOption
from aigateway.tutor.planning import find_leaks
from aigateway.tutor.skills import LessonPlan

OPTIONS = [
    ProblemOption(key=k, text=f"${n}$") for k, n in zip("abcd", (120, 140, 160, 180), strict=True)
]


def case(case_id: str, grade: str = "grade7", answer: str = "c") -> EvalCase:
    problem = Problem(
        id=case_id,
        grade=grade,
        type="choice",
        stem="一件衣服原价 200 元，打八折后售价是（　　）元",
        options=OPTIONS,
    )
    return EvalCase(case_id, grade, problem, Reference("choice", answer))


def plan_json(final_key: str, question: str = "打八折，就是把原价乘以多少？") -> str:
    plan = {
        "steps": [
            {
                "phase": "strategy",
                "question": question,
                "answer": {
                    "kind": "choice",
                    "value": "a",
                    "choices": [{"key": "a", "text": "0.8"}, {"key": "b", "text": "0.2"}],
                },
                "hints": ["想想「八折」是原价的几成。", "八折就是原价的 80%。"],
                "on_correct": "对。",
            },
            {
                "phase": "answer",
                "question": "那么售价是多少元？",
                "answer": {
                    "kind": "choice",
                    "value": final_key,
                    "choices": [{"key": o.key, "text": o.text} for o in OPTIONS],
                },
                "hints": ["用原价乘以 0.8。", "$200 \\times 0.8$ 等于多少？"],
                "on_correct": "完全正确！",
            },
        ],
        "final_answer": "售价是 160 元",
        "final_value": final_key,
        "summary_title": "打折问题",
        "method_points": ["打几折就是乘以零点几"],
    }
    return json.dumps(plan, ensure_ascii=False)


def solve_json(value: str) -> str:
    return json.dumps({"final_answer": value, "final_value": value})


def harness_with(plans=(), solves=()) -> Harness:
    model = ScriptedModel(
        {"讲题脚本": list(plans), "独立解出": list(solves)}, name="test:reasoning"
    )
    meter = UsageMeter()
    return Harness(ModelRouter({Tier.reasoning: [model]}, meter=meter), ToolRegistry(MATH_TOOLS))


async def test_solve_suite_scores_against_the_reference():
    harness = harness_with(solves=[solve_json("c"), solve_json("a"), solve_json("三百")])
    cases = [case("q1"), case("q2", "grade8"), case("q3", "grade9")]
    report = await evaluate(harness, "", cases, suites=["solve"], concurrency=1)
    summary = report.summary()["solve"]
    assert summary["cases"] == 3 and summary["correct"] == 1
    assert summary["by_grade"] == {"grade7": 1.0, "grade8": 0.0, "grade9": 0.0}
    assert summary["tokens"] > 0  # 按题归到 eval:solve:<题号> 下统计
    wrong = [r for r in report.results if r.correct is False]
    assert [r.case for r in wrong] == ["q2", "q3"] and "标准答案" in wrong[0].detail


async def test_model_failure_is_reported_not_counted_as_wrong():
    harness = harness_with(solves=["不是 JSON", "还是不是 JSON"])
    report = await evaluate(harness, "", [case("q1")], suites=["solve"], concurrency=1)
    result = report.results[0]
    assert result.correct is None and "SkillError" in result.failed
    assert report.summary()["solve"]["failed"] == 1 and report.summary()["solve"]["correct"] == 0


async def test_plan_suite_separates_flagged_errors_from_confident_ones():
    # q1 对；q2 备课和求解都错成 a（答错且没提醒）；q3 备课错成 a、求解是 c（答错但标了没把握）
    harness = harness_with(
        plans=[plan_json("c"), plan_json("a"), plan_json("a")],
        solves=[solve_json("c"), solve_json("a"), solve_json("c")],
    )
    cases = [case("q1"), case("q2"), case("q3")]
    report = await evaluate(harness, "", cases, suites=["plan"], concurrency=1)
    summary = report.summary()["plan"]
    assert summary["correct"] == 1 and summary["wrong"] == 2
    assert summary["wrongly_confident"] == 1 and summary["wrong_but_flagged"] == 1
    assert summary["flagged_total"] == 1 and summary["leaked"] == 0
    text = report.text()
    assert "答错且没提醒 1 道" in text and "答错 plan q2" in text and "晚到补标 0 道" in text


def number_plan(first_question: str, second_question: str = "那么售价是多少元？") -> LessonPlan:
    """两步：先问折扣是多少（选择），再问售价（数值 160）。"""
    plan = json.loads(plan_json("c"))
    plan["steps"][0]["question"] = first_question
    plan["steps"][1]["question"] = second_question
    plan["steps"][1]["answer"] = {"kind": "number", "value": "160", "unit": "元"}
    plan["final_value"] = "160"
    return LessonPlan.model_validate(plan)


NUMBER_PROBLEM = Problem(id="p", stem="一件衣服原价 200 元，打八折后售价是多少元？")


async def test_plan_still_leaking_after_rewrite_is_rejected_before_delivery():
    leaky = json.loads(plan_json("c", question="打八折后是 160 元，八折就是乘以多少？"))
    leaky["steps"][1]["answer"] = {"kind": "number", "value": "160"}
    leaky["final_value"] = "160"
    # 提问里写出了答案：网关会让模型重写一次，重写后还是写了，才算说漏
    rewritten = json.dumps(leaky, ensure_ascii=False)
    harness = harness_with(plans=[rewritten, rewritten], solves=[solve_json("160")])
    problem = NUMBER_PROBLEM.model_copy(update={"id": "q1"})
    numeric = EvalCase("q1", "grade7", problem, Reference("number", "160"))
    report = await evaluate(harness, "", [numeric], suites=["plan"], concurrency=1)
    assert report.results[0].failed and "仍泄露答案" in report.results[0].failed
    assert report.summary()["plan"]["leaked"] == 0


def test_leak_means_a_computed_result_written_into_a_question():
    assert find_leaks(number_plan("先想想，打八折后是 160 元吧？"), NUMBER_PROBLEM)
    assert not find_leaks(number_plan("打八折，就是把原价乘以多少？"), NUMBER_PROBLEM)
    # 题干里本来就有的数不算（200、八折）
    assert not find_leaks(number_plan("原价 200 元，打八折，乘以多少？"), NUMBER_PROBLEM)


def test_numbers_the_student_already_answered_may_be_reused_later():
    plan = json.loads(plan_json("c"))
    plan["steps"][0]["answer"] = {"kind": "number", "value": "160"}
    plan["steps"][1]["question"] = "刚才你算出 160，现在请选出售价对应的选项。"
    plan["final_value"] = "160"
    assert not find_leaks(
        LessonPlan.model_validate(plan), NUMBER_PROBLEM
    )  # 160 是前一步学生自己答的


def test_options_and_choice_answers_are_not_treated_as_secrets():
    # 选择题：题面选项里的数、"选哪个"都不是备课模型能"漏"的东西
    choice_problem = Problem(
        id="c",
        stem="一件衣服原价 200 元，打八折后售价是（　　）元",
        options=OPTIONS,
    )
    plan = LessonPlan.model_validate_json(
        plan_json("c", question="选项里有 160，想想八折后是多少？")
    )
    assert not find_leaks(plan, choice_problem)


def test_picking_cases_is_balanced_by_grade_and_repeatable():
    cases = [case(f"a{i}", "grade7") for i in range(10)]
    cases += [case(f"b{i}", "grade8") for i in range(10)]
    cases += [case(f"c{i}", "grade9") for i in range(2)]
    picked = pick(cases, limit=6, seed=3)
    assert sorted(c.grade for c in picked) == ["grade7"] * 2 + ["grade8"] * 2 + ["grade9"] * 2
    assert [c.id for c in pick(cases, limit=6, seed=3)] == [c.id for c in picked]
    assert {c.grade for c in pick(cases, grade="grade9")} == {"grade9"}
    assert len(pick(cases)) == 22


# ---------------------------------------------------------------- 带配图的题


def figure_case(case_id: str, grade: str = "grade8") -> EvalCase:
    problem = Problem(
        id=case_id,
        grade=grade,
        type="choice",
        stem="如图，在直角三角形中求斜边上的高（　　）",
        options=OPTIONS,
        figures=[ProblemFigure(id="fig1", url="/v1/problems/figures/cmm-1.jpg")],
    )
    return EvalCase(case_id, grade, problem, Reference("choice", "c"))


def library_with_figure(tmp_path) -> FigureLibrary:
    (tmp_path / "figures").mkdir()
    out = io.BytesIO()
    Image.new("RGB", (120, 90), "white").save(out, "JPEG")
    (tmp_path / "figures" / "cmm-1.jpg").write_bytes(out.getvalue())
    return FigureLibrary(None, tmp_path / "figures")


async def test_figure_cases_show_the_model_the_figure_and_are_counted(tmp_path):
    model = ScriptedModel({"独立解出": [solve_json("c"), solve_json("a")]}, name="test:reasoning")
    harness = Harness(ModelRouter({Tier.reasoning: [model]}), ToolRegistry(MATH_TOOLS))
    cases = [figure_case("f1"), figure_case("f2")]
    report = await evaluate(
        harness, "", cases, suites=["solve"], concurrency=1, figures=library_with_figure(tmp_path)
    )
    assert all(r.messages[-1].has_images for r in model.requests)
    summary = report.summary()["solve"]
    assert summary["with_figures"] == 2 and summary["with_figures_correct"] == 1
    assert "带配图的题 2 道，答对 1 道" in report.text()


async def test_without_a_figure_library_the_model_gets_only_the_words(tmp_path):
    model = ScriptedModel({"独立解出": [solve_json("c")]}, name="test:reasoning")
    harness = Harness(ModelRouter({Tier.reasoning: [model]}), ToolRegistry(MATH_TOOLS))
    await evaluate(harness, "", [figure_case("f1")], suites=["solve"], concurrency=1)
    sent = model.requests[0].messages[-1]
    assert not sent.has_images and "图片没能提供给你" in sent.content


def test_pick_can_choose_figure_problems_or_the_rest():
    cases = [case("a1"), case("a2"), figure_case("f1"), figure_case("f2")]
    assert {c.id for c in pick(cases, figures="only")} == {"f1", "f2"}
    assert {c.id for c in pick(cases, figures="none")} == {"a1", "a2"}
    assert len(pick(cases)) == 4


def test_cases_whose_figure_files_are_missing_are_left_out(tmp_path):
    def record(pid: str, file: str | None) -> BankRecord:
        return BankRecord(
            id=pid,
            grade=Grade.grade8,
            type=ProblemType.solve,
            stem="如图，求 $\\angle 1$ 的度数是多少，写出过程",
            figures=[RecordFigure(file=file)] if file else [],
            answer=RecordAnswer(kind="number", value="50"),
            source=RecordSource(dataset="t", license="MIT", id=pid),
        )

    library_with_figure(tmp_path)  # figures/cmm-1.jpg 存在
    path = tmp_path / "cases.jsonl"
    dump_records([record("a", "cmm-1.jpg"), record("b", "cmm-2.jpg"), record("c", None)], path)
    assert {c.id for c in load_cases([path], tmp_path)} == {"a", "c"}
    assert {c.id for c in load_cases([path])} == {"a", "b", "c"}  # 不检查图片目录时都读
