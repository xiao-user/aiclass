"""作答方式规则（docs/product/features/tutor.md「作答方式」）：会向学生提问的技能必须声明它。"""

import importlib
import json
from pathlib import Path

import aigateway
from aigateway.education.policy import ANSWER_MODE_RULES, LEARNING_RULES, QUESTION_RULES
from aigateway.harness import Skill
from aigateway.harness.runtime import _structured_messages
from aigateway.protocol.problem import Problem, ProblemOption
from aigateway.tutor.authoring import (
    PLAN_SKILL,
    PlanInput,
    PlannedAnswer,
    PlannedChoice,
    PlannedStep,
    PlannedVariant,
    PlannedVariantAnswer,
)
from aigateway.tutor.turn import DECIDE_SKILL as TEACHING_SKILL


def _all_skills() -> list[Skill]:
    root = Path(aigateway.__file__).parent
    found: dict[str, Skill] = {}
    for path in sorted(root.rglob("*.py")):
        if path.name == "__main__.py":
            continue
        parts = path.relative_to(root).with_suffix("").parts
        name = ".".join(("aigateway", *(p for p in parts if p != "__init__")))
        loaded = importlib.import_module(name)
        for value in vars(loaded).values():
            if isinstance(value, Skill):
                found[value.name] = value
    return list(found.values())


def test_the_scan_sees_the_skills_in_namespace_packages():
    names = {skill.name for skill in _all_skills()}
    assert {"tutor.plan", "tutor.decide", "tutor.judge", "tutor.hint", "practice.hint"} <= names


def test_skills_that_author_questions_declare_the_answer_mode_rules():
    authors = [
        skill
        for skill in _all_skills()
        if skill.output is not None
        and PlannedAnswer.__name__ in json.dumps(skill.output.model_json_schema())
    ]
    assert {s.name for s in authors} >= {"tutor.plan", "tutor.decide"}
    for skill in authors:
        assert ANSWER_MODE_RULES in skill.system_prompt(), skill.name
        assert LEARNING_RULES in skill.system_prompt(), skill.name


def test_skills_that_do_not_ask_questions_are_not_loaded_with_the_rules():
    for skill in _all_skills():
        if skill in (PLAN_SKILL, TEACHING_SKILL):
            continue
        if skill.output is not None and PlannedAnswer.__name__ in json.dumps(
            skill.output.model_json_schema()
        ):
            continue
        assert ANSWER_MODE_RULES not in skill.system_prompt(), skill.name


def test_the_answer_kind_field_steers_towards_choices():
    description = PlannedAnswer.model_json_schema()["properties"]["kind"]["description"]
    assert description.index("choice") < description.index("number") < description.index("text")
    assert "首选" in description


def test_the_decision_skill_carries_the_question_rules_because_nobody_reviews_after_it():
    prompt = TEACHING_SKILL.system_prompt()
    assert QUESTION_RULES in prompt and "没有人在你之后审核" in prompt
    assert ANSWER_MODE_RULES in prompt and LEARNING_RULES in prompt
    carriers = [s.name for s in _all_skills() if QUESTION_RULES in s.system_prompt()]
    assert carriers == ["tutor.decide"]


def _description(model, field: str) -> str:
    return model.model_json_schema()["properties"][field]["description"]


def test_the_model_is_told_where_the_options_go_at_the_point_it_writes_them():
    assert "不含选项" in _description(PlannedVariant, "stem")
    assert "只在这里写一次" in _description(PlannedVariant, "options")
    assert "只在这里写一次" in _description(PlannedAnswer, "choices")
    assert "choices" not in PlannedVariantAnswer.model_fields
    assert "不写选项" in _description(PlannedStep, "question")
    assert "不是字母" in _description(PlannedChoice, "text")
    assert "不带 A. B. 字母" in _description(PlannedVariant, "options")
    assert "选项只写一次" in ANSWER_MODE_RULES
    assert "variant.stem 只写题干、不含选项" in PLAN_SKILL.system_prompt()
    assert "variant.options" in PLAN_SKILL.system_prompt()


def test_the_option_rule_reaches_the_model_with_the_structure_it_fills():
    problem = Problem(
        id="p",
        stem="下列说法正确的是（　）",
        options=[ProblemOption(key="a", text="$1$"), ProblemOption(key="b", text="$2$")],
    )
    system = _structured_messages(PLAN_SKILL, PlanInput(problem, "grade7", ""))[0].content
    assert "不含选项" in system and "只在这里写一次" in system and "选项只写一次" in system
    decision_schema = json.dumps(TEACHING_SKILL.output.model_json_schema(), ensure_ascii=False)
    assert "只在这里写一次" in decision_schema and "不写选项" in decision_schema
    assert "选项只写一次" in TEACHING_SKILL.system_prompt()


def test_the_variant_fields_are_written_in_an_order_that_keeps_options_out_of_the_stem():
    fields = list(PlannedVariant.model_json_schema()["properties"])
    assert fields.index("answer") < fields.index("options") < fields.index("stem")
