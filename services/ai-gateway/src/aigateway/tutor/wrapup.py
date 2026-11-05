"""自适应收尾（技能 `tutor.wrapup`）：做对原题之后，按这次讲题里真实发生的事收尾——一段收尾的话、
这次还要不要接着做变式、错因（docs/product/features/tutor.md「自适应收尾」）。

模型只提出建议；要不要真的跳过变式、错因能不能给、收尾的话能不能下发，由这里的规则决定。
失败（模型不可用、超时、输出不合格）就用备课写好的收尾：方法卡 + 变式，学生看不到差别。
"""

from __future__ import annotations

import asyncio
import logging
import re
from dataclasses import dataclass
from typing import TYPE_CHECKING, Literal

from pydantic import BaseModel, Field

from ..education.guards import AnswerLeakGuard, GuardContext, KeywordModeration, ProtectedAnswer
from ..education.policy import LEARNING_RULES, student_content
from ..harness import Trace
from ..harness.guards import filter_text
from ..harness.models.base import ChatMessage, Tier
from ..harness.skill import Skill
from ..protocol.base import ErrorCause
from ..protocol.problem import Problem
from ..protocol.tutor import ConversationMessage, TutorContext
from .prompts import conversation_text, problem_text, teaching_background

if TYPE_CHECKING:
    from .agent import Turn, TutorAgent

log = logging.getLogger(__name__)

WRAPUP_TIMEOUT_S = 12.0
# 明显吃力才允许"今天先到这里"：答错这么多次，或者看过 L4 完整讲解
HEAVY_WRONG_ATTEMPTS = 3
HEAVY_HINT_LEVEL = 4
# 收尾的话里不能出现的说法：掌握度和错题本、复习计划是别的模块的事（LearningService），AI 不能替它们宣布
_CLAIMS = re.compile(r"已掌握|掌握了|学会了|错题本|复习计划|加入复习|已记录")
SKIP_NOTICE = "这次花了不少力气，今天先到这里。这道同类题之后再练。"

_MOVES = {
    "diagnose": "用小问题诊断",
    "socratic": "顺着思路追问",
    "explain": "讲了一个概念",
    "prerequisite": "退一步确认前置",
    "verify": "请他提交最终答案",
}

INSTRUCTIONS = """\
你是初中老师。学生刚刚在你的带领下做对了原题的最终答案，请为这次讲题收尾。
你会看到：题目和最终答案、方法卡要点、学生真实的作答记录（含判定和命中的误解）、讲题中途你做过的事、你的诊断、帮助用量和对话。要做这几件事：
参考 unverified 的作答判定只供带练，不据此断言学生错；诊断里的 suspected 不能说成已确认。
原题做对不自动说明某条误解已纠正，repaired 也只代表本次相关验证。
1. message：两三句话的收尾，直接说内容，不要"好的/恭喜/太棒了"这类开场：
   - 具体说出他这次做成了什么、在哪里绕了一下——只依据作答记录、诊断和对话，没有出错就肯定他的思路清楚，不要编造；
   - 诊断一栏给出了误解（审定确认的，或他在原题上的错答命中的），就用他听得懂的话点破它（例如“你刚开始把‘绝对值最小’当成了‘数最小’”），不说“已确认”；
   - 再点出一条下次能用的做法，可以呼应方法卡要点，但不要照抄。
   不提问（连“下次先问自己：……吗？”这样的设问也不要），不说"已掌握""学会了"，不提错题本、复习计划，不出新题，不透露同类题的答案。
2. variant：offer（接着做一道同类题，默认）或 skip（今天先到这里）。只有这次明显吃力——答错 3 次以上，或者看过完整讲解——才可以选 skip。
3. error_cause：答错过或看过 L3 以上的提示时，按作答记录和诊断给一个最可能的错因
   （misread 审题不清 / concept 概念不清 / method 方法不会 / calculation 计算失误 / careless 粗心）；没出过错就不填。
4. focus_skill：诊断一栏给出了误解时，从下面的细分知识点候选里选一个最贴近这条误解的规则，原样填它的 id；
   没有误解、候选都对不上、或者拿不准，就留空。只填候选里的 id，不要自己编。
reason 写内部依据，不给学生看。"""


class WrapUp(BaseModel):
    message: str = Field(default="", max_length=240, description="收尾的话，两三句，不提问")
    variant: Literal["offer", "skip"] = Field(
        default="offer", description="offer：接着做同类题；skip：今天先到这里（只有明显吃力才可以）"
    )
    error_cause: ErrorCause | None = Field(
        default=None, description="答错过或看过 L3 以上提示时最可能的错因；没出过错就不填"
    )
    focus_skill: str = Field(
        default="",
        description="诊断一栏的误解最贴近哪个细分知识点（只能填候选里的 id）；没有或不合适就留空",
    )
    reason: str = Field(default="", max_length=300, description="内部依据，不给学生看")


@dataclass(frozen=True)
class FocusOption:
    """收尾能选的细分知识点（本题所属知识点下的规则），客户端按它推针对性的题。"""

    id: str
    name: str
    pitfalls: tuple[str, ...] = ()


@dataclass(frozen=True)
class WrapUpInput:
    problem: Problem
    final_answer: str
    method_title: str
    method_points: tuple[str, ...]
    # 学生的每次作答：(问的是什么, 学生写的, 判定, 命中的误解)
    attempts: tuple[tuple[str, str, str, str], ...]
    detours: tuple[str, ...]  # 讲题中途做过的事，按先后
    diagnosis: str
    wrong_attempts: int
    hints_used: int
    max_hint_level: int
    conversation: tuple[ConversationMessage, ...]
    context: TutorContext
    focus_options: tuple[FocusOption, ...] = ()


def _focus_section(options: tuple[FocusOption, ...]) -> str:
    if not options:
        return "\n细分知识点候选：（无，focus_skill 留空）"
    lines = "\n".join(
        f"- {o.id}：{o.name}" + (f"（易错：{'；'.join(o.pitfalls)}）" if o.pitfalls else "")
        for o in options
    )
    return "\n细分知识点候选（focus_skill 只能从这里选）：\n" + lines


def _messages(data: WrapUpInput) -> list[ChatMessage]:
    attempts = (
        "\n".join(
            f"{i + 1}. 问：{question}；学生：{text}；判定：{verdict}"
            + (f"；命中的误解：{mistake}" if mistake else "")
            for i, (question, text, verdict, mistake) in enumerate(data.attempts)
        )
        or "（没有记录）"
    )
    return [
        ChatMessage.user(
            student_content("题目", problem_text(data.problem))
            + f"\n最终答案：{data.final_answer}"
            + f"\n方法卡：{data.method_title}：{'；'.join(data.method_points)}"
            + student_content("这次讲题里学生的作答记录（从早到晚）", attempts)
            + f"\n讲题中途你做过的事：{' → '.join(data.detours) or '（按备课顺序往下问）'}"
            + f"\n你的诊断：{data.diagnosis or '（没有确认的误解）'}"
            + f"\n帮助用量：答错 {data.wrong_attempts} 次，用过 {data.hints_used} 次提示，"
            + (f"最深看到 L{data.max_hint_level}" if data.max_hint_level else "没有看提示")
            + _focus_section(data.focus_options)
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


@dataclass(frozen=True)
class CloseOut:
    message: str = ""
    skip_variant: bool = False
    error_cause: ErrorCause | None = None
    focus_skill: str | None = None


def heavy(agent: TutorAgent) -> bool:
    ledger = agent.ledger
    return (
        ledger.wrong_attempts >= HEAVY_WRONG_ATTEMPTS or ledger.max_hint_level >= HEAVY_HINT_LEVEL
    )


async def close_out(agent: TutorAgent, turn: Turn) -> CloseOut:
    """按这次讲题写收尾；不能写就返回空的（用备课的方法卡和变式）。决定和原因都记在 agent.wrapup。"""
    if agent.script.uncertain:
        return CloseOut()
    if not agent.deps.harness.available(Tier.light):
        agent.wrapup = {"source": "fallback", "reason": "model_unavailable"}
        return CloseOut()
    try:
        result = await _decide(agent)
    except Exception as error:  # 收尾出什么岔子都不能让学生看到报错：用备课的
        log.warning("tutor.wrapup fell back for %s: %r", agent.id, error)
        agent.wrapup = {"source": "fallback", "reason": f"error: {type(error).__name__}"}
        return CloseOut()
    if turn.cancelled:
        return CloseOut()
    message = _checked_message(agent, result.message)
    skip = result.variant == "skip" and heavy(agent) and agent.script.variant is not None
    cause = result.error_cause if agent.ledger.struggled else None
    focus = _checked_focus(agent, result.focus_skill)
    agent.wrapup = {
        "source": "model",
        "reason": result.reason,
        "message": message,
        "variant": "skip" if skip else "offer",
        "error_cause": cause.value if cause else None,
        "focus_skill": focus,
        "proposed_focus": result.focus_skill[:120] if focus is None else "",
        "proposed_variant": result.variant,
        "rejected_message": "" if message == result.message.strip() else result.message[:240],
    }
    return CloseOut(message=message, skip_variant=skip, error_cause=cause, focus_skill=focus)


async def _decide(agent: TutorAgent) -> WrapUp:
    script, ledger = agent.script, agent.ledger
    data = WrapUpInput(
        problem=agent.problem,
        final_answer=script.summary.final_answer or "（见方法卡）",
        method_title=script.summary.title,
        method_points=tuple(script.summary.points),
        attempts=tuple(_attempt(agent, e) for e in agent.evidence if e.submitted),
        detours=_detours(agent),
        diagnosis=(agent.diagnosis_text() or "（没有可以归因的误解）")
        + "；当前状态："
        + "、".join(f"{d.get('misconception')}={d['status']}" for d in agent.current_diagnosis()),
        wrong_attempts=ledger.wrong_attempts,
        hints_used=ledger.hints_used,
        max_hint_level=ledger.max_hint_level,
        conversation=tuple(agent.conversation[-6:]),
        context=agent.public_context,
        focus_options=_focus_options(agent),
    )
    async with asyncio.timeout(WRAPUP_TIMEOUT_S):
        return await agent.deps.harness.run(
            WRAPUP_SKILL, data, trace=Trace(WRAPUP_SKILL.name, session_id=agent.id)
        )


def _attempt(agent: TutorAgent, evidence) -> tuple[str, str, str, str]:
    shown = str(
        evidence.input.get("value", evidence.input.get("text", evidence.input.get("key", "")))
    )
    question = "整道题（练习里的作答）" if evidence.resource_id == "original" else evidence.question
    misconception = agent.script.misconception(evidence.misconception)
    return (
        question[:80],
        shown[:100],
        f"{evidence.verdict}（来源 {evidence.source}；"
        f"参考 {evidence.reference_assessment.status}/{evidence.reference_assessment.source}；"
        f"客观证据 {evidence.objective}；有帮助 {evidence.assisted}）",
        misconception.description if misconception else "",
    )


def _detours(agent: TutorAgent) -> tuple[str, ...]:
    """AI 中途做的决定，只留方法；走降级路线的回合不算它做的事。"""
    methods = [
        _MOVES.get((d.get("proposal") or {}).get("move") or "", "")
        for d in agent.decisions
        if d.get("source") == "model"
    ]
    return tuple(m for m in methods if m)


def _focus_options(agent: TutorAgent) -> tuple[FocusOption, ...]:
    """本题所属知识点下的细分知识点：有归因的误解（diagnosis.attributed）才给候选，收尾从里面选一个。"""
    if not agent.diagnosis_text():
        return ()
    kps = set(agent.problem.knowledge_point_ids) | set(agent.script.knowledge_point_ids)
    return tuple(
        FocusOption(skill.id, skill.name, skill.pitfalls)
        for skill in agent.deps.skills
        if skill.kp in kps
    )


def _checked_focus(agent: TutorAgent, proposed: str) -> str | None:
    """细则 id 只认候选里的：模型编的、候选外的、没有确认误解的，一律不下发。"""
    if not agent.ledger.struggled or not proposed.strip():
        return None
    wanted = proposed.strip()
    return wanted if wanted in {o.id for o in _focus_options(agent)} else None


def _checked_message(agent: TutorAgent, text: str) -> str:
    """收尾的话：从第一个提问起截掉，去掉会泄漏变式答案的句子和替别的模块宣布的说法。

    只删提问句不够：“先问自己一句：分母相同吗？不同就先通分。”删掉问句，后半句就悬空了，
    所以提问句和它后面的话一起不要，留下前面完整的部分。"""
    variant = agent.script.variant
    protected = (
        [ProtectedAnswer("variant", variant.step.accept.protected_values())] if variant else []
    )
    public = agent.problem.stem + "\n" + (agent.script.summary.final_answer or "")
    sentences = _sentences(text.strip())
    asked = next((i for i, s in enumerate(sentences) if s.rstrip().endswith(("?", "？"))), None)
    before_question = "".join(sentences if asked is None else sentences[:asked])
    kept = filter_text(
        before_question,
        (KeywordModeration(), AnswerLeakGuard()),
        GuardContext(protected=protected, public_text=public),
    )
    return "".join(s for s in _sentences(kept) if not _CLAIMS.search(s)).strip()


def _sentences(text: str) -> list[str]:
    return re.split(r"(?<=[。！？!?；;\n])", text)
