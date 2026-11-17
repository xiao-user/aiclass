"""备课：模型为一道题写“教研分析”，程序把它变成讲题用的检查点（docs/tech/learning-agent-runtime.md 5.1）。

输出的字段顺序就是模型写的顺序：先把题做对（答案），再想学生会怎么错（误解库），最后设计怎么带（检查点）。
原题的最终核对不由模型写：程序按核验过的答案生成（选择题就是题目自己的选项，数值答案是数字输入），
所以它不会变成文字题、不会自带答案，也和题目卡上的选项逐字一致。
"""

from __future__ import annotations

import hashlib
import json
import logging
import math
import re
from collections.abc import Mapping
from dataclasses import dataclass, replace
from typing import Literal

from pydantic import BaseModel, ConfigDict, Field, field_validator, model_validator

from ..education.guards import AnswerLeakGuard, GuardContext, ProtectedAnswer
from ..education.policy import ANSWER_MODE_RULES, LEARNING_RULES, student_content
from ..harness.models.base import ChatMessage, Tier
from ..harness.skill import Skill
from ..harness.tools.mathtools import MathError, equivalent, evaluate
from ..protocol.base import AwaitingKind, ErrorCause, FeedbackTone, ProblemType, TutorPhase
from ..protocol.problem import Problem, ProblemOption
from ..protocol.tutor import (
    AwaitingInput,
    ChoiceInput,
    InputChoice,
    NumberInput,
    StudentInput,
    TextInput,
    TutorContext,
)
from .answers import (
    AnswerSpec,
    ChoiceAnswer,
    ExpressionAnswer,
    NumberAnswer,
    TextAnswer,
    parse_student_number,
)
from .assessment import AnswerAssessment, assess_calculation
from .prompts import figure_note, problem_text, subject_name, subject_note
from .script import (
    Misconception,
    ScriptMistake,
    ScriptStep,
    ScriptSummary,
    ScriptVariant,
    TutorScript,
    checkpoint_fingerprint,
    feedback_block,
    text_of,
)
from .solution_check import solution_problem

log = logging.getLogger(__name__)

# ---------------------------------------------------------------- 模型的输出结构


class _ModelOutput(BaseModel):
    # 模型常把该写成字符串的数写成 JSON 数字（"value": 6）：照收，免得为这个重写一遍（多等 15～25 秒）
    model_config = ConfigDict(coerce_numbers_to_str=True)


class PlannedChoice(_ModelOutput):
    key: str = Field(description="小写字母 a、b、c……")
    text: str = Field(description="选项的完整内容，学生要看到、要点选的就是它；不是字母")


class PlannedAnswer(_ModelOutput):
    kind: Literal["number", "choice", "expression", "text"] = Field(
        description="choice：从选项里选（首选，能列成选项就用它）；number：一个数；"
        "expression：必须写式子或方程时；text：必须用自己的话说明时才用（尽量少用）"
    )
    value: str = Field(
        description="number 填数值（可以是分数 24/5）；choice 填正确选项的 key；"
        "expression 填式子；text 填必须出现的关键词，用 | 分隔"
    )
    unit: str | None = Field(default=None, description="数值的单位，例如 元")
    choices: list[PlannedChoice] = Field(
        default_factory=list,
        description="choice 时的选项。选项只在这里写一次：问题的文字里不再写 A. B. C. D.，"
        "界面会把它们做成可点的选项",
    )

    @model_validator(mode="after")
    def _judgeable(self) -> PlannedAnswer:
        # 模型常把带字母的答案（22-x、n）标成 number：其实是式子，按式子判，不用为这个重写一遍
        if self.kind == "number" and _is_expression(self.value):
            self.kind = "expression"
        # 程序要能判对错（数值算得出来、正确选项在选项里）；不能判时 Harness 带着错误让模型改一次
        _accept(self)
        return self


class PlannedMistake(_ModelOutput):
    answer: str = Field(description="一个常见的错答（与 value 同样的写法）")
    feedback: str = Field(description="学生答出它时看到的一句话：指出错在哪里，但不给出正确结果")
    misconception: str | None = Field(default=None, description="对应的误解编号（m1、m2……）")


class PlannedStep(_ModelOutput):
    phase: Literal["strategy", "solve"] = Field(
        description="strategy：方法 / 概念上的一问；solve：推理或计算中的一步"
    )
    question: str = Field(
        description="问学生的问题，只问一件事；不能包含这一步的答案，也不写选项（选项在 answer.choices）"
    )
    answer: PlannedAnswer
    hints: list[str] = Field(
        min_length=2,
        max_length=4,
        description="从浅到深的提示，每一条就是一句话（字符串，不写成对象，不加级别标签）："
        "第 1 条指方向，第 2 条点出关键一步，第 3 条写一半过程，第 4 条是这一步的完整解答",
    )
    mistakes: list[PlannedMistake] = Field(default_factory=list, max_length=3)
    on_correct: str = Field(description="答对后的一句话，可以点出这一步的要点")

    @field_validator("mistakes", mode="before")
    @classmethod
    def _first_mistakes(cls, value: object) -> object:
        # 常见错答写多了：留前几条，不为这个重写一遍
        return _first(value, 3)


class FinalAnswer(_ModelOutput):
    kind: Literal["choice", "number", "expression", "text"] = Field(
        description="choice：选择题，value 写正确选项的字母；number：一个数；expression：式子或方程；"
        "text：只能用文字说明（证明、说理）时才用"
    )
    value: str = Field(
        description="choice 写小写字母；number 写数值（可以是分数）；expression 写式子；"
        "text 写必须出现的关键词，用 | 分隔"
    )
    unit: str | None = Field(default=None, description="数值的单位，例如 元")


class PlannedMisconception(_ModelOutput):
    id: str = Field(description="m1、m2……")
    description: str = Field(
        description="一句话说清误解本身，例如“把‘绝对值最小’当成‘数最小’”；不要写“概念不清”这种空话"
    )
    cause: ErrorCause = Field(
        description="错因类别：misread 审题不清 / concept 概念不清 / method 方法不会 / "
        "calculation 计算失误 / careless 粗心"
    )
    signals: list[str] = Field(
        default_factory=list,
        max_length=4,
        description="表明这个误解的错答：选择题写选项字母，数值题写他会算出的那个错数",
    )
    feedback: str = Field(description="学生答出这个错答时看到的一句话：点出错在哪，不给正确答案")
    repair: str = Field(
        description="给老师的纠正办法：用什么对比、反例或小例子让他自己发现，不直接给学生看"
    )


_OPTION_KEYS = "abcdefgh"


class PlannedVariantAnswer(_ModelOutput):
    """同类题的答案。选项不在这里：选项属于题目，写在同类题的 options 里（和原题一样，题目 = 题干 + 选项），
    答题模块用的选项由程序从 options 编出来。"""

    kind: Literal["number", "choice", "expression", "text"] = Field(
        description="choice：从 options 里选；number：一个数；expression：必须写式子或方程时；"
        "text：必须用自己的话说明时才用（尽量少用）"
    )
    value: str = Field(
        description="number 填数值（可以是分数 24/5）；choice 填正确选项的字母（a、b、c……，按 options "
        "的顺序）；expression 填式子；text 填必须出现的关键词，用 | 分隔"
    )
    unit: str | None = Field(default=None, description="数值的单位，例如 元")


class PlannedVariant(_ModelOutput):
    """同类题：和原题一样的形状（题干 + 选项）。字段顺序就是模型写的顺序：先定答案的类型，再写选项，
    最后写题干——选项在题干之前，题干就不会把整道题（含选项）一口气写完；选项放在最前面则会把
    填数的同类题带成选择题（docs/tech/agent-harness.md「选项只写一次」）。"""

    answer: PlannedVariantAnswer
    options: list[str] = Field(
        default_factory=list,
        max_length=len(_OPTION_KEYS),
        description="选择题的选项，每项只写内容（不带 A. B. 字母），按顺序，程序依次编成 A、B、C、D。"
        "选项只在这里写一次；answer.kind 不是 choice 就留空",
    )
    stem: str = Field(
        description="同类题的题干：同一种方法，换数字或情境。不含选项（选项在 options 里，界面会排在题干"
        "下面）；选择题的题干里留答题括号（　　）"
    )
    question: str
    solution_steps: list[str] = Field(
        min_length=1,
        description="学生做错两次后展示的讲解步骤：整理好的做法，不写试错、不改口；最后一步的结论就是 answer",
    )

    @model_validator(mode="after")
    def _judgeable(self) -> PlannedVariant:
        self.planned_answer()
        return self

    def planned_answer(self) -> PlannedAnswer:
        """答题模块用的答案：选择题的选项由 options 按顺序编号而来。"""
        choices = (
            [PlannedChoice(key=_OPTION_KEYS[i], text=text) for i, text in enumerate(self.options)]
            if self.answer.kind == "choice"
            else []
        )
        return PlannedAnswer(
            kind=self.answer.kind, value=self.answer.value, unit=self.answer.unit, choices=choices
        )


class LessonPlan(_ModelOutput):
    final_answer: str = Field(description="最终答案的完整表述，例如：标价是 120 元")
    answers: list[FinalAnswer] = Field(
        min_length=1, max_length=8, description="每个小问一项，按小问顺序；只有一问就写一项"
    )
    figure_facts: str = Field(
        default="", max_length=300, description="带图的题：解题要用到的图中事实；没有图留空"
    )
    misconceptions: list[PlannedMisconception] = Field(default_factory=list, max_length=4)
    steps: list[PlannedStep] = Field(min_length=1, max_length=5)
    final_hints: list[str] = Field(
        min_length=2,
        max_length=4,
        description="原题最终核对的提示，每一条就是一句话（字符串）：前三条不能出现最终答案，"
        "第 4 条可以是完整的解题过程",
    )
    summary_title: str = Field(description="方法卡标题，例如：打折销售问题")
    method_points: list[str] = Field(min_length=1, max_length=4)
    knowledge_point_ids: list[str] = Field(default_factory=list)
    variant: PlannedVariant | None = None

    @field_validator("method_points", mode="before")
    @classmethod
    def _first_points(cls, value: object) -> object:
        # 方法要点写多了（实测写了 5 条）：留前 4 条，不为这个重写一遍
        return _first(value, 4)

    @field_validator("misconceptions", mode="before")
    @classmethod
    def _first_misconceptions(cls, value: object) -> object:
        return _first(value, 4)

    @model_validator(mode="after")
    def _checked(self) -> LessonPlan:
        if not self.final_answer.strip():
            raise ValueError("final_answer 不能为空")
        for answer in self.answers:
            _final_accept(answer)
        return self

    @property
    def likely_error_cause(self) -> ErrorCause | None:
        return self.misconceptions[0].cause if self.misconceptions else None


def _first(value: object, limit: int) -> object:
    return value[:limit] if isinstance(value, list) else value


# ---------------------------------------------------------------- 备课与独立解题技能


@dataclass(frozen=True)
class ReferenceInfo:
    """题库里的标准答案和解析：只给备课模型看，最终答案必须与它一致。"""

    answer: str  # 选择题是正确选项的 key，其他是数值或式子
    analysis: str | None = None


@dataclass(frozen=True)
class PlanInput:
    problem: Problem
    grade: str
    knowledge_catalog: str  # "id：名称" 每行一个
    reference: ReferenceInfo | None = None
    # 上一版备课被程序挑出的问题（例如正确选项不在选项里），请模型重新写时改掉
    feedback: str | None = None
    # 题目配图（data URL），随消息一起发给能看图的模型；题目有配图而这里是空的，说明图片没能提供
    figures: tuple[str, ...] = ()
    context: TutorContext | None = None


PLAN_INSTRUCTIONS = """\
你是一位初中教研老师，要为一道题写“教研分析”，交给一位 AI 老师一对一带学生时使用。
它不是给学生看的讲义，也不是固定流程：AI 老师会按学生的真实作答决定先问什么、跳过什么、怎么讲。按字段顺序写：
1. 先把题做对。final_answer 写完整结论；answers 每个小问一项，写成程序能判定的形式：选择题 kind=choice、value 写正确选项的字母；
   要算出一个数的 kind=number（单位写在 unit）；答案是式子或方程的 kind=expression；只有必须用文字说明（证明、说理）的才用 text。
   数值必须精确：这一步没有计算工具，每一步都自己仔细算、再验算一遍。题目后附了「参考解答」时，你的答案必须与它一致（解析只帮你弄清解法，不抄给学生）。
2. 带图的题，figure_facts 用一两句话写出解题要用到的图中事实（点的位置、角的度数、线段关系……）：之后带学生的老师看不到图，只能靠它。
3. misconceptions：这道题学生最可能有的 1～4 个具体误解。description 说清误解本身，cause 归类，signals 写出暴露这个误解的错答，
   feedback 是学生答出这个错答时看到的一句话（点出错在哪，不给正确答案），repair 写给老师的纠正办法（用什么对比、反例或小例子）。
   选择题的每个错误选项都要对应一条误解（几个选项可以对应同一条）。
4. steps：1～5 个教学检查点：解这道题路上真正关键的几问（概念辨析、关键的一步推理或计算），不要把解答拆成机械的小步。
   知其然，也知其所以然：关键的一步靠某个概念、性质或定理成立时，用一个检查点问它凭什么——用选项问依据，干扰项是学生真实的错误理由。
   最终核对由程序用原题生成，你不用写；也不要有换了说法的原题——答案就是原题答案的那一问（学生做到那一步，AI 老师会直接请他交原题答案）。
   每个检查点只问一件事，程序能判对错，作答方式遵守后面的「作答方式规则」；question 里不能出现这一步的答案，也不要先替学生写出
   别的检查点要他算的结果（例如先列出四个数的绝对值再问哪个最小）；hints 从浅到深，L1～L3 都不能出现原题的最终答案；
   mistakes 的 misconception 填误解编号。
5. final_hints：原题最终核对的提示阶梯，L1～L3 不能出现最终答案，L4 可以是完整的解题过程。
6. summary_title、method_points 写方法卡（这一类题怎么想、为什么这样想，不是这道题的答案，也不只列步骤）；knowledge_point_ids 只能从给出的目录里选。
7. variant 出一道同类题，针对最主要的那个误解：有这个误解的学生会做错，真懂了就能做对。答案最好是一个数。
   题干和选项分开写：variant.stem 只写题干、不含选项；选择题的选项只写在 variant.options 里（每项只写内容，程序编成 A、B、C、D），
   题干里留答题括号（　　）。
   同类题的 answer 写在讲解之前：动笔写 answer 前，先把这道同类题自己完整算一遍（选择题逐个选项核对），确定了再写；
   solution_steps 只写整理好的做法，不写试错、不改口（不出现“不对”“重新算”“等等”“请以……为准”），最后一步的结论就是 answer。
8. 这份分析给同年级、同教材的所有学生共用，不针对某一个学生：前置概念要不要先确认、步子迈多大，由 AI 老师按每个学生的学情现场决定。不编造教材知识点。"""


def _plan_messages(data: PlanInput) -> list[ChatMessage]:
    problem = data.problem
    reference = ""
    if data.reference is not None:
        # 题库里的参考解答是我们自己审过的内容，不是学生写的
        analysis = f"参考解析：{data.reference.analysis}\n" if data.reference.analysis else ""
        reference = (
            f"\n[参考解答开始]\n参考答案：{data.reference.answer}\n{analysis}[参考解答结束]\n"
        )
    parts = subquestion_count(problem)
    part_note = (
        f"\n本题有{parts}个小问，answers 必须恰好{parts}项，按小问顺序。\n" if parts > 1 else ""
    )
    return [
        ChatMessage.user_with_images(
            f"学科：{subject_name(problem)}（{subject_note(problem)}）\n年级：{data.grade}\n"
            f"教材：{(data.context or TutorContext()).textbook}\n"
            f"知识点目录：\n{data.knowledge_catalog}\n\n"
            + student_content("题目", problem_text(problem))
            + figure_note(problem, data.figures)
            + reference
            + part_note
            + (f"\n{data.feedback}\n" if data.feedback else ""),
            data.figures,
        )
    ]


PLAN_SKILL = Skill[PlanInput, LessonPlan](
    policies=(LEARNING_RULES, ANSWER_MODE_RULES),
    name="tutor.plan",
    tier=Tier.reasoning,
    instructions=PLAN_INSTRUCTIONS,
    build_messages=_plan_messages,
    output=LessonPlan,
    # 不挂工具（2026-10-18）：带工具时模型要先走一轮"要不要调工具"，首个正文从约 1 秒拖到 4 秒、
    # 总耗时 26～30 秒；不挂工具后同一道题 12～17 秒。最终答案仍由参考解答核对，题库题和现场题
    # 另有带工具的独立求解（SOLVE_SKILL）交叉确认；中间步骤的算式改为由模型自己算。
    tools=(),
    temperature=0.2,
    # 教研分析两三千个 token；会"思考"的模型还要先想一阵，留够余量
    max_tokens=8000,
    # 验算几轮 + 最后作答；JSON 偶尔有引号没转义之类的语法错误，最多让模型改两次
    max_steps=8,
    max_repairs=2,
)


class SolveResult(_ModelOutput):
    final_answer: str
    final_value: str | None = Field(
        default=None, description="最终答案的数值或式子；选择题填正确选项的 key（小写字母）"
    )
    final_values: list[str] | None = Field(
        default=None,
        min_length=2,
        max_length=8,
        description="有多个小问时，按小问顺序写各小问的数值或式子（不带编号和单位）；只有一问不填",
    )


SOLVE_SKILL = Skill[PlanInput, SolveResult](
    policies=(LEARNING_RULES,),
    name="problem.solve",
    tier=Tier.verify,
    instructions="独立解出这道初中题，给出最终答案。可以调用 calc、solve 工具验算。"
    "选择题的 final_value 填正确选项的 key（小写字母），其他题填数值或式子。"
    "多小问用 final_values 按小问顺序填写所有数值或式子，不带编号和单位；final_answer 写全所有小问的结论。",
    build_messages=_plan_messages,
    output=SolveResult,
    tools=("calc", "solve"),
    temperature=0.0,
    # 推理程度高时，思考也占用这个额度。带配图的几何题要先看图再想，4000 不够：
    # 60 道带配图的评测题里有 3 道思考用完了 4000 个 token、一个字的答案都没写出来
    max_tokens=8000,
    max_steps=6,
    # 模型偶尔不写 JSON、改写成一大段解题过程（带图的题更常见）：多让它改一次
    max_repairs=2,
)


# ---------------------------------------------------------------- 备课后独立核验教学检查点

# 教学检查点的答案键是备课模型写的（备课不挂计算工具）。备课交付以后，另起一次调用把每个检查点独立做一遍，
# 不给答案键；用判学生作答的同一套规则（answers.py）去和答案键比（docs/tech/ai-gateway.md 5.6）。
STEP_SOLVER_SOURCE = "independent_step_solver"
NO_CORRECT_OPTION = "none"

_STEP_FORMS = {
    "choice": "从选项里选一个，answer 填它的字母（小写）；没有一个选项正确就填 none",
    "number": "一个数，answer 填数值（可以是分数，不写单位）",
    "expression": "一个式子或方程，answer 照式子写",
}


@dataclass(frozen=True)
class StepSolveInput:
    """独立作答一个教学检查点：题目文字、图中事实和这一问；不给答案键、提示和常见错答，也不发配图。"""

    problem: Problem
    grade: str
    question: str  # 提问文字，不含选项
    kind: Literal["choice", "number", "expression"]
    choices: tuple[InputChoice, ...] = ()
    unit: str | None = None
    figure_facts: str = ""


class StepSolution(_ModelOutput):
    conclusion: str = Field(description="一句话写出这一问的结论")
    answer: str = Field(
        description="选择题填你认为正确的选项字母（小写），没有一个选项正确就填 none；"
        "要一个数的填数值（可以是分数，不写单位）；要式子的填式子或方程"
    )


def _step_messages(data: StepSolveInput) -> list[ChatMessage]:
    problem = data.problem
    if data.figure_facts:
        figure = f"\n图中事实（看着配图写的，你看不到图）：{data.figure_facts}\n"
    elif problem.figures:
        figure = "\n这道题配有图，你看不到：只用题目文字里写明的条件，不要编造图中的内容。\n"
    else:
        figure = ""
    choices = "\n".join(f"{c.key}. {c.text}" for c in data.choices)
    return [
        ChatMessage.user(
            f"学科：{subject_name(problem)}（{subject_note(problem)}）\n年级：{data.grade}\n"
            + student_content("题目", problem_text(problem))
            + figure
            + f"\n要你回答的一问：{data.question}"
            + (f"（单位：{data.unit}）" if data.unit else "")
            + (f"\n选项：\n{choices}" if choices else "")
            + f"\n作答形式：{_STEP_FORMS[data.kind]}\n"
        )
    ]


STEP_SOLVE_SKILL = Skill[StepSolveInput, StepSolution](
    policies=(LEARNING_RULES,),
    name="problem.solve_step",
    tier=Tier.verify,
    instructions="解一道初中题会经过几个关键的一问。下面给出题目和其中的一问（解题路上的一问）："
    "独立想清楚，只回答这一问，不回答整道题。可以调用 calc、solve 工具验算。"
    "这一问本身也可能出得有毛病：按题目条件判断，选项里没有正确的就照实填 none。",
    build_messages=_step_messages,
    output=StepSolution,
    tools=("calc", "solve"),
    temperature=0.0,
    # 推理程度高时思考也占这个额度（和 problem.solve 一样留够）
    max_tokens=8000,
    max_steps=4,
    max_repairs=1,
)


def checkable(step: ScriptStep) -> bool:
    """备课后要独立核验的检查点：备课写的、仍未核验、答案是选择 / 数值 / 式子。
    文字答案按关键词包含判：独立作答对上关键词不等于意思一致，对不上也不等于冲突，所以不核验。"""
    return (
        not step.final
        and not step.generated
        and step.assessment.status == "unverified"
        and isinstance(step.accept, ChoiceAnswer | NumberAnswer | ExpressionAnswer)
    )


def step_solve_input(
    step: ScriptStep, problem: Problem, grade: str, figure_facts: str = ""
) -> StepSolveInput:
    accept = step.accept
    kind: Literal["choice", "number", "expression"] = (
        "choice"
        if isinstance(accept, ChoiceAnswer)
        else "number"
        if isinstance(accept, NumberAnswer)
        else "expression"
    )
    return StepSolveInput(
        problem=problem,
        grade=grade,
        question=text_of(step.ask),
        kind=kind,
        choices=tuple(step.awaiting.choices) if kind == "choice" else (),
        unit=step.awaiting.unit,
        figure_facts=figure_facts,
    )


def step_solution_assessment(step: ScriptStep, answer: str) -> AnswerAssessment | None:
    """独立作答和这一问的答案键比，用判学生作答的同一套规则（answers.py）：一致 → verified；
    判得了但不一致 → conflict（选择题答 none 也算）；判不了（空的、不是选项、不是数）→ None，保持未核验。"""
    text = answer.strip()
    accept = step.accept
    student: StudentInput
    if isinstance(accept, ChoiceAnswer):
        key = text.strip("$").strip().lower().strip(".．、 ")
        if key == NO_CORRECT_OPTION:
            return AnswerAssessment(status="conflict", source=STEP_SOLVER_SOURCE)
        if key not in {c.key.lower() for c in step.awaiting.choices}:
            # 写的是选项的内容，不是字母
            key = next(
                (c.key.lower() for c in step.awaiting.choices if _bare(c.text) == _bare(text)), ""
            )
        if not key:
            return None
        student = ChoiceInput(key=key)
    elif isinstance(accept, NumberAnswer):
        student = NumberInput(value=text)
    elif isinstance(accept, ExpressionAnswer):
        student = TextInput(text=text)
    else:
        return None
    if not text or not accept.can_evaluate(student):
        return None
    return AnswerAssessment(
        status="verified" if accept.matches(student) else "conflict", source=STEP_SOLVER_SOURCE
    )


def _bare(text: str) -> str:
    return re.sub(r"[\s$]", "", text)


# ---------------------------------------------------------------- 教研分析 → 检查点


class PlanError(ValueError):
    pass


FINAL_ON_CORRECT = "对了！"


def subquestion_count(problem: Problem) -> int:
    # 选择题选项里带编号的陈述不是小问
    if problem.type == ProblemType.choice or problem.options:
        return 1
    markers = {int(n) for n in re.findall(r"[（(]\s*([1-8])\s*[)）](?=\s*[^+*/=])", problem.stem)}
    return len(markers) if len(markers) > 1 and markers == set(range(1, len(markers) + 1)) else 1


def is_choice_problem(problem: Problem) -> bool:
    return bool(problem.options) or problem.type == ProblemType.choice


def plan_to_script(
    plan: LessonPlan,
    problem: Problem,
    checked: Mapping[str, AnswerAssessment] | None = None,
) -> TutorScript:
    """把教研分析变成讲题用的检查点，同时做程序校验（数值能算、选项存在、最终核对由程序生成）。

    checked：备课后独立核验的结果（按 checkpoint_fingerprint）。只替换仍是 unverified 的检查点；
    核出冲突的和四则运算冲突一样不用。"""
    parts = subquestion_count(problem)
    if parts > 1 and len(plan.answers) != parts:
        raise PlanError(f"这道题有 {parts} 个小问，answers 要恰好 {parts} 项，按小问顺序")
    if is_choice_problem(problem):
        if len(plan.answers) != 1 or plan.answers[0].kind != "choice":
            raise PlanError("选择题的 answers 只写一项：kind=choice，value 是正确选项的字母")
    elif any(a.kind == "choice" for a in plan.answers):
        raise PlanError("这道题没有选项：answers 不能是 choice，写出数值、式子或文字")

    misconceptions: list[Misconception] = []
    for m in plan.misconceptions:
        if m.id not in {x.id for x in misconceptions}:
            misconceptions.append(Misconception(m.id, m.description, m.cause, m.repair))
    known = {m.id for m in misconceptions}
    finals = _final_steps(plan, problem)
    protected = _final_protection(plan, problem, finals)
    leaks = {leak.step for leak in find_leaks(plan, problem)}

    steps: list[ScriptStep] = []
    for i, planned in enumerate(plan.steps, start=1):
        step = checkpoint(
            f"p{len(steps) + 1}",
            planned,
            hints=_without_final_answer(planned.hints, protected, problem),
            known=known,
        )
        if checked and step.assessment.status == "unverified":
            found = checked.get(checkpoint_fingerprint(step))
            if found is not None:
                step = replace(step, assessment=found)
        if step.assessment.status == "conflict" or i in leaks or repeats_final(step, finals):
            # 底线：提问里写出了这一步（或最终）的答案，或者它就是换了说法的原题（答案就是原题答案）。
            # 这一问不用；Agent 还有别的检查点，也能现出小问题，做到这一步就直接请学生交原题答案
            log.warning("drop checkpoint %d of %s: %s", i, problem.id, planned.question[:80])
            continue
        steps.append(step)
    final_values = tuple(
        a.value for a in plan.answers if a.kind in ("number", "expression") and a.value.strip()
    )
    return TutorScript(
        steps=[*steps, *finals],
        summary=ScriptSummary(
            title=plan.summary_title,
            points=plan.method_points,
            final_answer=plan.final_answer,
            suggested_error_cause=plan.likely_error_cause,
            final_values=final_values,
        ),
        variant=_variant(plan, problem),
        misconceptions=misconceptions,
        figure_facts=plan.figure_facts.strip() if problem.figures else "",
        knowledge_point_ids=problem.knowledge_point_ids or plan.knowledge_point_ids,
    )


def checkpoint(
    step_id: str,
    planned: PlannedStep,
    *,
    hints: list[str] | None = None,
    known: set[str] | None = None,
) -> ScriptStep:
    """一个教学检查点（备课写的，或 Agent 现出的新小问题）。"""
    answer = planned.answer
    return ScriptStep(
        id=step_id,
        phase=TutorPhase(planned.phase),
        ask=[{"type": "question", "markdown": planned.question}],
        awaiting=_awaiting(answer),
        accept=_accept(answer),
        mistakes=_mistakes(answer, planned.mistakes, known or set()),
        on_correct=[feedback_block(planned.on_correct, FeedbackTone.positive)],
        hints=list(planned.hints if hints is None else hints),
        assessment=assess_calculation(planned.question, planned.answer),
    )


def _final_steps(plan: LessonPlan, problem: Problem) -> list[ScriptStep]:
    """原题最终核对：程序按核验过的答案生成，每个小问一个。"""
    hints = list(plan.final_hints)
    if is_choice_problem(problem):
        key = _option_key(plan.answers[0].value, problem.options)
        if key is None:
            raise PlanError(f"正确选项 {plan.answers[0].value} 不在题目的选项里")
        keys = {o.key.lower() for o in problem.options}
        mistakes = [
            ScriptMistake(ChoiceAnswer(frozenset({signal})), m.feedback, m.id)
            for m in plan.misconceptions
            for signal in dict.fromkeys(s.strip().lower() for s in m.signals)
            if signal in keys and signal != key
        ]
        return [
            ScriptStep(
                id="final",
                phase=TutorPhase.answer,
                ask=[{"type": "question", "markdown": "回到原题：选出正确的选项。"}],
                awaiting=AwaitingInput(
                    kind=AwaitingKind.choice,
                    choices=[InputChoice(key=o.key.lower(), text=o.text) for o in problem.options],
                ),
                accept=ChoiceAnswer(frozenset({key})),
                mistakes=_first_per_answer(mistakes),
                on_correct=[feedback_block(FINAL_ON_CORRECT, FeedbackTone.positive)],
                hints=hints,
            )
        ]
    single = len(plan.answers) == 1
    steps = []
    for index, answer in enumerate(plan.answers, start=1):
        planned = PlannedAnswer(kind=answer.kind, value=answer.value, unit=answer.unit)
        mistakes = (
            [
                ScriptMistake(spec, m.feedback, m.id)
                for m in plan.misconceptions
                for signal in m.signals
                if (spec := _signal_spec(planned, signal)) is not None
            ]
            if single
            else []
        )
        steps.append(
            ScriptStep(
                id="final" if single else f"final-{index}",
                phase=TutorPhase.answer,
                ask=[
                    {
                        "type": "question",
                        "markdown": "回到原题：请提交这道题的最终答案。"
                        if single
                        else f"回到原题：第（{index}）问的答案是什么？",
                    }
                ],
                awaiting=_awaiting(planned),
                accept=_accept(planned),
                mistakes=_first_per_answer(mistakes),
                on_correct=[feedback_block(FINAL_ON_CORRECT, FeedbackTone.positive)],
                hints=hints,
            )
        )
    return steps


def repeats_final(step: ScriptStep, finals: list[ScriptStep]) -> bool:
    """这一问的答案就是原题的最终答案：它是换了说法的原题，学生答对它就等于交了原题答案，
    之后的最终核对只是重复（最近一次真实会话里，学生在这样的两问之间来回答了两遍）。
    备课的检查点不用它，Agent 现出的新问题也不能是它。"""
    mine = _answer_values(step)
    return any(_same_value(a, b) for final in finals for a in mine for b in _answer_values(final))


def _answer_values(step: ScriptStep) -> list[str]:
    accept = step.accept
    if isinstance(accept, ChoiceAnswer):
        return [c.text for c in step.awaiting.choices if c.key.lower() in accept.keys]
    if isinstance(accept, NumberAnswer):
        return [repr(accept.value)]
    if isinstance(accept, ExpressionAnswer):
        return [accept.expression]
    return []


def _same_value(a: str, b: str) -> bool:
    x, y = parse_student_number(a), parse_student_number(b)
    if x is not None and y is not None:
        return math.isclose(x, y, rel_tol=1e-9, abs_tol=1e-9)
    if x is not None or y is not None:
        return False
    try:
        return equivalent(a, b)
    except MathError:
        return re.sub(r"[\s$]", "", a) == re.sub(r"[\s$]", "", b)


def _first_per_answer(mistakes: list[ScriptMistake]) -> list[ScriptMistake]:
    """同一个错答只留第一条（几条误解写了同一个错答时，先写的那条更主要）。"""
    seen: list[ScriptMistake] = []
    for mistake in mistakes:
        if all(
            json.dumps(_spec_key(m.match)) != json.dumps(_spec_key(mistake.match)) for m in seen
        ):
            seen.append(mistake)
    return seen


def _spec_key(spec: AnswerSpec) -> list:
    return [type(spec).__name__, *sorted(str(v) for v in vars(spec).values())]


def _signal_spec(answer: PlannedAnswer, signal: str) -> AnswerSpec | None:
    """把误解的错答写成判题条件；程序认不出的跳过（少一条针对性反馈，不影响讲题）。"""
    if not signal.strip() or signal.strip() == answer.value.strip():
        return None
    try:
        spec = _accept(answer.model_copy(update={"value": signal}))
    except PlanError:
        return None
    return spec if not isinstance(spec, TextAnswer) else None


def _final_protection(
    plan: LessonPlan, problem: Problem, finals: list[ScriptStep]
) -> list[ProtectedAnswer]:
    values: list[str] = [
        a.value for a in plan.answers if a.kind in ("number", "expression") and a.value.strip()
    ]
    for step in finals:
        values.extend(step.accept.protected_values())
    return [ProtectedAnswer("final", tuple(dict.fromkeys(values)))] if values else []


def _without_final_answer(
    hints: list[str], protected: list[ProtectedAnswer], problem: Problem
) -> list[str]:
    """教学检查点的 L1～L3 提示里不能出现原题最终答案（底线）：出现了就不用这一级。"""
    if not protected:
        return list(hints)
    guard = AnswerLeakGuard()
    context = GuardContext(protected=protected, public_text=problem.stem)
    return [
        hint
        for level, hint in enumerate(hints, start=1)
        if level > 3 or guard.check(hint, context).action == "allow"
    ]


def _option_key(value: str, options: list[ProblemOption]) -> str | None:
    text = value.strip().lower().strip(".．、 ")
    keys = {o.key.lower(): o for o in options}
    if text in keys:
        return text
    for option in options:
        if option.text.strip() == value.strip():
            return option.key.lower()
    return None


def _variant(plan: LessonPlan, problem: Problem) -> ScriptVariant | None:
    if plan.variant is None:
        return None
    v = plan.variant
    answer = v.planned_answer()
    identity = json.dumps([v.stem, answer.model_dump()], sort_keys=True, ensure_ascii=False)
    label = (
        next(
            (
                f"{c.key.upper()}. {c.text}"
                for c in answer.choices
                if c.key.lower() == answer.value.lower()
            ),
            answer.value,
        )
        if answer.kind == "choice"
        else answer.value
    )
    return ScriptVariant(
        problem=Problem(
            id=f"{problem.id}-variant-{hashlib.sha256(identity.encode()).hexdigest()[:12]}",
            subject=problem.subject,
            grade=problem.grade,
            type=ProblemType.choice if answer.kind == "choice" else ProblemType.solve,
            stem=v.stem,
            options=[ProblemOption(key=c.key, text=c.text) for c in answer.choices],
            knowledge_point_ids=problem.knowledge_point_ids or plan.knowledge_point_ids,
        ),
        step=ScriptStep(
            id="variant",
            phase=TutorPhase.variant,
            ask=[{"type": "question", "markdown": v.question}],
            awaiting=_awaiting(answer),
            accept=_accept(answer),
            on_correct=[feedback_block(FINAL_ON_CORRECT, FeedbackTone.positive)],
        ),
        solution=[{"type": "steps", "title": "讲解", "items": v.solution_steps}],
        final_answer=label,
    )


def variant_problem(plan: LessonPlan) -> str | None:
    """同类题的讲解有毛病（自我纠正、结论和 answer 对不上）就返回一句话，没有同类题或没毛病返回 None。

    同类题的答案没有像原题那样另有一次独立求解核对，讲解写歪了，学生看到的就是歪的（solution_check.py）。"""
    v = plan.variant
    if v is None:
        return None
    answer = v.planned_answer()  # 选择题的 value 一定是选项的字母（_accept 已经核对过）
    return solution_problem(answer.kind, answer.value, v.solution_steps)


def _mistakes(
    answer: PlannedAnswer, mistakes: list[PlannedMistake], known: set[str]
) -> list[ScriptMistake]:
    """常见错答。程序认不出的（例如写成了一句话）跳过：少一条针对性反馈，不影响讲题。"""
    result = []
    for m in mistakes:
        spec = _signal_spec(answer, m.answer)
        if spec is not None:
            result.append(
                ScriptMistake(
                    spec, m.feedback, m.misconception if m.misconception in known else None
                )
            )
    return result


def _accept(answer: PlannedAnswer) -> AnswerSpec:
    value = answer.value.strip()
    match answer.kind:
        case "number":
            decimal = parse_student_number(value)
            if decimal is None:
                raise PlanError(f"数值答案不是一个数：{value}")
            return NumberAnswer(decimal, tolerance=max(1e-6, abs(decimal) * 1e-4))
        case "choice":
            keys = {c.key.lower() for c in answer.choices}
            if value.lower() not in keys:
                raise PlanError(f"正确选项 {value} 不在选项中")
            return ChoiceAnswer(frozenset({value.lower()}))
        case "expression":
            return ExpressionAnswer(value)
        case _:
            words = tuple(w.strip() for w in value.split("|") if w.strip())
            if not words:
                raise PlanError("文字答案要写出必须出现的关键词")
            return TextAnswer(words)


def _final_accept(answer: FinalAnswer) -> None:
    """最终答案程序要能判：数值算得出来，选项是一个字母，文字有关键词。"""
    if answer.kind == "choice":
        if not re.fullmatch(r"[a-hA-H][.．、]?", answer.value.strip()):
            raise ValueError(f"选择题的答案写正确选项的字母，不是 {answer.value!r}")
        return
    _accept(PlannedAnswer(kind=answer.kind, value=answer.value, unit=answer.unit))


def _is_expression(value: str) -> bool:
    """带字母、算不出一个数的式子，例如 22-x、n^2。"""
    try:
        return evaluate(value.strip())[1] is None
    except MathError:
        return False


def _awaiting(answer: PlannedAnswer) -> AwaitingInput:
    match answer.kind:
        case "number":
            return AwaitingInput(kind=AwaitingKind.number, unit=answer.unit)
        case "choice":
            return AwaitingInput(
                kind=AwaitingKind.choice,
                choices=[InputChoice(key=c.key.lower(), text=c.text) for c in answer.choices],
            )
        case _:
            return AwaitingInput(kind=AwaitingKind.text)


# ---------------------------------------------------------------- 提问里有没有说漏答案

_NUMBER = re.compile(r"-?\d+(?:\.\d+)?")


def _numbers(text: str) -> set[str]:
    """文字里的数；只有一位的不算（"2"太容易和系数、个数混在一起，误报太多）。"""
    return {n for n in _NUMBER.findall(text) if len(re.sub(r"\D", "", n)) >= 2}


@dataclass(frozen=True)
class Leak:
    step: int  # 第几个检查点（从 1 起）
    numbers: tuple[str, ...]
    question: str


def find_leaks(plan: LessonPlan, problem: Problem) -> list[Leak]:
    """某个检查点的提问里，把学生还没算出来的数值答案说出来了：这一步的答案，或者最终答案。

    只看数值 / 式子类的答案，只算题面（题干和选项）里本来没有的数；前面检查点的答案后面可以用。
    偏保守：量的是"备课模型有没有把算出来的结果直接写进问题里"（实测会写进括号里的"提示"）。"""
    visible = _numbers(problem.stem + " " + " ".join(o.text for o in problem.options))
    final_secrets: set[str] = set()
    for answer in plan.answers:
        if answer.kind in ("number", "expression"):
            final_secrets |= _numbers(answer.value)
    final_secrets -= visible
    revealed: set[str] = set()
    leaks: list[Leak] = []
    for index, step in enumerate(plan.steps, start=1):
        answer = step.answer
        own = _numbers(answer.value) if answer.kind in ("number", "expression") else set()
        found = ((own | final_secrets) - visible - revealed) & _numbers(step.question)
        if found:
            leaks.append(Leak(index, tuple(sorted(found)), step.question))
        revealed |= own
    return leaks


def knowledge_catalog_text(points) -> str:
    return "\n".join(f"{p.id}：{p.name}" for p in points)
