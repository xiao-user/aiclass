"""自适应提示（技能 `tutor.hint`）：学生点「给我提示」时，按他这一步的作答现写这一级提示
（docs/product/features/tutor.md「自适应提示」）。

解锁、级别和记账全由账本决定，这里只决定这一级提示“怎么写”。任何一项不通过——还没有可贴合的作答、
模型不可用、超时、写出了答案、出现备课资料里没有的数——就用备课写好的那一条：学生看不到差别，只是没那么贴。
"""

from __future__ import annotations

import asyncio
import json
import logging
import re
from dataclasses import dataclass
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
from .prompts import conversation_text, problem_text, teaching_background
from .script import ScriptStep, text_of

if TYPE_CHECKING:
    from .agent import Evidence, Turn, TutorAgent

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
你是初中老师，正在一对一带学生做一道题。学生点了「给我提示」，请按指定的级别写一条提示，让他自己继续想下去。
你会看到：题目、当前这一步的提问、学生在这一步已经做过的尝试（含判定和命中的常见错误）、备课时写好的提示阶梯，以及只给你看的参考答案。
要求：
1. 按级别写，不越级：级别的内容边界见"这次要写的"。
2. 贴合这个学生：他的尝试命中了某个常见错误或能看出他怎么想的，就顺着他的做法点出该往哪里想，先认可他做对的部分，不说"你错了"；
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
    ladder: tuple[str, ...]  # 备课时写好的这一步的提示，从浅到深
    attempts: tuple[tuple[str, str, str], ...]  # (输入, 判定, 命中的常见错误的反馈)
    shown: tuple[str, ...]  # 这一步已经给学生看过的提示
    conversation: tuple[ConversationMessage, ...]
    context: TutorContext
    final_answer: str | None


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
            student_content("题目", problem_text(data.problem))
            + f"\n当前这一步的提问：{text_of(data.step.ask)}"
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


async def hint_text(agent: TutorAgent, turn: Turn, step: ScriptStep, level: int) -> str:
    """这一级提示给学生看的文字：能现写就现写（通过检查才用），否则是备课写好的。每条都记一笔。"""
    written = (
        step.hints[min(level, len(step.hints)) - 1]
        if step.hints
        else ("想一想这一步和题目里哪个条件有关。")
    )
    source, text, reason, rejected = "written", written, _skip_reason(agent, step, level), ""
    if reason is None:
        try:
            generated, reason = await _write(agent, turn, step, level)
            if reason is None:
                source, text = "model", generated
            else:
                source, rejected = "fallback", generated
                log.info("tutor.hint rejected for %s (%s): %r", agent.id, reason, generated)
        except Exception as error:  # 提示出什么岔子都不能让学生看到报错：用写好的
            log.warning("tutor.hint fell back for %s: %r", agent.id, error)
            source, reason = "fallback", f"error: {type(error).__name__}"
    record: dict[str, Any] = {
        "resource_id": step.id,
        "level": level,
        "source": source,
        "reason": reason,
        "text": text[:300],
    }
    if rejected:
        record["rejected"] = rejected[:300]  # 只供评测和人工复核，不给学生，也不进模型输入
    if source == "model":
        record["written"] = written[:300]
    agent.hints = [*agent.hints, record][-MAX_RECORDS:]
    return text


def _skip_reason(agent: TutorAgent, step: ScriptStep, level: int) -> str | None:
    """不让模型现写的情况；返回原因，None 表示可以写。"""
    if level not in LEVELS:
        return "level"
    if agent.ledger.in_variant or agent.ledger.completed:
        return "variant"
    if agent.script.uncertain:
        return "lesson_unverified"
    if not agent.deps.harness.available(Tier.light):
        return "model_unavailable"
    if not _attempts(agent, step):
        return "no_attempts"  # 学生还没做任何作答：没有可贴合的，备课的提示立刻就能给
    return None


def _attempts(agent: TutorAgent, step: ScriptStep) -> list[Evidence]:
    """学生在这一步的真实作答；还没有时，练习入口带来的整题作答可以作参考（现出的新小问题不用它）。"""
    own = [e for e in agent.evidence if e.submitted and e.resource_id == step.id]
    if own or step.generated:
        return own[-MAX_ATTEMPTS_SHOWN:]
    return [e for e in agent.evidence if e.submitted and e.id == "practice-entry"][-1:]


def _attempt_view(step: ScriptStep, evidence: Evidence) -> tuple[str, str, str]:
    mistake = ""
    try:
        answer = STUDENT_INPUT.validate_python(evidence.input)
        found = step.mistake_for(answer)
        mistake = found.feedback if found else ""
    except ValueError:
        pass
    shown = str(
        evidence.input.get("value", evidence.input.get("text", evidence.input.get("key", "")))
    )[:200]
    if evidence.id == "practice-entry":
        shown = f"（练习里对整道题的作答）{shown}"
    return shown, evidence.verdict, mistake


async def _write(
    agent: TutorAgent, turn: Turn, step: ScriptStep, level: int
) -> tuple[str, str | None]:
    """现写一条提示：返回（模型写的文字, 不能用的原因）；原因为 None 表示可以用。"""
    attempts = _attempts(agent, step)
    shown = tuple(r["text"] for r in agent.hints if r["resource_id"] == step.id)
    data = HintInput(
        problem=agent.problem,
        step=step,
        level=level,
        ladder=tuple(step.hints),
        attempts=tuple(_attempt_view(step, e) for e in attempts),
        shown=shown[-3:],
        conversation=tuple(agent.conversation[-6:]),
        context=agent.public_context,
        final_answer=agent.script.summary.final_answer,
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
            protected=agent.protected_answers(step), public_text=visible_text(agent.problem, step)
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
    text = "\n".join([problem.stem, *(o.text for o in problem.options), text_of(step.ask)])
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
    """提示里可以出现的数：题目、这一步的提问、备课的提示阶梯、学生自己写的和命中的常见错误的反馈、
    已经给过的提示；加上 0 和 1。"""
    sources: list[Any] = [
        agent.problem.stem,
        *(o.text for o in agent.problem.options),
        text_of(data.step.ask),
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
