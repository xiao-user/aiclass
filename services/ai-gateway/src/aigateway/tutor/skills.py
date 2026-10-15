"""讲题用到的技能（docs/tech/ai-gateway.md 4.3）：备课、独立解题、回应脚本外的输入。"""

from __future__ import annotations

import hashlib
import json
import re
from dataclasses import dataclass
from typing import Literal

from pydantic import BaseModel, ConfigDict, Field, field_validator, model_validator

from ..education.guards import AnswerLeakGuard, GuardContext, KeywordModeration, ProtectedAnswer
from ..education.policy import LEARNING_RULES, student_content
from ..harness.models.base import ChatMessage, Tier
from ..harness.skill import Skill
from ..harness.tools.mathtools import MathError, evaluate
from ..protocol.base import AwaitingKind, ErrorCause, ProblemType, TutorPhase
from ..protocol.problem import Problem, ProblemOption
from ..protocol.tutor import AwaitingInput, ConversationMessage, InputChoice, TutorContext
from .answers import (
    AnswerSpec,
    ChoiceAnswer,
    ExpressionAnswer,
    NumberAnswer,
    TextAnswer,
    parse_student_number,
)
from .context import conversation_text, teaching_background
from .script import ScriptMistake, ScriptStep, ScriptSummary, ScriptVariant, TutorScript

# ---------------------------------------------------------------- 备课：生成讲题脚本


class _ModelOutput(BaseModel):
    # 模型常把该写成字符串的数写成 JSON 数字（"value": 6）：照收，免得为这个重写一遍（多等 15～25 秒）
    model_config = ConfigDict(coerce_numbers_to_str=True)


class PlannedChoice(_ModelOutput):
    key: str = Field(description="小写字母 a、b、c……")
    text: str


class PlannedAnswer(_ModelOutput):
    kind: Literal["number", "choice", "expression", "text"] = Field(
        description="number：一个数；choice：选择；expression：式子或方程；text：一句话（尽量少用）"
    )
    value: str = Field(
        description="number 填数值（可以是分数 24/5）；choice 填正确选项的 key；"
        "expression 填式子；text 填必须出现的关键词，用 | 分隔"
    )
    unit: str | None = Field(default=None, description="数值的单位，例如 元")
    choices: list[PlannedChoice] = Field(default_factory=list, description="choice 时的选项")

    @model_validator(mode="after")
    def _judgeable(self) -> PlannedAnswer:
        # 模型常把带字母的答案（22-x、n）标成 number：其实是式子，按式子判，不用为这个重写一遍
        if self.kind == "number" and _is_expression(self.value):
            self.kind = "expression"
        # 程序要能判对错（数值算得出来、正确选项在选项里）；不能判时 Harness 带着错误让模型改一次
        _accept(self)
        return self


class PlannedMistake(_ModelOutput):
    answer: str = Field(description="一个常见的错误答案（与 value 同样的写法）")
    feedback: str = Field(description="针对这个错误的反馈：指出错在哪里，但不给出正确结果")


class PlannedStep(_ModelOutput):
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

    @field_validator("mistakes", mode="before")
    @classmethod
    def _first_mistakes(cls, value: object) -> object:
        # 常见错误写多了：留前几条，不为这个重写一遍
        return _first(value, 3)


class PlannedVariant(_ModelOutput):
    stem: str = Field(description="同类题的题干：同一种方法，换数字或情境")
    question: str
    answer: PlannedAnswer
    solution_steps: list[str] = Field(min_length=1, description="学生做错两次后展示的讲解步骤")


class LessonPlan(_ModelOutput):
    steps: list[PlannedStep] = Field(min_length=1, max_length=6)
    final_answer: str = Field(description="最终答案的完整表述，例如：标价是 120 元")
    final_value: str | None = Field(
        default=None,
        description="最终答案的数值或式子，用于程序验算，例如 120；选择题填正确选项的 key（小写字母）",
    )
    final_values: list[str] | None = Field(
        default=None,
        min_length=2,
        max_length=8,
        description="Multi-part original: all answers in subquestion order, without labels or units; single-part omit.",
    )
    summary_title: str = Field(description="方法卡标题，例如：打折销售问题")
    method_points: list[str] = Field(min_length=1, max_length=4)
    likely_error_cause: ErrorCause | None = None
    knowledge_point_ids: list[str] = Field(default_factory=list)
    variant: PlannedVariant | None = None

    @model_validator(mode="after")
    def _must_verify_final_answer(self) -> LessonPlan:
        if self.steps[-1].phase != "answer":
            raise ValueError("最后一步必须是 answer，由学生提交最终答案后才能完成")
        if not self.final_answer.strip():
            raise ValueError("final_answer 不能为空")
        return self

    @field_validator("method_points", mode="before")
    @classmethod
    def _first_points(cls, value: object) -> object:
        # 方法要点写多了（实测写了 5 条）：留前 4 条，不为这个重写一遍
        return _first(value, 4)


def _first(value: object, limit: int) -> object:
    return value[:limit] if isinstance(value, list) else value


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
    # 上一版备课被程序挑出的问题（例如提问里写出了答案），请模型重新设计时改掉
    feedback: str | None = None
    # 题目配图（data URL），随消息一起发给能看图的模型；题目有配图而这里是空的，说明图片没能提供
    figures: tuple[str, ...] = ()
    context: TutorContext | None = None


PLAN_INSTRUCTIONS = """\
你是初中数学教研老师，为一道题设计"一步步引导学生自己做出来"的讲题脚本。
要求：
1. 为当前题设计 2～5 个可独立使用的教学资源，phase 为 strategy/solve，最后一个（phase=answer）验证原题最终答案。
   不假设已经读题，也不强制从已知/未知开始；按该题真正需要的概念、推理与典型误解设计问题。
   这些是供教学 Agent 选择的资源，不是必须依次执行的课程。
2. 中间资源每一步只问一件事；能用选择题（choice）或填一个数（number）的，就不要用 text。
   原题有多个小问时，final_values按小问顺序写全所有核验值（不带编号和单位），final_answer完整写全部结论；最后一个资源用text让学生写出全部小问，不能只验证最后一问，也不能改成猜选项。
3. question 里不能出现这一步的答案；hints 从浅到深，最后一级可以给出这一步的完整解答。
4. 数值答案必须精确。不确定时调用 calc 或 solve 工具验算。
5. mistakes 写学生最常见的错误答案（例如用错了基准量），feedback 指出错在哪里但不给正确结果。
6. variant 出一道同类题：同一种方法，换数字或情境，答案最好是一个数。
7. knowledge_point_ids 只能从给出的知识点目录中选。
8. 选择题：最后一步 answer.kind=choice，value 是正确选项的 key（小写字母，选项见题目）；final_value 也填这个 key。
9. 如果题目后附有「参考解答」，你的最终答案必须与参考答案一致；解析只是帮你弄清解法，讲题脚本仍要设计成一步步引导学生，不能把解析直接抄给学生。
10. 结合教学背景调整路径：有客观证据的薄弱前置先设计简短确认，把容易卡的推导拆小；有基础的步骤可合并。仍遵守阶段和最后一步答案验证，不编造教材知识点或把无记录当成不会。"""


def _plan_messages(data: PlanInput) -> list[ChatMessage]:
    problem = data.problem
    options = "\n".join(f"{o.key.upper()}. {o.text}" for o in problem.options)
    reference = ""
    if data.reference is not None:
        # 题库里的参考解答是我们自己审过的内容，不是学生写的
        analysis = f"参考解析：{data.reference.analysis}\n" if data.reference.analysis else ""
        reference = (
            f"\n[参考解答开始]\n参考答案：{data.reference.answer}\n{analysis}[参考解答结束]\n"
        )
    parts = subquestion_count(problem)
    part_note = (
        f"\n本题有{parts}个小问，必须提供恰好{parts}项final_values，按小问顺序写全各项答案。\n"
        if parts > 1
        else ""
    )
    return [
        ChatMessage.user_with_images(
            f"年级：{data.grade}\n"
            f"知识点目录：\n{data.knowledge_catalog}\n\n"
            + student_content("题目", problem.stem + (f"\n{options}" if options else ""))
            + _figure_note(problem, data.figures)
            + teaching_background(data.context)
            + reference
            + part_note
            + (f"\n{data.feedback}\n" if data.feedback else ""),
            data.figures,
        )
    ]


def _figure_note(problem: Problem, attached: tuple[str, ...]) -> str:
    """题目带配图时说明图在哪、怎么用；图是题目的一部分，不是装饰。"""
    if not problem.figures:
        return ""
    if attached:
        return (
            f"\n这道题配有 {len(problem.figures)} 张图，已附在消息前面。图是题目的一部分：图中标出的点、线、"
            "角、数据都是已知条件。脚本里提到图时，用图上标的字母或位置，学生看到的是同一张图。\n"
        )
    return (
        "\n这道题配有图，但图片没能提供给你：只用题干文字里写明的条件，不要编造图中的内容；"
        "题干说不清的地方，用选择题或不依赖图的问法。\n"
    )


PLAN_SKILL = Skill[PlanInput, LessonPlan](
    policies=(LEARNING_RULES,),
    name="tutor.plan",
    tier=Tier.reasoning,
    instructions=PLAN_INSTRUCTIONS,
    build_messages=_plan_messages,
    output=LessonPlan,
    tools=("calc", "solve"),
    temperature=0.2,
    # 讲题脚本本身两三千个 token；会"思考"的模型还要先想一阵，留够余量
    max_tokens=8000,
    # 验算几轮 + 最后作答；输出的 JSON 偶尔有引号没转义之类的语法错误，最多让模型改两次
    # （106 道题评测里，改一次仍不合格的有 1～2%）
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
        description="Multi-part original: all answers in subquestion order, without labels or units; single-part omit.",
    )


SOLVE_SKILL = Skill[PlanInput, SolveResult](
    policies=(LEARNING_RULES,),
    name="problem.solve",
    tier=Tier.verify,
    instructions="独立解出这道初中数学题，给出最终答案。可以调用 calc、solve 工具验算。"
    "选择题的 final_value 填正确选项的 key（小写字母），其他题填数值或式子。"
    "多小问用final_values按小问顺序填写所有数值或式子，不带编号和单位；final_answer写全所有小问的结论。",
    build_messages=_plan_messages,
    output=SolveResult,
    tools=("calc", "solve"),
    temperature=0.0,
    # 推理程度高时，思考也占用这个额度（备课吃过亏），留够余量。带配图的几何题要先看图再想，4000 不够：
    # 60 道带配图的评测题里有 3 道思考用完了 4000 个 token、一个字的答案都没写出来
    max_tokens=8000,
    max_steps=6,
    # 模型偶尔不写 JSON、改写成一大段解题过程（带图的题更常见）：多让它改一次
    max_repairs=2,
)


class PlanError(ValueError):
    pass


def subquestion_count(problem: Problem) -> int:
    # Numbered statements inside original choice options are not subquestions.
    if problem.type == ProblemType.choice or problem.options:
        return 1
    # Explicit original subquestions, not the generated teaching resources.
    markers = {int(n) for n in re.findall(r"[（(]\s*([1-8])\s*[)）](?=\s*[^+*/=])", problem.stem)}
    return len(markers) if len(markers) > 1 and markers == set(range(1, len(markers) + 1)) else 1


def plan_to_script(plan: LessonPlan, problem: Problem) -> TutorScript:
    """把模型的备课结果转成讲题脚本，同时做程序校验（数值能算、选项存在）。"""
    parts = subquestion_count(problem)
    if parts > 1 and len(plan.final_values or []) != parts:
        raise PlanError("Every original subquestion needs an ordered verification value")
    last = len(plan.steps) - 1
    steps = [
        _step(
            f"p{i + 1}",
            TutorPhase(s.phase),
            s.question,
            _problem_options(s.answer, problem) if i == last else s.answer,
            s.hints,
            s.mistakes,
            s.on_correct,
        )
        for i, s in enumerate(plan.steps)
    ]
    if plan.final_values:
        final = plan.steps[-1]
        steps[-1] = _step(
            f"p{last + 1}",
            TutorPhase.answer,
            "请完整写出这道题各小问的答案，我来一起核对。",
            PlannedAnswer(kind="text", value=plan.final_answer),
            final.hints,
            [],
            final.on_correct,
        )
    if (
        not plan.final_values
        and not problem.options
        and problem.type != ProblemType.choice
        and plan.steps[-1].answer.kind == "choice"
    ):
        final = plan.steps[-1]
        value = plan.final_value
        if not value or value.lower() == final.answer.value.lower():
            option = next(
                (
                    c.text
                    for c in final.answer.choices
                    if c.key.lower() == final.answer.value.lower()
                ),
                "",
            )
            try:
                _, decimal = evaluate(option)
                if decimal is None:
                    raise MathError("not a numeric option")
            except MathError as error:
                raise PlanError(
                    "Final verification requires an original result, not yes/no"
                ) from error
            value = option
        try:
            answer = PlannedAnswer(kind="number", value=value)
            accept = _accept(answer)
            if isinstance(accept, ExpressionAnswer):
                from ..harness.tools.mathtools import to_expr

                to_expr(value)
            elif not isinstance(accept, NumberAnswer):
                raise ValueError("not a numeric or expression answer")
        except (ValueError, MathError) as error:
            raise PlanError(
                "Original answer cannot be replaced with yes/no confirmation"
            ) from error
        hints = list(final.hints)
        context = GuardContext(
            protected=[ProtectedAnswer("final", (value,))], public_text=problem.stem
        )
        for i in range(min(3, len(hints))):
            if AnswerLeakGuard().check(hints[i], context).action != "allow":
                hints[i] = (
                    "\u5148\u6838\u5bf9\u9898\u76ee\u8981\u6c42\u7684\u6700\u7ec8\u91cf\uff0c\u518d\u68c0\u67e5\u4f60\u7684\u8ba1\u7b97\u3002"
                )
        steps[-1] = _step(
            f"p{last + 1}",
            TutorPhase.answer,
            "\u8bf7\u63d0\u4ea4\u8fd9\u9053\u9898\u7684\u6700\u7ec8\u7b54\u6848\uff0c\u6211\u6765\u6838\u5bf9\u3002",
            answer,
            hints,
            final.mistakes,
            final.on_correct,
        )
    final_step = steps[-1]
    values = tuple(plan.final_values or ([plan.final_value] if plan.final_value else []))
    guard_context = GuardContext(
        protected=[
            *([ProtectedAnswer("final", values)] if values else []),
            ProtectedAnswer("final-step", final_step.accept.protected_values()),
        ],
        public_text=problem.stem,
    )
    question = "\n".join(b.get("markdown", "") for b in final_step.ask)
    if AnswerLeakGuard().check(question, guard_context).action != "allow":
        # A verification prompt must not supply its own answer, even a single digit.
        steps[-1] = ScriptStep(
            id=final_step.id,
            phase=final_step.phase,
            ask=[{"type": "question", "markdown": "请提交这道题的最终答案，我来核对。"}],
            awaiting=final_step.awaiting,
            accept=final_step.accept,
            mistakes=final_step.mistakes,
            hints=final_step.hints,
            on_correct=final_step.on_correct,
            on_wrong=final_step.on_wrong,
            rephrase=final_step.rephrase,
        )
    variant = None
    if plan.variant is not None:
        v = plan.variant
        variant_identity = json.dumps(
            [v.stem, v.answer.model_dump()], sort_keys=True, ensure_ascii=False
        )
        variant = ScriptVariant(
            problem=Problem(
                id=f"{problem.id}-variant-{hashlib.sha256(variant_identity.encode()).hexdigest()[:12]}",
                subject=problem.subject,
                grade=problem.grade,
                type=ProblemType.choice if v.answer.kind == "choice" else ProblemType.solve,
                stem=v.stem,
                options=[ProblemOption(key=c.key, text=c.text) for c in v.answer.choices],
                knowledge_point_ids=problem.knowledge_point_ids or plan.knowledge_point_ids,
            ),
            step=_step("variant", TutorPhase.variant, v.question, v.answer, [], [], "对了！"),
            solution=[{"type": "steps", "title": "讲解", "items": v.solution_steps}],
            final_answer=(
                next(
                    (
                        f"{c.key.upper()}. {c.text}"
                        for c in v.answer.choices
                        if c.key.lower() == v.answer.value.lower()
                    ),
                    v.answer.value,
                )
                if v.answer.kind == "choice"
                else v.answer.value
            ),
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
        knowledge_point_ids=problem.knowledge_point_ids or plan.knowledge_point_ids,
    )


def _problem_options(answer: PlannedAnswer, problem: Problem) -> PlannedAnswer:
    """选择题的最后一步，选项就是题目的选项，逐字一样（字母、文字都不改）：模型抄选项时会改写
    （`$45^{\\circ}$` 写成 `$45^\\circ$`）、漏字，学生看到的和题目卡上的就对不上了。
    选项的字母对不上（模型多写、少写了选项）时不动，照模型的。"""
    if answer.kind != "choice" or not problem.options:
        return answer
    if {c.key.lower() for c in answer.choices} != {o.key.lower() for o in problem.options}:
        return answer
    return answer.model_copy(
        update={"choices": [PlannedChoice(key=o.key.lower(), text=o.text) for o in problem.options]}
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
        mistakes=_mistakes(answer, mistakes),
        on_correct=[{"type": "feedback", "tone": "positive", "markdown": on_correct}],
        hints=list(hints),
    )


def _mistakes(answer: PlannedAnswer, mistakes: list[PlannedMistake]) -> list[ScriptMistake]:
    """常见错误答案。程序认不出的（例如写成了一句话）跳过：少一条针对性反馈，不影响讲题。"""
    result = []
    for m in mistakes:
        if not m.answer.strip() or m.answer.strip() == answer.value.strip():
            continue
        try:
            result.append(
                ScriptMistake(_accept(answer.model_copy(update={"value": m.answer})), m.feedback)
            )
        except PlanError:
            continue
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
            return TextAnswer(tuple(w.strip() for w in value.split("|") if w.strip()))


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


# ---------------------------------------------------------------- 回应脚本外的输入


@dataclass(frozen=True)
class RespondInput:
    situation: Literal["cannot_evaluate", "rephrase", "scaffold", "teach"]
    problem_stem: str
    step_question: str
    step_hints: tuple[str, ...]
    awaiting: AwaitingInput
    student_text: str
    has_figure: bool = False  # 这道题有配图（回应学生的模型看不到图）
    context: TutorContext | None = None
    conversation: tuple[ConversationMessage, ...] = ()
    teaching_brief: str = ""
    focus_id: str = ""
    objective: str = ""
    figures: tuple[str, ...] = ()


RESPOND_INSTRUCTIONS = """\
你是耐心的初中数学老师，正在一步步引导学生自己解题。你绝对不能说出答案：这一步的结果和最终答案都不行。
根据情况回应：
- cannot_evaluate：学生在这一步说了一句话（可能是提问、困惑或无关的话）。先用一两句话回应他；
  如果他问概念，就解释概念但不要算出结果；然后把他引回这一步的问题。
- rephrase：学生没听懂这一步。换一种更容易懂的说法重新问，可以举生活中的例子，但不能给出结果。
- teach：已按真实作答选好了下一问。只用1～2句针对学生当前想法的反馈或概念说明，不写问题、不复述选项、不代算；问题由程序随后单独显示。没有已确认判题时，不说学生答对了。不要重复欢迎语或已知/所求的固定开场。
- scaffold：学生连续答错，结合刚才的错误与已确认薄弱点，拆小当前问题或解释前置概念，再回到当前问题；不替学生算，不更改步骤和选项。
结合已完成对话避免重复学生已经理解的解释；学情只调整讲法，不代替判题，不宣称已掌握或已加入复习。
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
        ChatMessage.user_with_images(
            f"情况：{data.situation}\n当前任务标识：{data.focus_id}。目标：{data.objective}。只围绕当前题，不回到旧题。\n"
            + student_content("本轮教学安排（仅用于组织反馈）", data.teaching_brief)
            + student_content("当前题目", data.problem_stem)
            + (
                "（当前题配有图但未能提供图片：不要推测图中条件。）\n"
                if data.has_figure and not data.figures
                else ""
            )
            + f"当前这一步的问题：{data.step_question}\n"
            f"这一步期望学生回答：{expect}\n"
            f"这一步的提示（从浅到深，不要超过 L1 的程度）：\n{hints}\n\n"
            + teaching_background(data.context)
            + conversation_text(data.conversation)
            + student_content("学生说", data.student_text),
            data.figures,
        )
    ]


RESPOND_SKILL = Skill[RespondInput, BaseModel](
    policies=(LEARNING_RULES,),
    name="tutor.respond",
    tier=Tier.light,
    instructions=RESPOND_INSTRUCTIONS,
    build_messages=_respond_messages,
    guards=(KeywordModeration(), AnswerLeakGuard()),
    temperature=0.5,
    max_tokens=600,
    first_chunk_timeout_s=15.0,
)


class _TeachingNarrativeGuard:
    name = "teaching_narrative"

    def check(self, sentence, context):
        from ..harness.guards import GuardResult

        checked = AnswerLeakGuard().check(sentence, context)
        if sentence.rstrip().endswith(("?", "？")) or checked.action != "allow":
            return GuardResult(
                "block",
                "",
                self.name,
                "questions and protected answers belong to verified resources",
            )
        return GuardResult.allow(sentence)


TEACHING_RESPONSE_SKILL = Skill[RespondInput, BaseModel](
    policies=(LEARNING_RULES,),
    name="tutor.explain",
    tier=Tier.light,
    instructions="""你是耐心的初中数学老师，正在回应学生刚才这一次作答或困惑。
本轮教学安排和待答问题已经由教学Agent选定并核验。只写紧扣当前想法的1～2句简短反馈或概念说明。
直接进入具体内容，不说‘好的/我们开始/我们一起来’等开场，不套用已知/未知、读题、列式的固定步骤。
不自行判断答对与否，不声称已掌握；没有已确认反馈时，用中性概念说明。
不写问句，不重复问题或选项，不列计算步骤，不给出当前问题与原题的答案；程序随后会显示已核验的问题。
最多L1方向；只写与当前这一步有关的概念，学生已理解的部分不重复。
只输出 <block type="text">简短讲解</block>，不要输出其他块、JSON、内部推理或教学安排标题。""",
    build_messages=_respond_messages,
    guards=(KeywordModeration(), _TeachingNarrativeGuard()),
    temperature=0.3,
    max_tokens=220,
    first_chunk_timeout_s=15.0,
)


def knowledge_catalog_text(points) -> str:
    return "\n".join(f"{p.id}：{p.name}" for p in points)


def plan_debug(plan: LessonPlan) -> str:
    return json.dumps(plan.model_dump(), ensure_ascii=False)[:2000]
