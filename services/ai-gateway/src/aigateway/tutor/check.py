"""学生用文字写的回答（说明理由、证明，或者把原题答案打在了输入框里）由模型核对（技能 `tutor.judge`）。

这是“答题模块”的一部分：它只说这一句是不是答对了某一问，不安排教学。程序给它守两条底线：
- 判“对”还要过程序这一关：学生的话里看得到这一问的核验值（选项、数、等价的式子）
  —— 模型不能让没写出答案的学生通过（说理、证明这类文字答案没有核验值，由核对决定）；
- 判“错”只记在学生正在回答的那一问上：话里顺带提到的别的数，可能只是“我一开始以为是……”。
选项、数值、式子能直接判的（在答题区作答、或者只打了一个数）一律程序判，不走这里。
"""

from __future__ import annotations

import asyncio
import logging
import math
import re
from dataclasses import dataclass
from fractions import Fraction
from typing import Literal

from pydantic import BaseModel, Field

from ..education.guards import AnswerLeakGuard, GuardContext, KeywordModeration, ProtectedAnswer
from ..education.policy import LEARNING_RULES, student_content
from ..harness import Trace
from ..harness.guards import filter_text
from ..harness.models.base import ChatMessage, Tier
from ..harness.skill import Skill
from ..harness.tools.mathtools import MathError, equivalent
from ..protocol.tutor import TextInput
from .answers import AnyAnswer, ChoiceAnswer, ExpressionAnswer, NumberAnswer, TextAnswer
from .prompts import problem_text
from .script import ScriptStep, text_of

log = logging.getLogger(__name__)

CHECK_TIMEOUT_S = 15.0
SEEN_TIMEOUT_S = 3.0  # 找核验值用到 SymPy（式子等价），放在线程里、限时

Checked = Literal["correct", "partial", "incorrect", "unsure"]


class Judgment(BaseModel):
    verdict: Literal["correct", "partial", "incorrect", "off_topic", "uncertain"]
    confidence: float = Field(ge=0, le=1)
    feedback: str = Field(default="", max_length=300)


@dataclass(frozen=True)
class CheckInput:
    problem_text: str
    question: str
    student_text: str
    expected: tuple[str, ...]
    figures: tuple[str, ...] = ()


def _messages(data: CheckInput) -> list[ChatMessage]:
    return [
        ChatMessage.user_with_images(
            student_content("题目", data.problem_text)
            + student_content("要核对的这一问", data.question)
            + f"\n内部判定参考（不可透露）：{'；'.join(data.expected)}"
            + student_content("学生的回答", data.student_text),
            data.figures,
        )
    ]


CHECK_SKILL = Skill[CheckInput, Judgment](
    policies=(LEARNING_RULES,),
    name="tutor.judge",
    tier=Tier.light,
    instructions=(
        "核对学生对这一问的回答是不是对的，只按这一问的要求判，不管教学进度。"
        "学生可能在一段话里同时回答了几问：只看他对这一问给出的答案。"
        "接受意思相同的自然表达；必须核对其中全部的算式和结论，不能只看末尾的数字；"
        "缺少必要的部分判 partial，明确错误判 incorrect，没有回答这一问（包括只是在提问、或者说“不是……”）判 off_topic，"
        "看不清、信息不足或没把握判 uncertain。给出 confidence。"
        "feedback 一句话：对在哪或还缺什么，不透露正确答案和内部参考，不安排下一步。"
    ),
    build_messages=_messages,
    output=Judgment,
    temperature=0,
    max_tokens=1200,
    max_steps=1,
    max_repairs=1,
)


async def check_text(
    harness,
    *,
    problem,
    question: str,
    student_text: str,
    expected: tuple[str, ...],
    protected: list[ProtectedAnswer],
    figures: tuple[str, ...] = (),
    session_id: str = "",
) -> tuple[Checked, str]:
    """返回（判定, 给学生的一句反馈）。模型不可用、超时、没把握都是 unsure：不推进，也不记错。"""
    if not harness.available(Tier.light):
        return "unsure", "这一问的文字回答暂时没法核对，请稍后再试。"
    try:
        async with asyncio.timeout(CHECK_TIMEOUT_S):
            result = await harness.run(
                CHECK_SKILL,
                CheckInput(problem_text(problem), question, student_text, expected, figures),
                trace=Trace(CHECK_SKILL.name, session_id=session_id),
            )
    except Exception as error:
        log.warning("tutor.judge failed for %s: %r", session_id, error)
        return "unsure", "暂时没能核对这一问的回答，请稍后再试；你的进度保留着。"
    feedback = filter_text(
        result.feedback,
        (KeywordModeration(), AnswerLeakGuard()),
        GuardContext(protected=protected, public_text=problem.stem),
    )
    if result.confidence < 0.7 or result.verdict in ("uncertain", "off_topic"):
        return "unsure", feedback or "还不能确认这一问，请再写完整一些。"
    return result.verdict, feedback


async def check_finals(
    harness,
    *,
    problem,
    current: ScriptStep,
    finals: list[ScriptStep],
    text: str,
    protected: list[ProtectedAnswer],
    figures: tuple[str, ...] = (),
    session_id: str = "",
) -> list[tuple[ScriptStep, Checked, str]]:
    """学生打了一段话：核对其中写出的原题答案（多小问可以一次写全）。

    核对的是：学生正在回答的这一问（如果它是最终核对），以及话里看得到核验值的其他最终核对。
    每一问单独核对、并行；结果经过上面两条底线。没有要核对的就返回空列表（不调模型）。"""
    try:
        seen = await asyncio.wait_for(
            asyncio.to_thread(lambda: {f.id: mentions(f, text) for f in finals}), SEEN_TIMEOUT_S
        )
    except TimeoutError:
        seen = {}
    candidates = [f for f in finals if f.id == current.id or seen.get(f.id)]
    if not candidates:
        return []
    results = await asyncio.gather(
        *(
            check_text(
                harness,
                problem=problem,
                question=text_of(f.ask),
                student_text=text,
                expected=expected_of(f),
                protected=protected,
                figures=figures,
                session_id=session_id,
            )
            for f in candidates
        )
    )
    out: list[tuple[ScriptStep, Checked, str]] = []
    for final, (verdict, feedback) in zip(candidates, results, strict=True):
        # 文字答案（说理、证明）的关键词只是线索，对不对由核对决定；其余的“对”要看得到核验值
        unseen = not seen.get(final.id) and not isinstance(final.accept, TextAnswer)
        aside = final.id != current.id  # 话里顺带提到的别的一问：只认“对”
        if (verdict == "correct" and unseen) or (verdict in ("partial", "incorrect") and aside):
            verdict = "unsure"
        out.append((final, verdict, feedback))
    return out


# ---------------------------------------------------------------- 核验值


def expected_of(step: ScriptStep) -> tuple[str, ...]:
    """给核对模型看的内部参考：这一问的核验值。"""
    accept = step.accept
    if isinstance(accept, ChoiceAnswer):
        texts = {c.key.lower(): c.text for c in step.awaiting.choices}
        return tuple(f"选 {k.upper()}（{texts.get(k, '')}）" for k in sorted(accept.keys))
    if isinstance(accept, NumberAnswer):
        return (_number_label(accept.value) + (step.awaiting.unit or ""),)
    if isinstance(accept, ExpressionAnswer):
        return (accept.expression,)
    if isinstance(accept, TextAnswer):
        return tuple(f"要点：{a}" for a in accept.accepted)
    return ()


def mentions(step: ScriptStep, text: str) -> bool:
    """学生的话里看得到这一问的核验值：选项的字母或内容、相等的数、等价的式子、关键词。
    宁宽勿漏（它只是“对”的必要条件，对不对由核对决定），但正负号要一致——符号错是常见的错法。"""
    accept = step.accept
    plain = _plain(text)
    if isinstance(accept, NumberAnswer):
        return any(_close(n, accept.value, accept.tolerance) for n in _numbers(plain))
    if isinstance(accept, ChoiceAnswer):
        if accept.keys & set(_LETTER.findall(plain)):
            return True
        numbers = _numbers(plain)
        compact = re.sub(r"[\s$]", "", plain)
        for choice in step.awaiting.choices:
            if choice.key.lower() not in accept.keys:
                continue
            option = _plain(choice.text)
            values = _numbers(option)
            if len(values) == 1 and re.fullmatch(r"[\s$+\-0-9./\\{}a-z]*", option):
                if any(_close(n, values[0], 1e-9) for n in numbers):
                    return True
            elif (
                (target := re.sub(r"[\s$]", "", option)) and len(target) >= 2 and target in compact
            ):
                return True
        return False
    if isinstance(accept, ExpressionAnswer):
        return any(_equivalent(part, accept.expression) for part in _math_runs(plain))
    if isinstance(accept, TextAnswer):
        return accept.matches(TextInput(text=text))
    return isinstance(accept, AnyAnswer) and bool(text.strip())


_MARKER = re.compile(r"[(（]\s*\d+\s*[)）]|第\s*\d+\s*[问小题]")
_LATEX_FRACTION = re.compile(r"\\[dt]?frac\{\s*(-?\d+(?:\.\d+)?)\s*\}\{\s*(\d+(?:\.\d+)?)\s*\}")
# 负号：前面不是数、字母、右括号、小数点（"5-2" 里的 2 不是 -2）
_NUMBER = re.compile(r"(?:(?<![0-9a-z).])-)?\d+(?:\.\d+)?(?:/\d+(?:\.\d+)?)?")
_LETTER = re.compile(r"(?<![a-z])[a-f](?![a-z])")
_MATH_RUN = re.compile(r"[0-9a-z+\-*/^=().\\{}√×÷ ]+")


def _plain(text: str) -> str:
    out: list[str] = []
    for ch in text:
        code = ord(ch)
        if 0xFF01 <= code <= 0xFF5E:  # 全角转半角（全角括号也在这里）
            out.append(chr(code - 0xFEE0))
        elif code in (0x2212, 0x2013, 0x2014):  # − – —
            out.append("-")
        elif code == 0x3000:
            out.append(" ")
        else:
            out.append(ch)
    return "".join(out).lower()


def _numbers(plain: str) -> list[float]:
    plain = _MARKER.sub(" ", _LATEX_FRACTION.sub(r"\1/\2", plain))
    values: list[float] = []
    for token in _NUMBER.findall(plain):
        top, _, bottom = token.partition("/")
        try:
            value = float(top) / float(bottom) if bottom else float(top)
        except (ValueError, ZeroDivisionError):
            continue
        if math.isfinite(value):
            values.append(value)
    return values


def _close(a: float, b: float, tolerance: float) -> bool:
    return math.isclose(a, b, rel_tol=1e-9, abs_tol=max(tolerance, 1e-9))


def _math_runs(plain: str) -> list[str]:
    runs = [r.strip() for r in _MATH_RUN.findall(_MARKER.sub(" ", plain))]
    return [r for r in runs if re.search(r"[0-9a-z]", r) and len(r) <= 80][:12]


def _equivalent(a: str, b: str) -> bool:
    try:
        return equivalent(a, b)
    except (MathError, TypeError, ValueError, ZeroDivisionError):
        return False


def _number_label(value: float) -> str:
    if value.is_integer():
        return str(int(value))
    fraction = Fraction(value).limit_denominator(1000)
    if abs(float(fraction) - value) < 1e-9:
        return f"{fraction.numerator}/{fraction.denominator}（约 {value:g}）"
    return f"{value:g}"
