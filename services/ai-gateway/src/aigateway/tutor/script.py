"""讲题脚本：描述"教什么"（每一步问什么、怎么判、常见错误、四级提示）。

格式与客户端示例脚本相同（apps/pad/assets/data/demo_tutor_scripts.json 的 `tutor` 字段），
题库脚本和备课技能生成的脚本都是这个格式。"怎么教"由 TutorEngine 统一实现。
内容块保留为 JSON，由引擎补上 id 后再解析成协议中的内容块。
"""

from __future__ import annotations

from dataclasses import dataclass, field, replace
from typing import Any

from ..protocol.base import ErrorCause, FeedbackTone, TutorPhase
from ..protocol.blocks import TUTOR_BLOCK
from ..protocol.problem import Problem
from ..protocol.tutor import AwaitingInput
from .answers import AnswerSpec, AnyAnswer, TextAnswer

RawBlock = dict[str, Any]


def _blocks(json: Any) -> list[RawBlock]:
    blocks = [dict(b) for b in (json or [])]
    for i, block in enumerate(blocks):
        # 提前校验结构，脚本有错时在加载阶段就发现
        TUTOR_BLOCK.validate_python({**block, "id": f"check-{i}"})
    return blocks


@dataclass(frozen=True)
class ScriptMistake:
    match: AnswerSpec
    feedback: str

    @staticmethod
    def from_json(json: dict[str, Any]) -> ScriptMistake:
        return ScriptMistake(AnswerSpec.from_json(json["match"]), str(json["feedback"]))


@dataclass(frozen=True)
class ScriptStep:
    id: str
    phase: TutorPhase
    ask: list[RawBlock]
    awaiting: AwaitingInput
    accept: AnswerSpec
    mistakes: list[ScriptMistake] = field(default_factory=list)
    on_correct: list[RawBlock] = field(default_factory=list)
    on_wrong: list[RawBlock] = field(default_factory=list)
    rephrase: list[RawBlock] = field(default_factory=list)
    # 第 i 项是第 i+1 级提示
    hints: list[str] = field(default_factory=list)

    @staticmethod
    def from_json(json: dict[str, Any]) -> ScriptStep:
        return ScriptStep(
            id=str(json["id"]),
            phase=TutorPhase(json["phase"]),
            ask=_blocks(json.get("ask")),
            awaiting=AwaitingInput.model_validate(json.get("awaiting") or {}),
            accept=AnswerSpec.from_json(json.get("accept") or {}),
            mistakes=[ScriptMistake.from_json(m) for m in json.get("mistakes") or []],
            on_correct=_blocks(json.get("onCorrect")),
            on_wrong=_blocks(json.get("onWrong")),
            rephrase=_blocks(json.get("rephrase")),
            hints=[str(h) for h in json.get("hints") or []],
        )


@dataclass(frozen=True)
class ScriptSummary:
    title: str
    points: list[str]
    final_answer: str | None = None
    suggested_error_cause: ErrorCause | None = None
    # 总结卡之前额外展示的内容，例如完整的函数图像
    extra: list[RawBlock] = field(default_factory=list)
    # 原题最终答案的核验值（只有现场生成的备课有，选择题和题库脚本为空）：答案保护只保护这些，
    # 为空就退回从 final_answer 的文字里取数——那句话里常带着算式，指数、中间结果都会被当成答案
    final_values: tuple[str, ...] = ()

    @staticmethod
    def from_json(json: dict[str, Any]) -> ScriptSummary:
        cause = json.get("suggestedErrorCause")
        return ScriptSummary(
            title=str(json["title"]),
            points=[str(p) for p in json["points"]],
            final_answer=json.get("finalAnswer"),
            suggested_error_cause=ErrorCause(cause) if cause in ErrorCause.__members__ else None,
            extra=_blocks(json.get("extra")),
            final_values=tuple(str(v) for v in json.get("finalValues") or []),
        )


@dataclass(frozen=True)
class ScriptVariant:
    problem: Problem
    step: ScriptStep
    # 变式题做错两次后展示的讲解
    solution: list[RawBlock] = field(default_factory=list)
    final_answer: str | None = None

    @staticmethod
    def from_json(json: dict[str, Any]) -> ScriptVariant:
        return ScriptVariant(
            problem=Problem.model_validate(json["problem"]),
            step=ScriptStep.from_json(json["step"]),
            solution=_blocks(json.get("solution")),
            final_answer=json.get("finalAnswer"),
        )


@dataclass(frozen=True)
class TutorScript:
    intro: list[RawBlock]
    steps: list[ScriptStep]
    summary: ScriptSummary
    variant: ScriptVariant | None = None
    # 备课时两次求解不一致或验算不通过（ai-gateway.md 5.6）
    uncertain: bool = False
    can_solve: bool = True
    knowledge_point_ids: list[str] = field(default_factory=list)

    @staticmethod
    def from_json(json: dict[str, Any]) -> TutorScript:
        return TutorScript(
            intro=_blocks(json.get("intro")),
            steps=[ScriptStep.from_json(s) for s in json["steps"]],
            summary=ScriptSummary.from_json(json["summary"]),
            variant=ScriptVariant.from_json(json["variant"]) if json.get("variant") else None,
            can_solve=bool(json.get("canSolve", True)),
            uncertain=bool(json.get("uncertain", False)),
            knowledge_point_ids=list(json.get("knowledgePointIds") or []),
        )


def understand_step(step_id: str = "understand") -> ScriptStep:
    """ "读懂题意"这一步：不需要模型，开始讲题时立刻就能问（ai-gateway.md 5.3）。"""
    return ScriptStep(
        id=step_id,
        phase=TutorPhase.understand,
        ask=[
            {
                "type": "question",
                "markdown": "先读题：用自己的话说一说，这道题**已知什么**，**要求什么**？",
            }
        ],
        awaiting=AwaitingInput.model_validate(
            {"kind": "text", "placeholder": "例如：已知……，要求……"}
        ),
        accept=AnyAnswer(),
        on_correct=[
            {
                "type": "feedback",
                "tone": "positive",
                "markdown": "说得好！把已知和所求说清楚，题就解决了一半。",
            }
        ],
        hints=[
            "找一找题目里出现的数字和条件，它们通常就是已知量。",
            '"求……""……是多少"后面的内容，就是要求的量。',
        ],
    )


def opening_intro() -> list[RawBlock]:
    return [
        {
            "type": "text",
            "markdown": "我们一起来做这道题。我不会直接告诉你答案，但会一步步陪你做出来。",
        }
    ]


def offline_script() -> TutorScript:
    """没有配置模型、题目又不在题库里时使用：只练"读懂题意"。"""
    return TutorScript(
        can_solve=False,
        intro=[
            {
                "type": "text",
                "markdown": "现在网关还没有接入 AI 模型，只有题库里的题有完整的分步讲解。"
                "我们先练练解题的第一步——读懂题目。",
            }
        ],
        steps=[understand_step("offline-1")],
        summary=ScriptSummary(
            title="读题的方法",
            points=["圈出已知条件", "找到要求的量", "想想已知和所求之间有什么关系"],
        ),
    )


def feedback_block(markdown: str) -> RawBlock:
    return {"type": "feedback", "tone": FeedbackTone.neutral.value, "markdown": markdown}


def opening_script() -> TutorScript:
    """现场备课的题：先开场、问"读懂题意"，脚本的其余部分备好后接上（ai-gateway.md 5.3）。"""
    return TutorScript(
        intro=opening_intro(), steps=[understand_step()], summary=offline_script().summary
    )


def verify_whole_problem(script: TutorScript) -> TutorScript:
    """多小问题不能只凭最后一个数宣称整题解出。"""
    if sum(step.phase == TutorPhase.answer for step in script.steps) <= 1:
        return script
    final = ScriptStep(
        id="verify-original",
        phase=TutorPhase.answer,
        ask=[{"type": "question", "markdown": "请完整写出这道题各小问的答案，我来一起核对。"}],
        awaiting=AwaitingInput(kind="text"),
        accept=TextAnswer((script.summary.final_answer or "",)),
        hints=["按小问整理你的结果，并检查是否回答了题目里的全部要求。"],
    )
    return replace(script, steps=[*script.steps, final])


def unavailable_script() -> TutorScript:
    """没有备好这道题的针对性讲解：如实说明，不用通用读题冒充教学，也不记为答对。"""
    base = offline_script()
    return replace(
        base,
        summary=replace(base.summary, title="本次讲题", points=[]),
        steps=[
            ScriptStep(
                id="unavailable",
                phase=TutorPhase.understand,
                ask=[
                    feedback_block(
                        "这道题的针对性讲解暂时无法准备，请稍后重试；也可以先记下你卡住的地方。"
                    )
                ],
                awaiting=AwaitingInput(kind="text"),
                accept=AnyAnswer(),
                on_correct=[
                    feedback_block(
                        "这道题的讲解暂时未准备好，本次不记录为答对。可以稍后重新开始讲题。"
                    )
                ],
            )
        ],
    )
