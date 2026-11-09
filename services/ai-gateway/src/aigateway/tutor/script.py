"""教研分析（Lesson）：一道题的答案核对点、教学检查点、误解库、变式与方法卡。

格式与客户端示例脚本相同（apps/pad/assets/data/demo_tutor_scripts.json 的 `tutor` 字段，键用 camelCase），
现场备课的结果转换成同一个结构（authoring.py），检查点里也存这个结构。
- 检查点（`steps`）：能程序判定的一问。`phase=answer` 的是原题最终核对，全部判对才算解出原题；
  其余是教学检查点，Agent 可以按任意顺序使用。AI 现出的小问题以 `adaptive-` 开头，不算进度
- 误解库（`misconceptions`）：具体的误解、错因类别、怎么纠正；错答（`mistakes`）指向它
内容块保留为 JSON，下发前补上 id 再按协议校验（docs/tech/learning-agent-runtime.md 5.1）。
"""

from __future__ import annotations

import hashlib
import json
from collections.abc import Mapping
from dataclasses import dataclass, field, replace
from typing import Any

from ..protocol.base import ErrorCause, FeedbackTone, TutorPhase
from ..protocol.blocks import TUTOR_BLOCK
from ..protocol.problem import Problem
from ..protocol.tutor import AwaitingInput, StudentInput
from .answers import AnswerSpec, ChoiceAnswer, ExpressionAnswer, NumberAnswer, TextAnswer
from .assessment import AnswerAssessment, assess_literal

RawBlock = dict[str, Any]

# AI 现出的新小问题的检查点 ID 前缀：不是备课的检查点，不算进讲题进度
GENERATED_PREFIX = "adaptive-"


def _blocks(json: Any) -> list[RawBlock]:
    blocks = [dict(b) for b in (json or [])]
    for i, block in enumerate(blocks):
        # 提前校验结构，脚本有错时在加载阶段就发现
        TUTOR_BLOCK.validate_python({**block, "id": f"check-{i}"})
    return blocks


def feedback_block(markdown: str, tone: FeedbackTone = FeedbackTone.neutral) -> RawBlock:
    """反馈卡片。讲题 2026-11-05 起不再下发（备课脚本里的 on_correct / on_wrong 仍用这个结构存着，
    讲题时只取文字当素材）；答疑还在用。"""
    return {"type": "feedback", "tone": tone.value, "markdown": markdown}


def text_block(markdown: str) -> RawBlock:
    """老师说的一段话：对话里的普通文字（程序写的固定话也用它，不画成卡片）。"""
    return {"type": "text", "markdown": markdown}


def verdict_block(verdict: str) -> RawBlock:
    """程序判出、能断言的对错：客户端画在学生这次作答上、放对 / 错的声音，不进对话（ai-protocol.md 4.4）。"""
    return {"type": "verdict", "verdict": verdict}


def text_of(blocks: list[RawBlock]) -> str:
    return "\n".join(str(b.get("markdown", "")) for b in blocks if b.get("markdown")).strip()


@dataclass(frozen=True)
class Misconception:
    id: str
    description: str  # 具体的误解，例如“把‘绝对值最小’当成‘数最小’”
    cause: ErrorCause | None = None  # 错因类别（审题 / 概念 / 方法 / 计算 / 粗心）
    repair: str = ""  # 怎么纠正：给 Agent 的教法，不直接给学生看

    @staticmethod
    def from_json(json: dict[str, Any]) -> Misconception:
        cause = json.get("cause")
        return Misconception(
            id=str(json["id"]),
            description=str(json["description"]),
            cause=ErrorCause(cause) if cause in ErrorCause.__members__ else None,
            repair=str(json.get("repair") or ""),
        )

    def to_json(self) -> dict[str, Any]:
        return {
            "id": self.id,
            "description": self.description,
            "cause": self.cause.value if self.cause else None,
            "repair": self.repair,
        }


@dataclass(frozen=True)
class ScriptMistake:
    match: AnswerSpec
    feedback: str
    misconception: str | None = None  # 误解库里的编号

    @staticmethod
    def from_json(json: dict[str, Any]) -> ScriptMistake:
        return ScriptMistake(
            AnswerSpec.from_json(json["match"]),
            str(json["feedback"]),
            json.get("misconception"),
        )

    def to_json(self) -> dict[str, Any]:
        out: dict[str, Any] = {"match": answer_json(self.match), "feedback": self.feedback}
        if self.misconception:
            out["misconception"] = self.misconception
        return out


@dataclass(frozen=True)
class ScriptStep:
    """一个检查点：问什么、等什么输入、怎么判、常见错答、四级提示。"""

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
    assessment: AnswerAssessment = field(default_factory=AnswerAssessment)
    # 仅服务端审定脚本可配置，不开放给 PlannedStep / 模型生成。
    diagnosis_targets: tuple[str, ...] = ()

    @property
    def final(self) -> bool:
        return self.phase == TutorPhase.answer

    @property
    def generated(self) -> bool:
        return self.id.startswith(GENERATED_PREFIX)

    @property
    def question(self) -> str:
        """这一问给模型看的样子：提问文字，加上选项。"""
        body = text_of(self.ask)
        choices = "\n".join(f"{c.key.upper()}. {c.text}" for c in self.awaiting.choices)
        return body + ("\n" + choices if choices else "")

    def mistake_for(self, answer: StudentInput) -> ScriptMistake | None:
        return next((m for m in self.mistakes if m.match.matches(answer)), None)

    @staticmethod
    def from_json(json: dict[str, Any]) -> ScriptStep:
        step = ScriptStep(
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
            assessment=AnswerAssessment.model_validate(json.get("answerAssessment") or {}),
            diagnosis_targets=tuple(str(k) for k in json.get("diagnosisTargets") or []),
        )
        # 旧检查点也重新做可机械完成的核验；原题最终依据仍由 TutorScript 持有。
        if not step.final:
            value = ""
            match step.accept:
                case NumberAnswer(value=n):
                    value = str(n)
                case ExpressionAnswer(expression=expr):
                    value = expr
                case ChoiceAnswer(keys=keys) if len(keys) == 1:
                    value = next((c.text for c in step.awaiting.choices if c.key in keys), "")
            local = assess_literal(text_of(step.ask), value)
            if local.status != "unverified" or "answerAssessment" not in json:
                step = replace(step, assessment=local)
        return step

    def to_json(self) -> dict[str, Any]:
        return {
            "id": self.id,
            "phase": self.phase.value,
            "ask": self.ask,
            "awaiting": self.awaiting.to_wire(),
            "accept": answer_json(self.accept),
            "mistakes": [m.to_json() for m in self.mistakes],
            "onCorrect": self.on_correct,
            "onWrong": self.on_wrong,
            "rephrase": self.rephrase,
            "hints": self.hints,
            "answerAssessment": self.assessment.model_dump(mode="json"),
            "diagnosisTargets": list(self.diagnosis_targets),
        }


@dataclass(frozen=True)
class ScriptSummary:
    title: str
    points: list[str]
    final_answer: str | None = None
    suggested_error_cause: ErrorCause | None = None
    # 总结卡之前额外展示的内容，例如完整的函数图像
    extra: list[RawBlock] = field(default_factory=list)
    # 原题最终答案的核验值（数值 / 式子；选择题和题库脚本为空）：答案保护和新问题的底线检查用它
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

    def to_json(self) -> dict[str, Any]:
        return {
            "title": self.title,
            "points": self.points,
            "finalAnswer": self.final_answer,
            "suggestedErrorCause": (
                self.suggested_error_cause.value if self.suggested_error_cause else None
            ),
            "extra": self.extra,
            "finalValues": list(self.final_values),
        }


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

    def to_json(self) -> dict[str, Any]:
        return {
            "problem": self.problem.to_wire(),
            "step": self.step.to_json(),
            "solution": self.solution,
            "finalAnswer": self.final_answer,
        }


@dataclass(frozen=True)
class TutorScript:
    steps: list[ScriptStep]
    summary: ScriptSummary
    variant: ScriptVariant | None = None
    misconceptions: list[Misconception] = field(default_factory=list)
    # 带图的题：解题要用到的图中事实（备课时看着图写的），之后每一轮 Agent 都看得到
    figure_facts: str = ""
    # 兼容旧字段；新备课在未核验/冲突/仅参考时均为真，证据资格以 assessment 为准。
    uncertain: bool = False
    can_solve: bool = True
    knowledge_point_ids: list[str] = field(default_factory=list)
    intro: list[RawBlock] = field(default_factory=list)
    answer_fingerprint: str | None = None
    assessment: AnswerAssessment = field(default_factory=AnswerAssessment)
    variant_assessment: AnswerAssessment = field(default_factory=AnswerAssessment)

    @property
    def answers_trusted(self) -> bool:
        return self.assessment.eligible and not self.uncertain

    @property
    def finals(self) -> list[ScriptStep]:
        """原题最终核对（可能有几问）：全部判对才算解出原题。"""
        return [s for s in self.steps if s.final]

    @property
    def teaching(self) -> list[ScriptStep]:
        return [s for s in self.steps if not s.final and s.assessment.status != "conflict"]

    def step(self, step_id: str) -> ScriptStep | None:
        if self.variant is not None and step_id == self.variant.step.id:
            return self.variant.step
        return next((s for s in self.steps if s.id == step_id), None)

    def misconception(self, key: str | None) -> Misconception | None:
        return next((m for m in self.misconceptions if m.id == key), None)

    @staticmethod
    def from_json(json: dict[str, Any]) -> TutorScript:
        return TutorScript(
            intro=_blocks(json.get("intro")),
            steps=[ScriptStep.from_json(s) for s in json["steps"]],
            summary=ScriptSummary.from_json(json["summary"]),
            variant=ScriptVariant.from_json(json["variant"]) if json.get("variant") else None,
            misconceptions=[Misconception.from_json(m) for m in json.get("misconceptions") or []],
            figure_facts=str(json.get("figureFacts") or ""),
            can_solve=bool(json.get("canSolve", True)),
            uncertain=bool(json.get("uncertain", False)),
            answer_fingerprint=json.get("answerFingerprint"),
            assessment=AnswerAssessment.model_validate(json.get("answerAssessment") or {}),
            variant_assessment=AnswerAssessment.model_validate(json.get("variantAssessment") or {}),
            knowledge_point_ids=list(json.get("knowledgePointIds") or []),
        )

    def to_json(self) -> dict[str, Any]:
        out: dict[str, Any] = {
            "intro": self.intro,
            "steps": [s.to_json() for s in self.steps],
            "summary": self.summary.to_json(),
            "misconceptions": [m.to_json() for m in self.misconceptions],
            "figureFacts": self.figure_facts,
            "canSolve": self.can_solve,
            "uncertain": self.uncertain,
            "answerFingerprint": self.answer_fingerprint,
            "answerAssessment": self.assessment.model_dump(mode="json"),
            "variantAssessment": self.variant_assessment.model_dump(mode="json"),
            "knowledgePointIds": self.knowledge_point_ids,
        }
        if self.variant is not None:
            out["variant"] = self.variant.to_json()
        return out


def answer_json(answer: AnswerSpec) -> dict[str, Any]:
    match answer:
        case ChoiceAnswer(keys=keys):
            return {"choices": sorted(keys)}
        case NumberAnswer(value=value, tolerance=tolerance):
            return {"number": value, "tolerance": tolerance}
        case ExpressionAnswer(expression=expression):
            return {"expression": expression}
        case TextAnswer(accepted=accepted):
            return {"text": list(accepted)}
    return {"any": True}


def checkpoint_fingerprint(step: ScriptStep) -> str:
    """检查点是哪一问：提问文字、选项、答案键，不含 ID（前面的检查点被拿掉时 ID 会顺延）。
    备课后的独立核验按它对回脚本：新会话的脚本、进行中会话存在检查点里的脚本，算出来都一样。"""
    raw = json.dumps([step.question, answer_json(step.accept)], ensure_ascii=False, sort_keys=True)
    return hashlib.sha256(raw.encode()).hexdigest()[:16]


def with_checkpoint_assessments(
    script: TutorScript, checks: Mapping[str, AnswerAssessment]
) -> TutorScript:
    """备课后的独立核验用到进行中的会话：只改仍是 unverified 的备课检查点，原题最终核对、
    AI 现出的小问题、四则运算已有结论的都不动。已记下的作答证据带着当时的参考资格，不回改。"""
    if not checks:
        return script
    steps: list[ScriptStep] = []
    changed = False
    for step in script.steps:
        found = (
            None
            if step.final or step.generated or step.assessment.status != "unverified"
            else checks.get(checkpoint_fingerprint(step))
        )
        if found is not None and found != step.assessment:
            step = replace(step, assessment=found)
            changed = True
        steps.append(step)
    return replace(script, steps=steps) if changed else script


def unavailable_script(message: str) -> TutorScript:
    """课没备好（没有模型、备课失败或超时）：没有检查点，开场如实说明后结束，不计解题证据。"""
    return TutorScript(
        steps=[],
        summary=ScriptSummary(title="本次讲题", points=[], extra=[text_block(message)]),
        can_solve=False,
    )


OFFLINE_MESSAGE = (
    "现在网关还没有接入 AI 模型，只有题库里带讲题脚本的题能讲。这道题可以先记下来，稍后再试。"
)
FAILED_MESSAGE = "这道题的分步讲解暂时没准备好，我们先到这里。可以稍后重新开始讲题，或者问问老师。"
