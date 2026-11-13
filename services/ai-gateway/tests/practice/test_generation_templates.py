"""出题模板（docs/tech/ai-item-generation.md 2.2）：每个模板每组参数都过程序那几层核验；考点和先学关系对得上。"""

import json
from pathlib import Path

import pytest

from aigateway.config import Settings
from aigateway.practice.generation import REGISTRY, render
from aigateway.practice.generation.__main__ import main
from aigateway.practice.generation.checks import check_program, check_safety, check_structure

SKILLS = {
    s["id"]: s
    for s in json.loads(
        (Path(Settings(_env_file=None).content_dir) / "skill_graph.json").read_text("utf-8")
    )["skills"]
}
SEEDS = range(200)


def prerequisites(skill: str) -> set[str]:
    """skill_graph.json 里一个细则的先学闭包（requires 一路往回追）。"""
    seen: set[str] = set()
    stack = list(SKILLS[skill].get("requires", []))
    while stack:
        node = stack.pop()
        if node not in seen and node in SKILLS:
            seen.add(node)
            stack.extend(SKILLS[node].get("requires", []))
    return seen


@pytest.mark.parametrize("model", list(REGISTRY.values()), ids=lambda m: m.id)
def test_a_template_targets_a_real_skill_and_only_uses_what_comes_before_it(model):
    assert model.skill in SKILLS
    assert model.id.startswith(f"{model.skill}/")
    assert set(model.uses) <= prerequisites(model.skill)
    assert model.band in (1, 2, 3) and model.kinds


@pytest.mark.parametrize("model", list(REGISTRY.values()), ids=lambda m: m.id)
def test_every_seed_of_every_template_passes_the_program_checks(model):
    produced = {kind: 0 for kind in model.kinds}
    for seed in SEEDS:
        for kind in model.kinds:
            candidate = render(model, seed, kind)
            if candidate is None:
                continue
            produced[kind] += 1
            problems = (
                check_structure(candidate) + check_program(candidate) + check_safety(candidate)
            )
            assert problems == [], (seed, kind, candidate.stem, candidate.options, problems)
    # 每种声明的题型都真能出来（值类出选择题要凑够 3 个干扰项，有的参数凑不够，但不能一次都出不来）
    assert all(n >= len(SEEDS) // 4 for n in produced.values()), produced


def test_the_same_seed_always_gives_the_same_problem():
    for model in REGISTRY.values():
        assert model.draft(7) == model.draft(7)
        assert render(model, 7, model.kinds[0]) == render(model, 7, model.kinds[0])


def test_different_seeds_give_different_problems():
    for model in REGISTRY.values():
        kind = model.kinds[0]
        problems = {
            (c.stem, c.options)
            for c in (render(model, seed, kind) for seed in range(40))
            if c is not None
        }
        assert len(problems) >= 10, model.id


def test_a_value_template_turned_into_a_choice_has_one_right_option_and_real_distractors():
    model = REGISTRY["m8a-triangle.polygon-concept/diagonals"]
    candidate = render(model, 3, "choice")
    n = candidate.draft.params["n"]
    options = dict(candidate.options)
    assert options[candidate.answer_value] == f"${n * (n - 3) // 2}$"
    # 三个干扰项都来自易错：只算一个顶点、忘了除以 2、把边也算进去
    wrong = {t.strip("$") for k, t in candidate.options if k != candidate.answer_value}
    assert wrong <= {str(n - 3), str(n * (n - 3)), str(n * (n - 1) // 2)}


def test_preview_writes_every_template_without_calling_a_model(tmp_path):
    out = tmp_path / "preview.jsonl"
    assert main(["preview", "--out", str(out), "--seeds", "3"]) == 0
    rows = [json.loads(line) for line in out.read_text("utf-8").splitlines()]
    assert {r["template"] for r in rows} == set(REGISTRY)
    assert all(r["stem"] and r["answer"]["value"] for r in rows)


def test_the_client_fixture_matches_the_templates(tmp_path):
    """客户端读这份文件检查公式能不能解析（apps/pad/test/features/practice/generated_items_render_test.dart）。
    改了模板就要重新生成：python -m aigateway.practice.generation preview --seeds 10 \\
    --out ../../apps/pad/test/fixtures/generated_items_preview.jsonl"""
    fixture = (
        Path(Settings(_env_file=None).content_dir).parents[1]
        / "test"
        / "fixtures"
        / "generated_items_preview.jsonl"
    )
    fresh = tmp_path / "preview.jsonl"
    main(["preview", "--out", str(fresh), "--seeds", "10"])
    assert fixture.read_text("utf-8") == fresh.read_text("utf-8"), (
        "模板改了，重新生成客户端的预览文件"
    )
