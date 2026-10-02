"""讲题用到的技能（docs/tech/ai-gateway.md 4.3）：备课、独立解题、回应脚本外的输入。"""

from __future__ import annotations

import json
from dataclasses import dataclass
from typing import Literal

from pydantic import BaseModel, Field

from ..harness.guards import AnswerLeakGuard, KeywordModeration
from ..harness.models.base import ChatMessage, Tier
from ..harness.skill import Skill, student_content
from ..harness.tools.mathtools import MathError, evaluate
from ..protocol.base import AwaitingKind, ErrorCause, ProblemType, TutorPhase
from ..protocol.problem import Problem
from ..protocol.tutor import AwaitingInput, InputChoice
from .answers import (
    AnswerSpec,
    ChoiceAnswer,
    ExpressionAnswer,
    NumberAnswer,
    TextAnswer,
)
from .script import ScriptMistake, ScriptStep, ScriptSummary, ScriptVariant, TutorScript

# ---------------------------------------------------------------- 备课：生成讲题脚本


class PlannedChoice(BaseModel):
    key: str = Field(description="小写字母 a、b、c……")
    text: str


class PlannedAnswer(BaseModel):
    kind: Literal["number", "choice", "expression", "text"] = Field(
        description="number：一个数；choice：选择；expression：式子或方程；text：一句话（尽量少用）"
    )
    value: str = Field(
        description="number 填数值（可以是分数 24/5）；choice 填正确选项的 key；"
        "expression 填式子；text 填必须出现的关键词，用 | 分隔"
    )
    unit: str | None = Field(default=None, description="数值的单位，例如 元")
    choices: list[PlannedChoice] = Field(default_factory=list, description="choice 时的选项")


class PlannedMistake(BaseModel):
    answer: str = Field(description="一个常见的错误答案（与 value 同样的写法）")
    feedback: str = Field(description="针对这个错误的反馈：指出错在哪里，但不给出正确结果")


class PlannedStep(BaseModel):
    phase: Literal["strategy", "solve", "answer"]
    question: str = Field(description="问学生的问题，不能包含这一步的答案")
    answer: PlannedAnswer
    hints: list[str] = Field(
        min_length=2,
        max_length=4,
        description="从浅到深的提示：L1 方向、L2 关键一步、L3 一半过程、L4 这一步的完整解答",
    )
    mistakes: list[PlannedMistake] = Field(default_factory=list, max_length=3)
    on_correct: str = Field(description="答对后的一句话反馈，可以点出这一步的要点")


class PlannedVariant(BaseModel):
    stem: str = Field(description="同类题的题干：同一种方法，换数字或情境")
    question: str
    answer: PlannedAnswer
    solution_steps: list[str] = Field(min_length=1, description="学生做错两次后展示的讲解步骤")


class LessonPlan(BaseModel):
    steps: list[PlannedStep] = Field(min_length=1, max_length=6)
    final_answer: str = Field(description="最终答案的完整表述，例如：标价是 120 元")
    final_value: str | None = Field(
        default=None, description="最终答案的数值或式子，用于程序验算，例如 120"
    )
    summary_title: str = Field(description="方法卡标题，例如：打折销售问题")
    method_points: list[str] = Field(min_length=1, max_length=4)
    likely_error_cause: ErrorCause | None = None
    knowledge_point_ids: list[str] = Field(default_factory=list)
    variant: PlannedVariant | None = None


@dataclass(frozen=True)
class PlanInput:
    problem: Problem
    grade: str
    knowledge_catalog: str  # "id：名称" 每行一个


PLAN_INSTRUCTIONS = """\
你是初中数学教研老师，为一道题设计"一步步引导学生自己做出来"的讲题脚本。
要求：
1. 第一步"读懂题意"已经由系统完成，你从"找思路"开始设计 2～5 步，最后一步（phase=answer）问最终答案。
2. 每一步只问一件事；能用选择题（choice）或填一个数（number）的，就不要用 text。
3. question 里不能出现这一步的答案；hints 从浅到深，最后一级可以给出这一步的完整解答。
4. 数值答案必须精确。不确定时调用 calc 或 solve 工具验算。
5. mistakes 写学生最常见的错误答案（例如用错了基准量），feedback 指出错在哪里但不给正确结果。
6. variant 出一道同类题：同一种方法，换数字或情境，答案最好是一个数。
7. knowledge_point_ids 只能从给出的知识点目录中选。"""


def _plan_messages(data: PlanInput) -> list[ChatMessage]:
    problem = data.problem
    options = "\n".join(f"{o.key.upper()}. {o.text}" for o in problem.options)
    return [
        ChatMessage.user(
            f"年级：{data.grade}\n"
            f"知识点目录：\n{data.knowledge_catalog}\n\n"
            + student_content("题目", problem.stem + (f"\n{options}" if options else ""))
        )
    ]


PLAN_SKILL = Skill[PlanInput, LessonPlan](
    name="tutor.plan",
    tier=Tier.reasoning,
    instructions=PLAN_INSTRUCTIONS,
    build_messages=_plan_messages,
    output=LessonPlan,
    tools=("calc", "solve"),
    temperature=0.2,
    # 讲题脚本本身两三千个 token；会"思考"的模型还要先想一阵，留够余量
    max_tokens=8000,
    max_steps=6,
)


class SolveResult(BaseModel):
    final_answer: str
    final_value: str | None = Field(default=None, description="最终答案的数值或式子")


SOLVE_SKILL = Skill[PlanInput, SolveResult](
    name="problem.solve",
    tier=Tier.reasoning,
    instructions="独立解出这道初中数学题，给出最终答案。可以调用 calc、solve 工具验算。",
    build_messages=_plan_messages,
    output=SolveResult,
    tools=("calc", "solve"),
    temperature=0.0,
    max_tokens=2000,
    max_steps=6,
)


class PlanError(ValueError):
    pass


def plan_to_script(plan: LessonPlan, problem: Problem) -> TutorScript:
    """把模型的备课结果转成讲题脚本，同时做程序校验（数值能算、选项存在）。"""
    steps = [
        _step(
            f"p{i + 1}",
            TutorPhase(s.phase),
            s.question,
            s.answer,
            s.hints,
            s.mistakes,
            s.on_correct,
        )
        for i, s in enumerate(plan.steps)
    ]
    variant = None
    if plan.variant is not None:
        v = plan.variant
        variant = ScriptVariant(
            problem=Problem(
                id=f"{problem.id}-variant",
                subject=problem.subject,
                grade=problem.grade,
                type=ProblemType.choice if v.answer.kind == "choice" else ProblemType.solve,
                stem=v.stem,
                knowledge_point_ids=problem.knowledge_point_ids,
            ),
            step=_step("variant", TutorPhase.variant, v.question, v.answer, [], [], "对了！"),
            solution=[{"type": "steps", "title": "讲解", "items": v.solution_steps}],
        )
    return TutorScript(
        intro=[],
        steps=steps,
        summary=ScriptSummary(
            title=plan.summary_title,
            points=plan.method_points,
            final_answer=plan.final_answer,
            suggested_error_cause=plan.likely_error_cause,
        ),
        variant=variant,
    )


def _step(
    step_id: str,
    phase: TutorPhase,
    question: str,
    answer: PlannedAnswer,
    hints: list[str],
    mistakes: list[PlannedMistake],
    on_correct: str,
) -> ScriptStep:
    accept = _accept(answer)
    return ScriptStep(
        id=step_id,
        phase=phase,
        ask=[{"type": "question", "markdown": question}],
        awaiting=_awaiting(answer),
        accept=accept,
        mistakes=[
            ScriptMistake(_accept(answer.model_copy(update={"value": m.answer})), m.feedback)
            for m in mistakes
            if m.answer.strip() and m.answer.strip() != answer.value.strip()
        ],
        on_correct=[{"type": "feedback", "tone": "positive", "markdown": on_correct}],
        hints=list(hints),
    )


def _accept(answer: PlannedAnswer) -> AnswerSpec:
    value = answer.value.strip()
    match answer.kind:
        case "number":
            try:
                _, decimal = evaluate(value)
            except MathError as error:
                raise PlanError(f"数值答案无法计算：{value}") from error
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
            return TextAnswer(tuple(w.strip() for w in value.split("|") if w.strip()))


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


# ---------------------------------------------------------------- 回应脚本外的输入


@dataclass(frozen=True)
class RespondInput:
    situation: Literal["cannot_evaluate", "rephrase"]
    problem_stem: str
    step_question: str
    step_hints: tuple[str, ...]
    awaiting: AwaitingInput
    student_text: str


RESPOND_INSTRUCTIONS = """\
你是耐心的初中数学老师，正在一步步引导学生自己解题。你绝对不能说出答案：这一步的结果和最终答案都不行。
根据情况回应：
- cannot_evaluate：学生在这一步说了一句话（可能是提问、困惑或无关的话）。先用一两句话回应他；
  如果他问概念，就解释概念但不要算出结果；然后把他引回这一步的问题。
- rephrase：学生没听懂这一步。换一种更容易懂的说法重新问，可以举生活中的例子，但不能给出结果。
只用下面的标签输出 1～3 个块，不要输出其他内容：
<block type="text">讲解</block>
<block type="question">问题</block>
<block type="feedback" tone="neutral">反馈</block>"""


def _respond_messages(data: RespondInput) -> list[ChatMessage]:
    expect = {
        AwaitingKind.number: f"一个数{f'（单位：{data.awaiting.unit}）' if data.awaiting.unit else ''}",
        AwaitingKind.choice: "从选项中选一个："
        + "；".join(f"{c.key.upper()}. {c.text}" for c in data.awaiting.choices),
        AwaitingKind.text: "一句话",
    }.get(data.awaiting.kind, "一句话")
    hints = "\n".join(f"L{i + 1}：{h}" for i, h in enumerate(data.step_hints)) or "（无）"
    return [
        ChatMessage.user(
            f"情况：{data.situation}\n"
            f"题目：{data.problem_stem}\n"
            f"当前这一步的问题：{data.step_question}\n"
            f"这一步期望学生回答：{expect}\n"
            f"这一步的提示（从浅到深，不要超过 L1 的程度）：\n{hints}\n\n"
            + student_content("学生说", data.student_text)
        )
    ]


RESPOND_SKILL = Skill[RespondInput, BaseModel](
    name="tutor.respond",
    tier=Tier.light,
    instructions=RESPOND_INSTRUCTIONS,
    build_messages=_respond_messages,
    guards=(KeywordModeration(), AnswerLeakGuard()),
    temperature=0.5,
    max_tokens=600,
)


def knowledge_catalog_text(points) -> str:
    return "\n".join(f"{p.id}：{p.name}" for p in points)


def plan_debug(plan: LessonPlan) -> str:
    return json.dumps(plan.model_dump(), ensure_ascii=False)[:2000]
