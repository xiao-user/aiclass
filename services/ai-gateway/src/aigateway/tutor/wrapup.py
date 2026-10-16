"""自适应收尾：学生做对原题的最终答案之后，AI 按这次讲题里真实发生的事收尾——
写一段收尾的话、判断这次还要不要接着做变式、给一个错因建议
（docs/product/features/tutor.md「自适应收尾」）。

模型只提出建议。要不要真的跳过变式、错因建议能不能给、收尾的话能不能下发，都由这里的程序规则决定；
原题是否做对、帮助用量、证据资格仍是引擎的事。任何一步失败——模型不可用、超时、输出不合格——
就保持引擎已经备好的收尾（方法卡 + 备课写好的变式），学生看不到差别，只是没那么贴。
"""

from __future__ import annotations

import asyncio
import logging
import re
from dataclasses import dataclass, replace
from typing import TYPE_CHECKING, Any, Literal

from pydantic import BaseModel, Field

from ..education.guards import GuardContext, ProtectedAnswer
from ..education.policy import LEARNING_RULES, student_content
from ..harness import Trace
from ..harness.models.base import ChatMessage, Tier
from ..harness.skill import Skill
from ..protocol.base import ErrorCause
from ..protocol.problem import Problem
from ..protocol.tutor import STUDENT_INPUT, ConversationMessage, TutorContext
from .context import conversation_text, teaching_background
from .engine import TurnPlan, TutorEngine
from .script import ScriptStep
from .teaching import TeachingEvidence, guard_teaching_message

if TYPE_CHECKING:
    from .agent import Turn, TutorAgent

log = logging.getLogger(__name__)

WRAPUP_TIMEOUT_S = 12.0
# 明显吃力才允许"今天先到这里"：答错这么多次，或者看过 L4 完整讲解
HEAVY_WRONG_ATTEMPTS = 3
HEAVY_HINT_LEVEL = 4
# 要给错因建议：答错过，或者看过 L3 以上的提示
STRUGGLE_HINT_LEVEL = 3
# 收尾的话里不能出现的说法：掌握度和错题本、复习计划是别的模块的事（LearningService），AI 不能替它们宣布
_CLAIMS = re.compile(r"已掌握|掌握了|学会了|错题本|复习计划|加入复习|已记录")
SKIP_NOTICE = "这次花了不少力气，今天先到这里。这道同类题之后再练。"

_METHODS = {
    "diagnose": "用小问题诊断",
    "socratic": "顺着思路追问",
    "explain": "讲了一个概念",
    "prerequisite": "退一步确认前置",
    "verify": "请他提交最终答案",
}

INSTRUCTIONS = """\
你是初中数学老师。学生刚刚在你的带领下做对了原题的最终答案，请为这次讲题收尾。
你会看到：题目和学生做出的最终答案、方法卡要点、这次讲题里学生真实的作答记录（含判定和命中的常见错误）、
讲题中途你做过的事、帮助用量和对话。要做三件事：
1. message：两三句话的收尾，直接说内容，不要"好的/恭喜/太棒了"这类开场：
   - 具体说出他这次做成了什么、在哪里绕了一下——只依据作答记录和对话，没有出错就肯定他的思路清楚，不要编造；
   - 再点出一条下次能用的做法，可以呼应方法卡要点，但不要照抄。
   不提问，连“下次先问自己：……吗？”这样的设问也不要，直接用陈述句说做法；不说"已掌握""学会了"；
   不提错题本、复习计划；不出新的题目，不透露后面同类题的答案。
2. variant：offer（接着做一道同类题，默认）或 skip（今天先到这里）。只有这次明显吃力——答错 3 次以上，
   或者看过完整讲解——才可以选 skip；其他情况选 offer。
3. error_cause：答错过或看过 L3 以上的提示时，按作答记录给一个最可能的错因
   （misread 审题不清 / concept 概念不清 / method 方法不会 / calculation 计算失误 / careless 粗心）；
   没出过错就不填。这只是你的判断，message 里不要断言。
reason 写内部依据，不给学生看。"""


class WrapUp(BaseModel):
    message: str = Field(default="", max_length=240, description="收尾的话，两三句，不提问")
    variant: Literal["offer", "skip"] = Field(
        default="offer", description="offer：接着做同类题；skip：今天先到这里（只有明显吃力才可以）"
    )
    error_cause: ErrorCause | None = Field(
        default=None, description="答错过或看过 L3 以上提示时最可能的错因；没出过错就不填"
    )
    reason: str = Field(default="", max_length=300, description="内部依据，不给学生看")


@dataclass(frozen=True)
class WrapUpInput:
    problem: Problem
    final_answer: str
    method_title: str
    method_points: tuple[str, ...]
    # 学生的每次作答：(问的是什么, 学生写的, 判定, 命中的常见错误的反馈)
    attempts: tuple[tuple[str, str, str, str], ...]
    # 讲题中途做过的事，按先后
    detours: tuple[str, ...]
    wrong_attempts: int
    hints_used: int
    max_hint_level: int
    conversation: tuple[ConversationMessage, ...]
    context: TutorContext


def _messages(data: WrapUpInput) -> list[ChatMessage]:
    options = "\n".join(f"{o.key.upper()}. {o.text}" for o in data.problem.options)
    attempts = (
        "\n".join(
            f"{i + 1}. 问：{question}；学生：{text}；判定：{verdict}"
            + (f"；命中的常见错误：{mistake}" if mistake else "")
            for i, (question, text, verdict, mistake) in enumerate(data.attempts)
        )
        or "（没有记录）"
    )
    return [
        ChatMessage.user(
            student_content("题目", data.problem.stem + (f"\n{options}" if options else ""))
            + f"\n学生做出的最终答案：{data.final_answer}"
            + f"\n方法卡：{data.method_title}：{'；'.join(data.method_points)}"
            + student_content("这次讲题里学生的作答记录（从早到晚）", attempts)
            + f"\n讲题中途你做过的事：{' → '.join(data.detours) or '（按备课顺序往下问）'}"
            + f"\n帮助用量：答错 {data.wrong_attempts} 次，用过 {data.hints_used} 次提示，"
            + (f"最深看到 L{data.max_hint_level}" if data.max_hint_level else "没有看提示")
            + conversation_text(data.conversation)
            + teaching_background(data.context)
        )
    ]


WRAPUP_SKILL = Skill[WrapUpInput, WrapUp](
    policies=(LEARNING_RULES,),
    name="tutor.wrapup",
    tier=Tier.light,
    instructions=INSTRUCTIONS,
    build_messages=_messages,
    output=WrapUp,
    temperature=0.4,
    max_tokens=700,
    max_steps=1,
    max_repairs=0,
    reasoning_effort="low",
)


def has_tail(plan: TurnPlan) -> bool:
    """这一轮刚把原题讲完：计划里有方法卡。"""
    return any(getattr(block, "type", None) == "summary" for block in plan.blocks)


def struggled(engine: TutorEngine) -> bool:
    return engine.wrong_attempts > 0 or engine.max_hint_level >= STRUGGLE_HINT_LEVEL


def heavy(engine: TutorEngine) -> bool:
    return (
        engine.wrong_attempts >= HEAVY_WRONG_ATTEMPTS or engine.max_hint_level >= HEAVY_HINT_LEVEL
    )


async def adapt(agent: TutorAgent, plan: TurnPlan, turn: Turn) -> TurnPlan:
    """把引擎备好的收尾换成贴合这次讲题的；不能换就保持原样。"""
    engine = agent.engine
    reason = _skip_reason(agent)
    if reason is not None:
        return plan
    try:
        result = await _decide(agent)
    except Exception as error:  # 收尾出什么岔子都不能让学生看到报错：用备课的
        log.warning("tutor.wrapup fell back for %s: %r", agent.id, error)
        engine.teaching.wrapup = {"source": "fallback", "reason": f"error: {type(error).__name__}"}
        return plan
    if turn.cancelled:
        return plan

    message = _checked_message(agent, result.message)
    variant = (
        "skip" if result.variant == "skip" and heavy(engine) and engine.in_variant else "offer"
    )
    cause = result.error_cause if struggled(engine) else None
    engine.teaching.error_cause = cause
    engine.teaching.wrapup = {
        "source": "model",
        "reason": result.reason,
        "message": message,
        "variant": variant,
        "error_cause": cause.value if cause else None,
        "proposed_variant": result.variant,
        "rejected_message": "" if message == result.message.strip() else result.message[:240],
    }
    if message:
        plan = _insert(engine, plan, message)
    if variant == "skip":
        return _skip_variant(engine, plan)
    if cause is not None and plan.outcome is not None:
        # 没有变式：引擎已经在 _on_correct 里结束了会话，结果里补上错因建议
        outcome = plan.outcome.model_copy(update={"suggested_error_cause": cause})
        return replace(plan, outcome=outcome)
    return plan


def _skip_reason(agent: TutorAgent) -> str | None:
    engine = agent.engine
    if engine.script.uncertain or not engine.script.can_solve:
        return "lesson_unverified"
    if engine.teaching.wrapup is not None:
        return "already_done"
    if not agent.deps.harness.available(Tier.light):
        return "model_unavailable"
    return None


async def _decide(agent: TutorAgent) -> WrapUp:
    engine = agent.engine
    script = engine.script
    data = WrapUpInput(
        problem=agent.problem,
        final_answer=script.summary.final_answer or "（见方法卡）",
        method_title=script.summary.title,
        method_points=tuple(script.summary.points),
        attempts=tuple(_attempt(script.steps, e) for e in engine.teaching.evidence if e.submitted),
        detours=_detours(engine),
        wrong_attempts=engine.wrong_attempts,
        hints_used=engine.hints_used,
        max_hint_level=engine.max_hint_level,
        conversation=tuple(agent.conversation[-6:]),
        context=agent.context,
    )
    async with asyncio.timeout(WRAPUP_TIMEOUT_S):
        return await agent.deps.harness.run(
            WRAPUP_SKILL, data, trace=Trace(WRAPUP_SKILL.name, session_id=agent.id)
        )


def _attempt(steps: list[ScriptStep], evidence: TeachingEvidence) -> tuple[str, str, str, str]:
    """(问的是什么, 学生写的, 判定, 命中的常见错误的反馈)。练习入口的整题作答对照所有步骤的常见错误。"""
    entry = evidence.resource_id == "original"
    candidates = steps if entry else [s for s in steps if s.id == evidence.resource_id]
    mistake = ""
    try:
        answer = STUDENT_INPUT.validate_python(evidence.input)
        mistake = next(
            (m.feedback for s in candidates for m in s.mistakes if m.match.matches(answer)), ""
        )
    except ValueError:
        pass
    shown = str(
        evidence.input.get("value", evidence.input.get("text", evidence.input.get("key", "")))
    )
    question = "整道题（练习里的作答）" if entry else evidence.question
    return question[:80], shown[:100], evidence.verdict, mistake


def _detours(engine: TutorEngine) -> tuple[str, ...]:
    """AI 中途做的决定，只留方法；退回固定脚本的回合不算它做的事。"""
    methods = [
        _METHODS.get((d.get("proposal") or {}).get("method", ""), "")
        for d in engine.teaching.decisions
        if d.get("source") == "model"
    ]
    return tuple(m for m in methods if m)


def _checked_message(agent: TutorAgent, text: str) -> str:
    """收尾的话：从第一个提问起截掉，去掉会泄漏后面变式答案的句子和替别的模块宣布的说法。

    只删提问句不够：“先问自己一句：分母相同吗？不同就先通分。”删掉问句，后半句就悬空了，
    所以提问句和它后面的话一起不要，留下前面完整的部分。"""
    engine = agent.engine
    protected: list[ProtectedAnswer] = []
    variant = engine.script.variant
    if variant is not None:
        protected.append(ProtectedAnswer("variant", variant.step.accept.protected_values()))
    context = GuardContext(protected=protected, public_text=_public_text(agent))
    sentences = _sentences(text.strip())
    asked = next((i for i, s in enumerate(sentences) if s.rstrip().endswith(("?", "？"))), None)
    before_question = "".join(sentences if asked is None else sentences[:asked])
    kept = _sentences(guard_teaching_message(before_question, context))
    return "".join(s for s in kept if not _CLAIMS.search(s)).strip()


def _sentences(text: str) -> list[str]:
    return re.split(r"(?<=[。！？!?；;\n])", text)


def _public_text(agent: TutorAgent) -> str:
    """学生已经看得到的文字：题目和他刚做出的最终答案。"""
    return agent.problem.stem + "\n" + (agent.engine.script.summary.final_answer or "")


def _insert(engine: TutorEngine, plan: TurnPlan, message: str) -> TurnPlan:
    """收尾的话放在方法卡之前。"""
    index = next(i for i, b in enumerate(plan.blocks) if getattr(b, "type", None) == "summary")
    block = engine.new_block(plan.turn_id, {"type": "text", "markdown": message})
    return replace(plan, blocks=[*plan.blocks[:index], block, *plan.blocks[index:]])


def _skip_variant(engine: TutorEngine, plan: TurnPlan) -> TurnPlan:
    """去掉变式，用引擎的"跳过"收尾；已经讲完的部分（反馈、方法卡、收尾的话）原样保留。"""
    index = next(i for i, b in enumerate(plan.blocks) if getattr(b, "type", None) == "summary")
    kept: list[Any] = [b.to_wire() for b in plan.blocks[: index + 1]]
    kept.append({"type": "feedback", "tone": "neutral", "markdown": SKIP_NOTICE})
    return engine.skip_variant(kept)
