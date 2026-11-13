"""出题流水线（docs/tech/ai-item-generation.md 2.3、3.2）：措辞改写、独立求解 k 次、写进题池、留下每一次调用的记录。

用脚本假模型（ScriptedModel），不调真模型：按系统指令分流，措辞改写和独立求解各拿各的回复。
"""

import json

from aigateway.bank import BankEntry, Reference
from aigateway.bank.search import LocalQuestionBank
from aigateway.content import KnowledgePoint
from aigateway.harness import Harness
from aigateway.harness.models import ModelRouter
from aigateway.harness.models.base import Tier
from aigateway.harness.models.scripted import ScriptedModel
from aigateway.harness.tools import MATH_TOOLS, ToolRegistry
from aigateway.practice import GeneratedRecord
from aigateway.practice.generation import REGISTRY, render
from aigateway.practice.generation.pipeline import Generator
from aigateway.practice.pool import load_pool
from aigateway.protocol.base import Grade, ProblemType
from aigateway.protocol.problem import Problem

WORDING = "负责把一道已经出好的练习题的题干改写"
SOLVE = "独立解出这道初中题"
DIAGONALS = REGISTRY["m8a-triangle.polygon-concept/diagonals"]
POINTS = [KnowledgePoint("m8a-triangle", "三角形", "grade8")]
NAMES = {"m8a-triangle.polygon-concept": "多边形及其对角线"}


def first():
    """流水线对这个模板试的第一道题：种子 0、第一种题型（填空）。"""
    return render(DIAGONALS, 0, "fill")


def solved(value: str) -> str:
    return json.dumps({"final_answer": f"答案是 {value}", "final_value": value}, ensure_ascii=False)


def generator(replies, tmp_path, **options):
    model = ScriptedModel(replies)
    harness = Harness(
        ModelRouter({Tier.light: [model], Tier.verify: [model]}), ToolRegistry(MATH_TOOLS)
    )
    options.setdefault("run_dir", tmp_path / "run")
    return (
        Generator(harness, points=POINTS, skill_names=NAMES, run="t1", **options),
        model,
    )


async def test_a_reworded_problem_that_three_solvers_agree_on_goes_into_the_pool(tmp_path):
    c = first()
    reworded = "在一个凸 " + c.template_stem.split("一个 ")[1]
    gen, _ = generator(
        {
            WORDING: [json.dumps({"stem": reworded}, ensure_ascii=False)],
            SOLVE: [solved(c.answer_value)] * 3,
        },
        tmp_path,
    )
    report = await gen.generate([DIAGONALS], per_model=1)
    (record,) = report.accepted
    assert isinstance(record, GeneratedRecord) and record.stem == reworded and report.reworded == 1
    assert record.answer.value == c.answer_value and record.difficulty == DIAGONALS.band
    assert (
        record.skill == DIAGONALS.skill
        and record.kp == ["m8a-triangle"]
        and record.grade == Grade.grade8
    )
    assert record.verification.solver_agree == record.verification.solver_runs == 3
    assert record.verification.solver_models == ["scripted:test"]
    # 每一次调用（1 次改写 + 3 次独立求解）的输入、输出都留了记录；独立求解看不到答案
    calls = [
        json.loads(line)
        for line in (tmp_path / "run" / "calls.jsonl").read_text("utf-8").splitlines()
    ]
    assert [c["skill"] for c in calls] == ["practice.item_wording"] + ["practice.item_solve"] * 3
    assert all(call["output"] for call in calls)
    solve_input = "".join(calls[1]["input"])
    assert reworded in solve_input
    assert "参考答案" not in solve_input and "参考解答" not in solve_input
    assert c.analysis not in solve_input  # 解析（含答案）也不给
    summary = json.loads((tmp_path / "run" / "report.json").read_text("utf-8"))
    assert summary["accepted"] == 1 and summary["rejected"] == 0


async def test_a_rewording_that_changes_a_number_falls_back_to_the_template_sentence(tmp_path):
    c = first()
    n = c.draft.params["n"]
    unfaithful = c.template_stem.replace(f"${n}$", f"${n + 1}$")
    gen, _ = generator(
        {
            WORDING: [json.dumps({"stem": unfaithful}, ensure_ascii=False)],
            SOLVE: [solved(c.answer_value)] * 3,
        },
        tmp_path,
    )
    report = await gen.generate([DIAGONALS], per_model=1)
    (record,) = report.accepted
    assert record.stem == c.template_stem and report.reworded_fallback == 1


async def test_one_solver_disagreeing_keeps_the_problem_out(tmp_path):
    c = first()
    wrong = str(int(c.answer_value) + 1)
    gen, _ = generator(
        {SOLVE: [solved(c.answer_value), solved(wrong), solved(c.answer_value)]},
        tmp_path,
        wording=False,
    )
    report = await gen.generate([DIAGONALS], per_model=1, max_tries=1)
    assert report.accepted == []
    (rejection,) = report.rejected
    assert rejection.layer == "solver" and wrong in rejection.solver_answers


async def test_a_solver_that_gives_no_answer_also_keeps_it_out(tmp_path):
    c = first()
    empty = json.dumps({"final_answer": "不会"}, ensure_ascii=False)
    gen, _ = generator(
        {SOLVE: [solved(c.answer_value), empty, solved(c.answer_value)]}, tmp_path, wording=False
    )
    report = await gen.generate([DIAGONALS], per_model=1, max_tries=1)
    assert report.accepted == [] and report.rejected[0].layer == "solver"


async def test_a_problem_already_in_the_bank_is_dropped_before_any_model_call(tmp_path):
    c = first()
    bank = LocalQuestionBank(
        [
            BankEntry(
                problem=Problem(
                    id="cmm-1",
                    grade=Grade.grade8,
                    type=ProblemType.fill,
                    stem=c.stem,
                    knowledge_point_ids=["m8a-triangle"],
                ),
                reference=Reference(kind="number", value=c.answer_value),
            )
        ]
    )
    gen, model = generator({SOLVE: []}, tmp_path, wording=False, bank=bank)
    report = await gen.generate([DIAGONALS], per_model=1, max_tries=1)
    assert report.accepted == [] and report.rejected[0].layer == "dedupe" and model.requests == []


async def test_problems_already_in_the_pool_are_not_made_again(tmp_path):
    c = first()
    gen, _ = generator({SOLVE: [solved(c.answer_value)] * 3}, tmp_path, wording=False)
    (record,) = (await gen.generate([DIAGONALS], per_model=1, max_tries=1)).accepted
    again, model = generator({SOLVE: []}, tmp_path, wording=False, existing=[record])
    report = await again.generate([DIAGONALS], per_model=1, max_tries=1)
    assert report.accepted == [] and report.rejected[0].layer == "dedupe" and model.requests == []


async def test_accepted_records_load_back_from_the_pool_file(tmp_path):
    from aigateway.practice.pool import dump_pool

    c = first()
    gen, _ = generator({SOLVE: [solved(c.answer_value)] * 3}, tmp_path, wording=False)
    report = await gen.generate([DIAGONALS], per_model=1, max_tries=1)
    path = tmp_path / "generated" / "items.jsonl"
    dump_pool(report.accepted, path)
    assert [r.id for r in load_pool(path)] == [r.id for r in report.accepted]


async def test_a_solver_that_writes_the_option_text_after_the_letter_still_counts(tmp_path):
    model = REGISTRY["m9a-rotation.origin-symmetric/point"]
    c = render(model, 0, "choice")
    right = dict(c.options)[c.answer_value]
    replies = [
        solved(f"{c.answer_value.upper()}. {right}"),
        solved(c.answer_value),
        solved(f"{c.answer_value}）"),
    ]
    gen, _ = generator({SOLVE: replies}, tmp_path, wording=False)
    report = await gen.generate([model], per_model=1, max_tries=1)
    assert len(report.accepted) == 1
