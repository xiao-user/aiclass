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
    # 按文件遍历，不用 pkgutil.walk_packages：tutor 这类目录没有 __init__.py（命名空间包），
    # walk_packages 会跳过它们——偏偏最该查的备课、教学决策技能就在里面
    root = Path(aigateway.__file__).parent
    found: dict[str, Skill] = {}
    for path in sorted(root.rglob("*.py")):
        if path.name == "__main__.py":
            continue
        parts = path.relative_to(root).with_suffix("").parts
        name = ".".join(("aigateway", *(p for p in parts if p != "__init__")))
        try:
            loaded = importlib.import_module(name)
        except Exception:  # 可选依赖（识题引擎等）装不上的模块，没有技能可查
            continue
        for value in vars(loaded).values():
            if isinstance(value, Skill):
                found[value.name] = value
    return list(found.values())


def test_the_scan_sees_the_skills_in_namespace_packages():
    names = {skill.name for skill in _all_skills()}
    assert {"tutor.plan", "tutor.decide", "tutor.judge", "tutor.hint", "practice.hint"} <= names


def test_skills_that_author_questions_declare_the_answer_mode_rules():
    # 输出结构里含 PlannedAnswer 的技能，就是能给学生出题、定作答方式的技能（备课、教学决策）。
    # 以后新增的 Agent / 技能照样会被扫到：忘了声明，这里就红
    authors = [
        skill
        for skill in _all_skills()
        if skill.output is not None
        and PlannedAnswer.__name__ in json.dumps(skill.output.model_json_schema())
    ]
    assert {s.name for s in authors} >= {"tutor.plan", "tutor.decide"}
    for skill in authors:
        assert ANSWER_MODE_RULES in skill.system_prompt(), skill.name
        # 和通用规则并列下发，不是替换它
        assert LEARNING_RULES in skill.system_prompt(), skill.name


def test_skills_that_do_not_ask_questions_are_not_loaded_with_the_rules():
    # 判题、提示、收尾、审核不出题：不白白加长提示词
    for skill in _all_skills():
        if skill in (PLAN_SKILL, TEACHING_SKILL):
            continue
        if skill.output is not None and PlannedAnswer.__name__ in json.dumps(
            skill.output.model_json_schema()
        ):
            continue
        assert ANSWER_MODE_RULES not in skill.system_prompt(), skill.name


def test_the_answer_kind_field_steers_towards_choices():
    # 输出结构的字段说明会连同结构一起发给模型：choice 首选，text 只在必须时才用
    description = PlannedAnswer.model_json_schema()["properties"]["kind"]["description"]
    assert description.index("choice") < description.index("number") < description.index("text")
    assert "首选" in description


def test_the_decision_skill_carries_the_question_rules_because_nobody_reviews_after_it():
    # 出题的质量要求在生成侧：新问题直接发给学生，没有独立审核，规则必须随决策技能一起下发
    prompt = TEACHING_SKILL.system_prompt()
    assert QUESTION_RULES in prompt and "没有人在你之后审核" in prompt
    assert ANSWER_MODE_RULES in prompt and LEARNING_RULES in prompt
    # 出题规则只给会出新问题的技能：备课有自己的一套（答案唯一、核验过的逐步脚本），判题、提示、收尾不出题
    carriers = [s.name for s in _all_skills() if QUESTION_RULES in s.system_prompt()]
    assert carriers == ["tutor.decide"]


def _description(model, field: str) -> str:
    return model.model_json_schema()["properties"][field]["description"]


def test_the_model_is_told_where_the_options_go_at_the_point_it_writes_them():
    # 同类题的卡片上选项出现过两遍：题干里连着写了 A. B. C. D.，answer.choices 里又写了一遍。
    # 根因是选项有两个出口（自由文字的题干、结构化的 choices）而没说走哪个，备课提示词里的原题
    # 又是“题干 + 选项”连成一块的样子。改法在生成侧：在模型写这些字段的地方说清楚，不是写完再去重
    assert "不含选项" in _description(PlannedVariant, "stem")
    assert "只在这里写一次" in _description(PlannedVariant, "options")
    assert "只在这里写一次" in _description(PlannedAnswer, "choices")
    # 同类题的答案里没有 choices：选项只有 options 这一个来源，模型没有第二个地方可写
    assert "choices" not in PlannedVariantAnswer.model_fields
    assert "不写选项" in _description(PlannedStep, "question")
    # 题干里已经写了选项时，模型把 choices 当成“给答题模块对号的标签”，text 只填字母（实测 9 个选择题变式里 7 个）
    assert "不是字母" in _description(PlannedChoice, "text")
    # 同类题的选项是纯内容（没有字母可写）：选项的 key 由程序按顺序编
    assert "不带 A. B. 字母" in _description(PlannedVariant, "options")
    assert "选项只写一次" in ANSWER_MODE_RULES
    # 备课提示词里说到变式的那一条，也把形状说清楚（模型写同类题时最先看的地方）
    assert "variant.stem 只写题干、不含选项" in PLAN_SKILL.system_prompt()
    assert "variant.options" in PLAN_SKILL.system_prompt()


def test_the_option_rule_reaches_the_model_with_the_structure_it_fills():
    problem = Problem(
        id="p",
        stem="下列说法正确的是（　）",
        options=[ProblemOption(key="a", text="$1$"), ProblemOption(key="b", text="$2$")],
    )
    system = _structured_messages(PLAN_SKILL, PlanInput(problem, "grade7", ""))[0].content
    # 字段说明随 JSON Schema 一起放进系统指令，规则随技能一起下发
    assert "不含选项" in system and "只在这里写一次" in system and "选项只写一次" in system
    # 教学决策现出的新问题用同一个 PlannedStep：同样的字段说明和规则
    decision_schema = json.dumps(TEACHING_SKILL.output.model_json_schema(), ensure_ascii=False)
    assert "只在这里写一次" in decision_schema and "不写选项" in decision_schema
    assert "选项只写一次" in TEACHING_SKILL.system_prompt()


def test_the_variant_fields_are_written_in_an_order_that_keeps_options_out_of_the_stem():
    # 字段的顺序就是模型写出来的顺序（真实模型实测）：先定答案的类型，再写选项，最后写题干。
    # 先写 stem，它就把整道题（含选项）一口气写完；选项放在最前面，14 道填空 / 解答题的同类题里
    # 有 8 个被带成了选择题（原来一个也没有）
    fields = list(PlannedVariant.model_json_schema()["properties"])
    assert fields.index("answer") < fields.index("options") < fields.index("stem")
