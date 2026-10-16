"""自适应提示：学生点"提示"时，由 AI 按这个学生这一步的作答现写这一级提示
（docs/product/features/tutor.md「自适应提示」）。

提示的解锁、级别和记账仍全由引擎决定（engine._on_hint_request），这里只换提示的文字。
任何一步不通过——还没有可以贴合的作答、模型不可用、超时、写出了答案、出现备课资料里没有的数——
就保持引擎给的备课提示：学生看不到任何差别，只是没那么贴。
"""

from __future__ import annotations

import asyncio
import json
import logging
import re
from dataclasses import dataclass, replace
from typing import TYPE_CHECKING, Any

from pydantic import BaseModel, Field

from ..education.guards import AnswerLeakGuard, GuardContext, KeywordModeration, numbers_in
from ..education.policy import LEARNING_RULES, student_content
from ..harness import Trace
from ..harness.guards import run_output_guards
from ..harness.models.base import ChatMessage, Tier
from ..harness.skill import Skill
from ..harness.tools.mathtools import normalize_math
from ..protocol.problem import Problem
from ..protocol.tutor import STUDENT_INPUT, ConversationMessage, TutorContext
from .answers import ChoiceAnswer
from .context import conversation_text, teaching_background
from .engine import TurnPlan, asks_for_answer
from .script import ScriptStep
from .teaching import GENERATED_PREFIX, TeachingEvidence

if TYPE_CHECKING:
    from .agent import Turn, TutorAgent

log = logging.getLogger(__name__)

HINT_TIMEOUT_S = 8.0
MAX_ATTEMPTS_SHOWN = 3
MAX_RECORDS = 24
# L4 是"这一步的完整解答"，含这一步的答案：留给备课时写好的那一条，不让模型现写
LEVELS = {
    1: (
        "L1 方向",
        "只指出往哪里想（用到哪个概念、哪个关系、哪种方法），一到两句话，不超过 60 个字；"
        "不写计算过程，不写任何数值结果。",
    ),
    2: (
        "L2 关键一步",
        "点出这一步最关键的做法（先求什么、设什么、把什么换成什么），可以写出式子的样子，"
        "但不写算出来的结果；不超过 100 个字。",
    ),
    3: (
        "L3 部分过程",
        "给出一半过程：把前面的推导写出来，停在得出这一步答案之前，剩下的留给学生；"
        "不写这一步的答案；不超过 160 个字。",
    ),
}

INSTRUCTIONS = """\
你是初中数学老师，正在一对一带学生做一道题。学生点了「给我提示」，请按指定的级别写一条提示，让他自己继续想下去。
你会看到：题目、当前这一步的提问、学生在这一步已经做过的尝试（含对错判定）、备课时写好的提示阶梯，以及只给你看的参考答案。
要求：
1. 按级别写，不越级：级别的内容边界见"这次要写的"。
2. 贴合这个学生：如果他的尝试命中了某个常见错误或能看出他怎么想的，顺着他的做法点出该往哪里想，先认可他做对的部分，不说"你错了"；
   没有明显的错法时，沿用备课提示的思路，说得更口语一些。
3. 与备课的提示阶梯保持一致：沿用它的思路和数值，不要自己算出新的结果，也不要引入备课资料里没有的数；
   学生已经看过的提示不要重复，要比它们更进一步。
4. 备课写好的同一级提示是这一级能透露的上限：可以换个说法、顺着学生的做法讲，但不能比它更具体、更接近这一步的答案。
   这一步要学生自己列出的式子、要算出的结果，不能用文字完整说出来（比如"让它等于 72，方程就出来了"）。
5. 绝对不能写出这一步的答案、后面各步的答案和原题最终答案（参考答案只用来保证你的提示是对的），也不写"答案是""应选"这类话。
6. 亲切、简短，像老师在旁边点拨一句；数学式子写成 LaTeX 放在 $...$ 中。
7. 只输出 JSON：{"hint": "提示的文字"}；LaTeX 的反斜杠在 JSON 里要写成两个（\\\\frac、\\\\times）。"""


class HintText(BaseModel):
    hint: str = Field(min_length=2, max_length=260)


@dataclass(frozen=True)
class HintInput:
    problem: Problem
    step: ScriptStep
    level: int
    # 备课时写好的这一步的提示，从浅到深
    ladder: tuple[str, ...]
    # 学生在这一步的尝试：(输入, 判定, 命中的常见错误的反馈)
    attempts: tuple[tuple[str, str, str], ...]
    # 这一步已经给学生看过的提示
    shown: tuple[str, ...]
    conversation: tuple[ConversationMessage, ...]
    context: TutorContext
    final_answer: str | None


def _question(step: ScriptStep) -> str:
    return "\n".join(str(b.get("markdown", "")) for b in step.ask if b.get("type") == "question")


def _reference_answer(step: ScriptStep) -> str:
    """给模型看的这一步的正确答案：选择题写成"B. 选项内容"，其他是数值或式子。"""
    accept = step.accept
    if isinstance(accept, ChoiceAnswer):
        texts = {c.key.lower(): c.text for c in step.awaiting.choices}
        return "；".join(
            f"{key.upper()}. {texts.get(key, '')}".strip() for key in sorted(accept.keys)
        )
    values = accept.protected_values()
    return "；".join(values) if values else "（没有固定答案，由老师判断）"


def _messages(data: HintInput) -> list[ChatMessage]:
    name, rule = LEVELS[data.level]
    options = "\n".join(f"{o.key.upper()}. {o.text}" for o in data.problem.options)
    attempts = (
        "\n".join(
            f"{i + 1}. 输入：{text}；判定：{verdict}"
            + (f"；命中的常见错误：{mistake}" if mistake else "")
            for i, (text, verdict, mistake) in enumerate(data.attempts)
        )
        or "（还没有）"
    )
    ladder = "\n".join(f"L{i + 1}：{text}" for i, text in enumerate(data.ladder)) or "（没有）"
    shown = "\n".join(f"- {text}" for text in data.shown) or "（还没有）"
    return [
        ChatMessage.user(
            student_content("题目", data.problem.stem + (f"\n{options}" if options else ""))
            + f"\n当前这一步的提问：{_question(data.step)}"
            + f"\n这一步的正确答案（只给你看，提示里不能出现）：{_reference_answer(data.step)}"
            + f"\n原题最终答案（只给你看，提示里不能出现）：{data.final_answer or '（没有）'}"
            + f"\n备课时写好的这一步的提示阶梯（从浅到深，是正确思路的依据）：\n{ladder}"
            + student_content("学生在这一步的尝试", attempts)
            + f"\n这一步已经给学生看过的提示：\n{shown}"
            + conversation_text(data.conversation)
            + teaching_background(data.context)
            + f"\n这次要写的：{name}：{rule}"
        )
    ]


HINT_SKILL = Skill[HintInput, HintText](
    policies=(LEARNING_RULES,),
    name="tutor.hint",
    tier=Tier.light,
    instructions=INSTRUCTIONS,
    build_messages=_messages,
    output=HintText,
    temperature=0.4,
    max_tokens=600,
    max_steps=1,
    max_repairs=0,
    reasoning_effort="low",
)


def has_hint(plan: TurnPlan) -> bool:
    return any(getattr(block, "type", None) == "hint" for block in plan.blocks)


async def adapt(agent: TutorAgent, plan: TurnPlan, turn: Turn) -> TurnPlan:
    """把计划里的提示换成贴合这个学生的版本；不能换就保持原样。每条给出的提示都记一笔。"""
    index = next(i for i, b in enumerate(plan.blocks) if getattr(b, "type", None) == "hint")
    block = plan.blocks[index]
    source, text, reason = "written", block.markdown, _skip_reason(agent, block.level)
    rejected = ""
    if reason is None:
        try:
            generated, reason = await _write(agent, turn, block.level)
            if reason is None:
                source, text = "model", generated
            else:
                # 没通过检查的现写文字只留作评测与人工复核，学生看到的是备课写好的
                source, rejected = "fallback", generated
                log.info("tutor.hint rejected for %s (%s): %r", agent.id, reason, generated)
        except Exception as error:  # 提示出什么岔子都不能让学生看到报错：用写好的
            log.warning("tutor.hint fell back for %s: %r", agent.id, error)
            source, reason = "fallback", f"error: {type(error).__name__}"
    if turn.cancelled:
        return plan
    record = {
        "resource_id": agent.engine.step.id,
        "level": block.level,
        "source": source,
        "reason": reason,
        "text": text[:300],
    }
    if rejected:
        record["rejected"] = rejected[:300]
    if source == "model":
        record["written"] = block.markdown[:300]  # 备课写好的那一条，评测并排复核用
    state = agent.engine.teaching
    state.hints = [*state.hints, record][-MAX_RECORDS:]
    if source != "model":
        return plan
    blocks = [
        *plan.blocks[:index],
        block.model_copy(update={"markdown": text}),
        *plan.blocks[index + 1 :],
    ]
    return replace(plan, blocks=blocks)


def _skip_reason(agent: TutorAgent, level: int) -> str | None:
    """不让模型现写的情况；返回原因，None 表示可以写。"""
    engine = agent.engine
    if level not in LEVELS:
        return "level"
    if engine.in_variant or engine.completed:
        return "variant"
    if not engine.script.can_solve or engine.script.uncertain:
        return "lesson_unverified"
    if not agent.deps.harness.available(Tier.light):
        return "model_unavailable"
    if not _attempts(agent):
        return "no_attempts"  # 学生还没做任何作答：没有什么可贴合的，备课的提示立刻就能给
    return None


def _attempts(agent: TutorAgent) -> list[TeachingEvidence]:
    """学生在这一步的真实作答。这一步还没有作答时，练习入口带来的整题作答可以作为第一条提示的参考；
    决策现出的新问题是围绕别的错法设计的，入口作答和它无关，不用。"""
    engine = agent.engine
    step_id = engine.step.id
    own = [
        e
        for e in engine.teaching.evidence
        if e.submitted and e.resource_id == step_id and not _asks_for_answer(e)
    ]
    if own or step_id.startswith(GENERATED_PREFIX):
        return own[-MAX_ATTEMPTS_SHOWN:]
    return [e for e in engine.teaching.evidence if e.submitted and e.id == "practice-entry"][-1:]


def _asks_for_answer(evidence: TeachingEvidence) -> bool:
    """ "直接告诉我答案"也会被记成一条文字作答，但它不是对这一步的尝试。"""
    text = evidence.input.get("text")
    return isinstance(text, str) and asks_for_answer(text)


def _attempt_view(agent: TutorAgent, evidence: TeachingEvidence) -> tuple[str, str, str]:
    step = agent.engine.step
    mistake = ""
    try:
        answer = STUDENT_INPUT.validate_python(evidence.input)
        mistake = next((m.feedback for m in step.mistakes if m.match.matches(answer)), "")
    except ValueError:
        pass
    shown = str(
        evidence.input.get("value", evidence.input.get("text", evidence.input.get("key", "")))
    )[:200]
    if evidence.id == "practice-entry":
        shown = f"（练习里对整道题的作答）{shown}"
    return shown, evidence.verdict, mistake


async def _write(agent: TutorAgent, turn: Turn, level: int) -> tuple[str, str | None]:
    """现写一条提示：返回（模型写的文字, 不能用的原因）；原因为 None 表示这条可以用。"""
    engine = agent.engine
    step = engine.step
    attempts = _attempts(agent)
    shown = tuple(
        record["text"] for record in engine.teaching.hints if record["resource_id"] == step.id
    )
    data = HintInput(
        problem=agent.problem,
        step=step,
        level=level,
        ladder=tuple(step.hints),
        attempts=tuple(_attempt_view(agent, e) for e in attempts),
        shown=shown[-3:],
        conversation=agent.focus().conversation[-6:],
        context=agent.context,
        final_answer=engine.script.summary.final_answer,
    )
    async with asyncio.timeout(HINT_TIMEOUT_S):
        result = await agent.deps.harness.run(
            HINT_SKILL, data, trace=Trace(HINT_SKILL.name, session_id=agent.id)
        )
    text = result.hint.strip()
    if turn.cancelled:
        return text, "cancelled"
    guarded = run_output_guards(
        text,
        (KeywordModeration(), AnswerLeakGuard()),
        GuardContext(
            protected=engine.protected_answers(), public_text=visible_text(agent.problem, step)
        ),
    )
    if guarded.text != text:
        return text, "leak_or_blocked"
    if unknown_numbers(text, _allowed_numbers(agent, data)):
        return text, "new_numbers"
    return text, None


_FRACTION = re.compile(r"(\d+(?:\.\d+)?)/(\d+(?:\.\d+)?)")


def visible_text(problem: Problem, step: ScriptStep) -> str:
    """学生此刻已经看得到的文字：题目、选项、这一步的提问。提示里重复这里的数不算泄露答案；
    分数里的分子、分母各算一个数（题里写着 1/6，提示里提到 6 不是泄露）。"""
    text = "\n".join([problem.stem, *(o.text for o in problem.options), _question(step)])
    parts = " ".join(part for m in _FRACTION.finditer(normalize_math(text)) for part in m.groups())
    return f"{text}\n{parts}"


# 前面紧挨着字母、数字或右括号的减号是运算符（x^2-4x、80-16），不是后面那个数的负号
_BINARY_MINUS = re.compile(r"(?<=[A-Za-z0-9)}\]])\s*[-−–]\s*(?=\d)")


def _numbers(text: str) -> set[str]:
    """文字里的数。`x^2-4x` 里的 4 不是 -4：减号先拆成运算符，免得题面写成 `x^2 - 4x` 时被当成新数。"""
    return numbers_in(_BINARY_MINUS.sub(" - ", text))


def unknown_numbers(text: str, allowed: set[str]) -> set[str]:
    """提示里出现、但备课资料里没有的数。-2 和 2 是两个数：提示不能自己算出带符号的新结果。"""
    return _numbers(text) - allowed


def _allowed_numbers(agent: TutorAgent, data: HintInput) -> set[str]:
    """提示里可以出现的数：题目、这一步的提问、备课的提示阶梯、学生自己写的和命中的常见错误的反馈、已经给过的提示；加上 0 和 1。"""
    sources: list[Any] = [
        agent.problem.stem,
        *(o.text for o in agent.problem.options),
        _question(data.step),
        *data.ladder,
        *data.shown,
        *(text for text, _, _ in data.attempts),
        *(mistake for _, _, mistake in data.attempts),
        json.dumps([c.text for c in data.step.awaiting.choices], ensure_ascii=False),
    ]
    allowed = {"0", "1"}
    for source in sources:
        allowed |= _numbers(str(source))
    return allowed
