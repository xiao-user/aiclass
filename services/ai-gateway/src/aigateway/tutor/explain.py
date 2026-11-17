"""板书讲解（技能 `explain.script`，docs/tech/explain-agent.md）：学生主动观看时，把这道题核验过的解法
改写成边讲边写的板书，一拍一拍下发。

模型不重新解题：材料里已经有每一步的完整解答和最终答案，它只负责组织成板书（怎么拆拍、分几张卡、
话和动作怎么对上）。程序守的是 `board.py` 里的底线：结构、数字、结论、改口；板结束时保证有一拍的结论是
核验过的答案（没有就补一拍）。模型不可用 / 超时 / 一拍都没写出来，用备课里写好的解法拼一块朴素但不会错的板。
"""

from __future__ import annotations

import asyncio
import logging
import math
import re
from collections.abc import AsyncIterator
from contextlib import aclosing
from dataclasses import dataclass
from typing import TYPE_CHECKING, Any, Literal

from pydantic import BaseModel, Field

from ..education.policy import LEARNING_RULES, student_content
from ..harness import Trace
from ..harness.models.base import ChatMessage, Tier
from ..harness.objects import ItemDone, ObjectDone
from ..harness.skill import Skill
from ..protocol.problem import Problem
from ..protocol.tutor import TutorEvent
from .answers import ChoiceAnswer, ExpressionAnswer, NumberAnswer, TextAnswer, parse_student_number
from .board import MAX_BEATS, MAX_SAY, Board, Verified
from .prompts import figure_note, problem_text, subject_name, subject_note
from .quotes import ProblemQuotes
from .script import ScriptStep, TutorScript, text_of

if TYPE_CHECKING:
    from .agent import Turn, TutorAgent
    from .reply import Reply

log = logging.getLogger(__name__)

EXPLAIN_FIRST_BEAT_S = 25.0  # 第一拍最多等这么久，超过就用降级的板
EXPLAIN_STALL_S = 15.0  # 两拍之间最多隔这么久，超过就当作模型不写了
EXPLAIN_TOTAL_S = 90.0  # 整块板最多这么久
GATE_NO_LESSON = "这道题的完整讲解暂时没准备好。"

# ---------------------------------------------------------------- 输出结构


class ActDraft(BaseModel):
    do: Literal["card", "write", "highlight", "underline", "circle", "mark"] = Field(
        description="card 新开一张卡；write 在当前卡里写一行；highlight 亮起一行；"
        "underline 给一行加下划线；circle 把一行圈起来；mark 在左边的题目上标出一段原话"
    )
    at: int = Field(
        default=0,
        description="说到这一拍的话里第几个字时触发（从 0 数），让动作和话对上；不写就是一开口就触发",
    )
    card: str | None = Field(
        default=None, description="do=card：卡片编号，c1、c2……，整块板上不重复"
    )
    kind: str | None = Field(
        default=None,
        description="do=card：given 已知 / method 方法 / step 解题 / result 结论；"
        "do=write：text 文字行 / formula 公式行",
    )
    title: str | None = Field(default=None, description="do=card：卡片标题，8 个字以内，可以不写")
    line: str | None = Field(
        default=None,
        description="do=write：这一行的编号，l1、l2……，整块板上不重复；"
        "do=highlight / underline / circle：要标的那一行的编号（必须是前面已经写过的）",
    )
    content: str | None = Field(
        default=None,
        description="do=write：这一行的内容。formula 行写 LaTeX，不带 $；text 行是一句话，"
        "里面的公式写成 $...$。一行不超过 100 个字",
    )
    quote: str | None = Field(
        default=None,
        description="do=mark：一字不差地照抄题目里的一段原话（2～20 个字），要能在题目里唯一找到",
    )
    option: str | None = Field(
        default=None, description="do=mark：原话在某个选项里时，写这个选项的字母"
    )


class BeatDraft(BaseModel):
    say: str = Field(
        description="这一拍说的一句话，50 个字以内，只讲一件事；公式写成 $...$，和两边的 $ 写在同一行"
    )
    acts: list[ActDraft] = Field(
        default_factory=list, description="这句话里要发生的板书动作，最多 4 个，按发生的先后排"
    )


class ExplainScript(BaseModel):
    # 讲解目的（2026-11-15）：只是让模型先想清楚再写，不下发、不进检查点；可以为空，免得少了它整块板不算写完
    goal: str = Field(
        default="",
        description="讲解目的，先写：这块板要让学生带走的那个关键想法（为什么这样做、关键的一步凭什么成立），一句话",
    )
    beats: list[BeatDraft] = Field(
        description="整块板，8～20 拍，按讲的先后排；最后一拍是结论（result 卡）"
    )


@dataclass(frozen=True)
class ExplainInput:
    problem: Problem
    script: TutorScript
    misconceptions: tuple[str, ...] = ()  # 这个学生在这道题上暴露过的误解（最多 2 条）


INSTRUCTIONS = """\
你是一位初中老师，学生选择观看这道题的完整讲解，现在你站在黑板前，把这道题完整的做法一边讲一边写给他看。
你要写的是一块板：一拍一拍地讲，每一拍是一句话加上这句话里要发生的板书动作。

怎么写：
0. 先定讲解的目的，写进 goal（一句话）：学完这道题，他要带走的那个关键想法——为什么用这个方法、关键的一步凭什么成立。
   每一拍都为它服务，和它无关的不讲；method 卡写的就是这个想法。讲每一步都说清为什么这样做（依据哪个概念、性质或题目里的
   哪个条件），不只念操作；可以自问自答（“为什么能两边同时减 3？因为……”），问了马上答。
1. 材料里的解法是核验过的，照它讲：不要另找方法，不要在讲解里重新算，每个数都出自材料。
   不写“不对”“算错了”“重新算”“等等”“请以……为准”这类改口的话，也不向学生提问（他在这里只看，不作答）。
2. 版面：题目就摆在板的左边，学生看得见。讲到题目里的条件、数字或问句时，用 mark 在题目上标出原话，
   不要把已知条件抄到板上（要把条件翻译成式子时才写）。有方法名或关键想法就一张 method 卡；
   每个主要步骤一张 step 卡，2～5 行；最后一张 result 卡写结论。卡片和行的编号不重复，
   highlight / underline / circle 只能标前面已经写过的行。
3. 话、题目和板对上：说到题目里的哪句话，就在那一拍里 mark 它；说到板上哪一行，就在那一拍里写它或亮它；
   at 写成话里对应那个字的位置。一拍只讲一件事，say 50 个字以内；一拍写 1～2 行，最多 4 个动作。
   同一时刻只亮一行（highlight），结果用 circle 圈起来。
4. mark 的 quote 一字不差地照抄题目原话（2～20 个字），要能在题目里唯一找到：数字容易重复，带上前后的字
   （写“进价为 80 元”，不写“80”）；原话在选项里就加 option（选项字母）。mark 只在讲它的那一拍亮着，
   下一拍还在讲它就再标一次。
5. formula 行的 content 是 LaTeX，不带 $，乘号写 \\times，分数写 \\frac{}{}；text 行和 say 里的公式写成 $...$。
   一行里只写一个式子，连等号只用在纯数字的计算上（如 $80\\times0.8=64$），每一段都要算对。
6. say 会被念出来：像说话一样写，公式短一点，不写只能看不能念的一长串符号。
7. 如果材料里列出这个学生暴露过的误解，用一拍点出这种常见的错法和错在哪，语气平和，不说“你刚才错了”。
8. 最后一拍是结论：result 卡里写出最终答案，数字（或选项字母）必须就是材料里的最终答案。
9. 一块板 8～20 拍，讲清楚就好，不要重复。

先写 goal，再把整块板放在 beats 数组里。一拍的写法示例（题目是“解方程 $2x+3=11$”，只示意格式）：
{"say": "方程是 $2x+3=11$，先把 3 移到右边，两边同时减 3。", "acts": [{"do": "mark", "at": 4, "quote": "$2x+3=11$"},
 {"do": "card", "at": 14, "card": "c2", "kind": "step", "title": "移项"},
 {"do": "write", "at": 14, "line": "l3", "kind": "formula", "content": "2x=11-3"}, {"do": "highlight", "at": 22, "line": "l3"}]}
"""


def _answer_text(step: ScriptStep) -> str:
    accept = step.accept
    if isinstance(accept, ChoiceAnswer):
        texts = {c.key: c.text for c in step.awaiting.choices}
        return "、".join(
            f"{k.upper()}. {texts[k]}" if k in texts else k.upper() for k in sorted(accept.keys)
        )
    if isinstance(accept, NumberAnswer):
        return f"{accept.value:g}"
    if isinstance(accept, ExpressionAnswer):
        return accept.expression
    if isinstance(accept, TextAnswer):
        return "、".join(accept.accepted)
    return ""


def _step_material(index: int, step: ScriptStep) -> str:
    solution = step.hints[-1] if step.hints else text_of(step.on_correct)
    answer = _answer_text(step)
    return (
        f"{index}. {'【原题最终核对】' if step.final else ''}问：{text_of(step.ask)}"
        + (f"｜答案：{answer}" if answer else "")
        + f"｜完整解答：{solution or '（没有）'}"
    )


def _messages(data: ExplainInput) -> list[ChatMessage]:
    problem, script = data.problem, data.script
    summary = script.summary
    steps = "\n".join(
        _step_material(i, s) for i, s in enumerate([*script.teaching, *script.finals], 1)
    )
    mistakes = "\n".join(f"- {m}" for m in data.misconceptions) or "（没有）"
    return [
        ChatMessage.user(
            f"学科：{subject_name(problem)}（{subject_note(problem)}）\n"
            + student_content("题目", problem_text(problem))
            + (f"\n图中事实：{script.figure_facts}" if script.figure_facts else "")
            + figure_note(problem, ())
            + "\n\n核验过的解法（照它讲）："
            + f"\n{steps}"
            + f"\n最终答案：{summary.final_answer or '（见上面原题最终核对的答案）'}"
            + f"\n方法：{summary.title}：{'；'.join(summary.points)}"
            + f"\n这个学生在这道题上暴露过的误解：\n{mistakes}"
        )
    ]


EXPLAIN_SKILL = Skill[ExplainInput, ExplainScript](
    name="explain.script",
    tier=Tier.light,
    instructions=INSTRUCTIONS,
    policies=(LEARNING_RULES,),
    build_messages=_messages,
    output=ExplainScript,
    max_tokens=4000,
    temperature=0.2,
)


# ---------------------------------------------------------------- 核验过的答案、降级的板


def verified_of(script: TutorScript) -> Verified:
    """原题最终答案里能核对的部分：数、选项字母。判不了（文字答案）的为空，不核对结论。"""
    numbers: list[float] = []
    letters: set[str] = set()
    for step in script.finals:
        if isinstance(step.accept, ChoiceAnswer):
            letters |= {key.lower() for key in step.accept.keys}
        elif isinstance(step.accept, NumberAnswer):
            numbers.append(step.accept.value)
    for raw in script.summary.final_values:
        value = parse_student_number(str(raw))
        if value is not None and not any(math.isclose(value, n, rel_tol=1e-9) for n in numbers):
            numbers.append(value)
    return Verified(tuple(numbers), frozenset(letters))


def conclusion_beat(final_answer: str) -> dict[str, Any]:
    """程序写的结论：话是“所以，答案……”，结论卡一行，圈起来。"""
    short = len(final_answer) <= 60
    return {
        "type": "beat",
        "say": f"所以，{final_answer}。" if short else "所以，最终的答案就在这一行。",
        "acts": [
            {"do": "card", "at": 0, "card": "end-c", "kind": "result", "title": "结论"},
            {"do": "write", "at": 0, "line": "end-l", "kind": "text", "content": final_answer},
            {"do": "circle", "at": 0, "line": "end-l"},
        ],
    }


def fallback_beats(script: TutorScript) -> list[dict[str, Any]]:
    """不调模型的板：每个检查点一张解题卡，把它的完整解答按句拆成拍（每句写成一行并亮起），
    最后是结论。内容都来自核验过的备课，朴素但不会错。"""
    beats: list[dict[str, Any]] = []
    number = 0
    for step in [*script.teaching, *script.finals]:
        solution = step.hints[-1] if step.hints else text_of(step.on_correct)
        pieces = _pieces(solution)
        if not pieces:
            continue
        number += 1
        for j, piece in enumerate(pieces):
            line = f"f{number}-{j}"
            acts: list[dict[str, Any]] = []
            if j == 0:
                acts.append(
                    {
                        "do": "card",
                        "at": 0,
                        "card": f"f{number}",
                        "kind": "step",
                        "title": f"第 {number} 步",
                    }
                )
            acts.append({"do": "write", "at": 0, "line": line, "kind": "text", "content": piece})
            acts.append({"do": "highlight", "at": 0, "line": line})
            beats.append({"type": "beat", "say": piece, "acts": acts})
    del beats[MAX_BEATS - 1 :]
    if script.summary.final_answer:
        beats.append(conclusion_beat(script.summary.final_answer))
    return beats


_SENTENCE = re.compile(r"[^。；！？\n]+[。；！？]?")


def _pieces(text: str, limit: int = MAX_SAY) -> list[str]:
    """一段解答拆成一拍一句；太长的句子在逗号处再拆，实在没有逗号就整句留着。"""
    out: list[str] = []
    for found in _SENTENCE.finditer(text):
        sentence = found.group(0).strip()
        if not sentence:
            continue
        while len(sentence) > limit:
            cut = max(sentence.rfind("，", 0, limit), sentence.rfind(",", 0, limit))
            if cut <= 0:
                break
            out.append(sentence[: cut + 1])
            sentence = sentence[cut + 1 :].strip()
        if sentence:
            out.append(sentence)
    return out


# ---------------------------------------------------------------- 一次讲解


def misconceptions_hit(agent: TutorAgent) -> tuple[str, ...]:
    """学生在这道题上答错时命中的误解（最多 2 条，按出现的先后）。"""
    found: list[str] = []
    for item in agent.evidence:
        mistake = agent.script.misconception(item.misconception)
        if mistake is not None and item.verdict != "correct" and mistake.description not in found:
            found.append(mistake.description)
    return tuple(found[:2])


def gate(agent: TutorAgent) -> str | None:
    """这个命令现在能不能用；不能就返回要对学生说的话。"""
    if not agent.script.can_solve or not agent.script.finals:
        return GATE_NO_LESSON
    return None


async def generate(agent: TutorAgent, turn: Turn, reply: Reply) -> AsyncIterator[TutorEvent]:
    """第一次讲解：模型写一拍就收一拍、发一拍；收完保证结论；写不出来就用降级的板。
    讲完整块（模型正常写完）才记成“讲过了”，下次再点直接重放。"""
    trace = Trace(EXPLAIN_SKILL.name, session_id=agent.id)
    board = Board(
        verified=verified_of(agent.script),
        blocked=agent.deps.blocked,
        quotes=ProblemQuotes(agent.problem),
    )
    sent: list[dict[str, Any]] = []
    finished = False
    for event in reply.start():
        yield event
    stream = agent.deps.harness.stream_object(
        EXPLAIN_SKILL,
        ExplainInput(agent.problem, agent.script, misconceptions_hit(agent)),
        stream_items=("beats",),
        trace=trace,
        settle_usage=True,  # 收完拍就关流；剩下的部分后台读完，让这次调用记上用量
    )
    loop = asyncio.get_running_loop()
    started = loop.time()
    index = 0
    async with aclosing(stream) as source:
        events = aiter(source)
        while not board.full:
            limit = EXPLAIN_FIRST_BEAT_S if not sent else EXPLAIN_STALL_S
            limit = max(0.1, min(limit, started + EXPLAIN_TOTAL_S - loop.time()))
            try:
                event = await asyncio.wait_for(anext(events), limit)
            except StopAsyncIteration:
                break  # 没有收到对象的结尾就断了：不算写完
            except Exception as error:
                log.warning("explain.script ended early for %s: %r", agent.id, error)
                break
            if turn.cancelled:
                return
            if isinstance(event, ObjectDone):
                finished = True
                break
            if not (isinstance(event, ItemDone) and event.key == "beats"):
                continue
            admission = board.admit(event.value)
            if admission.beat is None:
                trace.event("beat", "dropped", index=index, reason="; ".join(admission.notes))
            elif admission.notes:
                trace.event("beat", "acts_dropped", index=index, reason="; ".join(admission.notes))
            index += 1
            if admission.beat is not None:
                beat = {"type": "beat", **admission.beat}
                if not sent:
                    # 第一拍下发的时刻（explain-agent.md 第 8 节的门槛）
                    trace.event("step", "first_beat")
                sent.append(beat)
                for out in reply.block(beat):
                    yield out
    finished = finished or board.full
    trace.finish("ok" if finished else "partial")
    summary = agent.script.summary
    if not sent:
        # 一拍都没有：整块用降级的板（结论已经在里面）
        for beat in fallback_beats(agent.script):
            sent.append(beat)
            for out in reply.block(beat):
                yield out
    elif (
        summary.final_answer and not board.confirmed and (board.verified.checkable or not finished)
    ):
        # 没有一拍的结论对得上核验过的答案（或者答案判不了、板又没写完）：程序补一拍结论
        beat = conclusion_beat(summary.final_answer)
        sent.append(beat)
        for out in reply.block(beat):
            yield out
    # 模型正常写完的才记成讲过了；降级的、写到一半断了的，下次再点重新生成
    agent.explanation = sent if finished and index > 0 else []
    agent.explained = bool(agent.explanation)


def replay(agent: TutorAgent, reply: Reply) -> list[TutorEvent]:
    events: list[TutorEvent] = []
    for beat in agent.explanation:
        events.extend(reply.block(beat))
    return events
