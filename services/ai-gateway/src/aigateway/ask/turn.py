"""答疑的一回合（技能 `ask.turn`）：读学生的话、聚焦知识点、诊断、追问或小题（或转讲题）、讲解、下一步，
一次调用、边生成边下发（docs/tech/ask-agent.md 第 4 节）。

模型只提出建议；程序守几条立刻能判的底线（第 5 节）：
- 转讲题那一轮只下发程序写的固定一句和卡片，模型写的话不发；带走的题必须出自学生的原话
- 讲解、追问、小题过守卫：内容审核、讲解不写问句、防泄露（学生带来的式子的结果、还没答的小题答案）
- 小题的对错只由程序判；小题、追问、编号、卡片过结构检查，没过、学生还没看到时告诉它原因，重新决定一次
出题和讲解的质量写在生成规则里（指引、ASK_QUESTION_RULES），没有事后的模型审核。

一回合的节奏和带练的 tutor.decide 一样：模型按 read → focus → diagnosis → move → ask → message → next_step
→ reason 的顺序写，这里边读边做：读到判定就发反馈块；下一问定下来（过了底线）就开始下发讲解；
讲解说完摆出这一问；「下一步」卡片随后；reason 只记账。
"""

from __future__ import annotations

import asyncio
import logging
from collections.abc import AsyncIterator
from contextlib import aclosing
from dataclasses import dataclass
from enum import Enum, auto
from typing import TYPE_CHECKING, Annotated, Any, Literal

from pydantic import BaseModel, Field, TypeAdapter, ValidationError

from ..education.guards import AnswerLeakGuard, GuardContext, KeywordModeration, NoQuestionGuard
from ..education.policy import (
    ANSWER_MODE_RULES,
    ASK_QUESTION_RULES,
    LEARNING_RULES,
    student_content,
)
from ..harness import Trace
from ..harness.guards import SentenceFilter
from ..harness.models.base import ChatMessage, Tier
from ..harness.objects import FieldDelta, FieldDone, FieldStarted, ObjectDone, ObjectEvent
from ..harness.skill import Skill
from ..protocol.tutor import TutorEvent
from ..tutor.authoring import PlannedStep
from ..tutor.prompts import conversation_text
from ..tutor.script import ScriptStep
from .reply import text_block

if TYPE_CHECKING:
    from .agent import AskAgent, AskTurn
    from .reply import AskReply

log = logging.getLogger(__name__)

MAX_CHECKS = 6  # 一个会话最多出几道小题
DECISION_TIMEOUT_S = 20.0  # 下一问定下来之前最多等这么久（同带练）
MESSAGE_STALL_S = 10.0  # 讲解两个片段之间最多隔这么久
NEXT_STEP_GRACE_S = 4.0  # 讲解说完以后，等「下一步」卡片最多这么久（两个事件之间）
TAIL_GRACE_S = 1.5  # 卡片之后，等 reason 最多这么久（只供记账）
MOVES = ("clarify", "diagnose", "explain", "wrap_up", "handoff")
# 转讲题那一轮学生看到的话：程序写，模型这一轮写的讲解不发
HANDOFF_TUTOR = "这是一道具体的题，我们用讲题一步一步做，你自己把它做出来。"
HANDOFF_CAPTURE = "这是一道具体的题。把它拍下来，我们用讲题一步一步做，你自己把它做出来。"

# ---------------------------------------------------------------- 输出结构


class AskReading(BaseModel):
    kind: Literal["answer", "question", "problem", "other"] = Field(
        description="answer：在答你正在等的那道小题；question：提了问题或追问；problem：带来一道具体的题；other：别的话"
    )
    verdict: Literal["correct", "partial", "incorrect", "unsure"] | None = Field(
        default=None, description="kind=answer 时的判定；没把握写 unsure"
    )


class AskFocus(BaseModel):
    kp: str = Field(description="章的编号（目录每行开头的那个）")
    skill: str | None = Field(
        default=None, description="细则的短编号（目录里冒号后面的英文名）；不确定写 null"
    )


class AskDiagnosis(BaseModel):
    kind: Literal["misconception", "prerequisite", "curiosity", "method"] = Field(
        description="misconception 误解 / prerequisite 缺前置 / curiosity 只是想知道为什么 / method 学习方法"
    )
    note: str = Field(default="", max_length=120, description="一句话写清你的判断，60 字以内")
    status: Literal["suspected", "confirmed", "ruled_out", "repaired"]


class ClarifyAsk(BaseModel):
    kind: Literal["clarify"]
    question: str = Field(description="追问的问题，只问一件事，写明“选一个最像你的情况”")
    choices: list[str] = Field(
        description="3～4 个选项，每个是一种常见的情形，40 字以内；没有对错，纯内容不带字母"
    )


class CheckAsk(BaseModel):
    kind: Literal["check"]
    step: PlannedStep = Field(description="一道程序能判的小题")


class HandoffProblem(BaseModel):
    stem: str = Field(
        description="题干：照抄学生的话，可以去掉“怎么做”“帮我看看”这类求助的话；不改、不补、不算；"
        "选择题的选项不写在这里"
    )
    options: list[str] = Field(
        default_factory=list, description="选择题的选项，照抄，纯内容不带字母；不是选择题写 []"
    )
    type: Literal["choice", "fill", "solve"] = Field(
        default="solve", description="choice 选择题 / fill 填空题 / solve 解答题"
    )


class HandoffAsk(BaseModel):
    kind: Literal["handoff"]
    problem: HandoffProblem | None = Field(
        default=None, description="题打全了照抄进来；没打全（“第 5 题怎么做”）写 null"
    )


NextAsk = Annotated[ClarifyAsk | CheckAsk | HandoffAsk, Field(discriminator="kind")]
NEXT_ASK = TypeAdapter(NextAsk)


class NextStepOffer(BaseModel):
    action: Literal["practice_kp", "open_mistakes"] = Field(
        description="practice_kp：练这一章或其中一个细则；open_mistakes：去错题本重做这一章的错题"
    )
    kp: str = Field(description="章的编号")
    skill: str | None = Field(default=None, description="practice_kp 时可以写一个细则的短编号")


class AskDecision(BaseModel):
    """一回合的决定。字段顺序就是模型写的顺序，也是程序读的顺序。"""

    read: AskReading | None = Field(
        default=None, description="只有本轮写着“需要你读学生的话：是”时才写"
    )
    focus: AskFocus | None = None
    diagnosis: AskDiagnosis | None = None
    move: Literal["clarify", "diagnose", "explain", "wrap_up", "handoff"]
    ask: NextAsk | None = Field(default=None, description="下一问；没有写 null")
    message: str = Field(default="", max_length=700)
    next_step: NextStepOffer | None = None
    reason: str = Field(default="", max_length=120, description="一句内部依据，写在最后")


# ---------------------------------------------------------------- 输入


@dataclass(frozen=True)
class AskObservation:
    """这一轮发生了什么：给模型的描述，以及程序已经做了什么。"""

    kind: Literal["start", "answered", "chose", "said", "command", "closed"]
    text: str  # 给模型看的一句描述（学生写的部分已经包好）
    shown: str = ""  # 这一轮已经显示给学生的反馈
    read: bool = False  # 要模型读学生的话


INSTRUCTIONS = """\
你是一位经验丰富的初中数学老师。学生主动来问一个问题——不是在做某一道题。目标：弄清他真正卡在哪个概念或前置，用最少的话讲清楚，让他自己用一下，最后给他一个马上能做的下一步。
你手里有：知识点目录（每行一章：章的编号、名字，冒号后面是这一章的细则，短编号 + 名字）、聚焦的细则（说明、常见易错、先学、易混）、他的学情快照（各章的状态和掌握度、错题本里每章错了几道和错因）、你出过的追问和小题和他的回答、你之前的诊断、最近的对话。
怎么做：
1. 先弄清他问什么。一眼能看出是哪个知识点、要的是道理还是做法，就直接往下走；看不出来才追问一次（move=clarify，ask 用 clarify：一个问题 + 3～4 个选项，选项是常见的几种情形，问题里写明“选一个最像你的情况”；他问“这类题”而没说哪类时，选项用他错题本里错得最多的几章）。不连着追问两次。
2. 有假设再讲。对照常见易错和他的学情，想出最可能的卡点（一个误解，或缺了哪个前置）。能用一道小题区分时，先用小题验证（move=diagnose，ask 用 check，干扰项就是那个误解会选的答案），不要一上来讲一大段。最多连着两道诊断小题。
3. 讲（move=explain）：一次只讲一件事，从他够得着的地方讲起——缺前置就先补前置的那一点；问“为什么”就给道理（规律、数轴、面积、生活里的例子、反例），不要只把规则再说一遍；问做法也讲清每一步凭什么，不只列步骤（知其然，也知其所以然）。用你自己的小例子，不用他作业里的数。讲之前自己先算一遍：举的例子、移项的结果、方程有没有解，都要算对；化到矛盾（例如 0=−2）就是无解，不要为了把故事讲圆编出一个根。
4. 讲完让他用一下：出一道更小、程序能判的小题（ask 用 check）。答对了就收住；答错了换一种讲法，不重复同一段话。
5. 收尾（move=wrap_up）：一两句说清这次弄懂了什么、下次怎么用；next_step 给一个下一步：practice_kp（练这一章或其中一个细则），或 open_mistakes（他错题本里这一章有错题时，去重做）。
6. 边界：
   - 他带来一道具体的题（有具体的数或式子要一个结果，或者“第几题怎么做”）：不在这里讲，也不算。move=handoff，ask 用 handoff：题打全了就把题照抄进 problem，没打全写 null。message 写空字符串。
   - 要你直接给答案：他带着具体的题，就转讲题；没带题（只说“直接告诉我答案”），不转讲题，给一道很小的题把他拉回来，不讲大道理。
   - 数学以外学科的知识问题：一句话说明目前只能答数学；学习方法（怎么复习、怎么整理错题、怎么安排时间）可以答。
   - 说自己学不好、不想学：先认同，再给一个很小、马上能做的下一步，不说教。
   - 与学习无关的话：温和地拉回来。
   - 没把握的数学：直说“这个我不太确定，建议问问老师”，不要硬讲。
7. 对错只由答题模块判：他答完小题，反馈卡已经告诉他对错，message 里不复述他的答案、不说“对了 / 不对”。不宣称“已掌握”，不说“加入错题本”“安排复习”。
每一轮按顺序写这些字段：
- read：只有本轮写着“需要你读学生的话：是”时才写，否则写 null。kind 判断他这句话是什么；在答小题时给 verdict（correct / partial / incorrect，没把握写 unsure）。
- focus：在讲哪一章、哪个细则：kp 写章的编号，skill 写细则的短编号（不确定写 null）。只能用目录里的编号；还不知道是哪一章，整个 focus 写 null。
- diagnosis：你现在的判断。没有线索写 null。
- move：clarify / diagnose / explain / wrap_up / handoff。
- ask：下一问，没有写 null。clarify 配 move=clarify；check 配 move=diagnose（讲之前验证）或 move=explain（讲完让他用一下）；handoff 配 move=handoff；move=wrap_up 时写 null。
  小题（check 的 step）是完整的一问：hints 写两句简短的提示（字符串数组，从浅到深，他说不懂时你可以参考），answer.value 必填，选择题填正确选项的 key。
- message：给学生的话，一到五句，直接说内容；式子写成 $…$ 或 $$…$$。不写问句（问题只在 ask 里），不写你出的小题的答案，不提“下面的按钮”。move=handoff 时写空字符串。公式和两边的 $ 写在同一行，不要在 $ 后面换行；\\sqrt、\\pm 这些命令别拼错。
- next_step：只在收尾（move=wrap_up）时给一个，其余时候写 null。
- reason：一句内部依据，30 字以内，写在最后。"""

_STATUS = {
    "not_started": "未学",
    "learning": "学习中",
    "solid": "有把握",
    "mastered": "已掌握",
    "due_review": "该复习了",
    "stuck": "卡点",
}
_CAUSES = {
    "misread": "审题不清",
    "concept": "概念不清",
    "method": "方法不会",
    "calculation": "计算失误",
    "careless": "粗心",
}


def _answer_label(step: ScriptStep) -> str:
    values = step.accept.protected_values()
    keys = getattr(step.accept, "keys", None)
    if keys:
        return "、".join(sorted(keys)) + ("（" + "、".join(values) + "）" if values else "")
    return "、".join(values) or "（文字作答）"


def _ask_line(ask_id: str, record: dict) -> str:
    if record["kind"] == "clarify":
        choices = "；".join(f"{chr(97 + i).upper()}. {c}" for i, c in enumerate(record["choices"]))
        answer = record.get("answer")
        return f"- {ask_id} 追问：{record['question']}（选项：{choices}）｜他的回答：{answer or '还没回答'}"
    step = ScriptStep.from_json(record["step"])
    answer = record.get("answer")
    return f"- {ask_id} 小题：{step.question}｜答案（内部）：{_answer_label(step)}" + (
        f"｜他答：{answer}｜判定：{record.get('verdict')}" if answer else "｜还没答"
    )


def _learning(agent: AskAgent) -> str:
    context, catalog = agent.context, agent.deps.catalog
    states = {s.knowledge_point_id: s for s in context.knowledge_states}

    def line(node: str) -> str:
        state = states.get(node)
        if state is None:
            return f"{node} {catalog.name(node)}：没有记录"
        status = _STATUS.get(state.status.value, "") if state.status else ""
        return (
            f"{node} {catalog.name(node)}：{status + ' ' if status else ''}"
            f"掌握 {state.mastery:.0%}（{state.evidence_count:g} 次作答）"
        )

    lines = [f"年级 {context.grade.value}，教材 {context.textbook.value}。"]
    kp = agent.focus_kp
    if kp is not None:
        lines.append("聚焦的章：" + line(kp))
        ancestors = catalog.ancestors(kp)
        if ancestors:
            lines.append("它的前置：" + "；".join(line(a) for a in ancestors))
        weakest = catalog.weakest_prerequisite(kp, states)
        if weakest:
            lines.append(f"最弱的前置：{weakest} {catalog.name(weakest)}")
    else:
        groups: dict[str, list[str]] = {}
        for state in context.knowledge_states:
            label = _STATUS.get(state.status.value, "有记录") if state.status else "有记录"
            groups.setdefault(label, []).append(
                f"{state.knowledge_point_id} {catalog.name(state.knowledge_point_id)} {state.mastery:.0%}"
            )
        lines += [f"{label}：" + "、".join(items) for label, items in groups.items()]
        if not groups:
            lines.append("各章都还没有作答记录。")
    mistakes = sorted(context.mistakes, key=lambda m: -m.count)[:5]
    if mistakes:
        lines.append(
            "错题本（还没掌握的）："
            + "；".join(
                f"{m.knowledge_point_id} {catalog.name(m.knowledge_point_id)} {m.count} 道"
                + (
                    "（"
                    + "、".join(
                        f"{_CAUSES.get(c.value, c.value)} {n}" for c, n in m.causes.items() if n
                    )
                    + "）"
                    if m.causes
                    else ""
                )
                for m in mistakes
            )
        )
    else:
        lines.append("错题本里没有还没掌握的错题。")
    lines.append("只用来定假设和步子大小：不把没有记录当成不会，不据此判对错。")
    return student_content("学情（设备上的快照）", "\n".join(lines))


@dataclass(frozen=True)
class AskTurnInput:
    agent: AskAgent
    observation: AskObservation
    last: bool  # 这是会话的最后一轮


def _messages(data: AskTurnInput) -> list[ChatMessage]:
    agent, observation = data.agent, data.observation
    catalog = agent.deps.catalog
    focus = ""
    if agent.focus_skill is not None:
        focus = "\n\n聚焦的细则：\n" + catalog.detail(agent.focus_skill)
    elif agent.focus_kp is not None:
        names = "、".join(f"{s.short_id} {s.name}" for s in catalog.skills_of(agent.focus_kp))
        focus = f"\n\n聚焦的章：{agent.focus_kp} {catalog.name(agent.focus_kp)}；它的细则：{names}"
    asks = "\n".join(_ask_line(i, r) for i, r in agent.asks.items()) or "（还没有）"
    pending = agent.asks.get(agent.pending) if agent.pending else None
    diagnosed = agent.diagnosis[-1] if agent.diagnosis else None
    left = agent.turns_left
    selection = agent.context.selection
    selected = ""
    if selection is not None:
        selected = (
            "\n学生圈选的焦点（优先解释这个局部；上下文仅用于理解，缺条件就澄清）：\n"
            + student_content("圈选转写", selection.text)
            + "\n"
            + student_content("原题及已显示的背景", selection.context_text)
        )
    return [
        ChatMessage.user(
            "知识点目录：\n"
            + catalog.outline
            + "\n\n"
            + student_content("学生的第一个问题", agent.question)
            + selected
            + student_content("原题公开材料", agent.context.material)
            + focus
            + "\n\n"
            + _learning(agent)
            + "\n"
            + student_content("你出过的追问和小题、他的回答", asks)
            + "\n你之前的诊断："
            + (
                f"{diagnosed['kind']}，{diagnosed['status']}：{diagnosed.get('note') or ''}"
                if diagnosed
                else "（还没有）"
            )
            + "\n"
            + conversation_text(agent.conversation[-8:])
            + f"\n本轮发生了什么：{observation.text}"
            + f"\n本轮已经显示：{observation.shown or '（还没有）'}"
            + f"\n需要你读学生的话：{'是' if observation.read else '否'}"
            + f"\n正在等他回答的：{agent.pending + ('（追问）' if pending and pending['kind'] == 'clarify' else '（小题）') if pending else '（没有）'}"
            + f"\n还可以出的小题：{max(0, MAX_CHECKS - agent.checks_used)} 道；这个会话还剩 {left} 轮"
            + ("\n这是最后一轮：收住（move=wrap_up），给一个下一步。" if data.last else "")
        )
    ]


ASK_SKILL = Skill[AskTurnInput, AskDecision](
    name="ask.turn",
    tier=Tier.light,
    instructions=INSTRUCTIONS,
    build_messages=_messages,
    output=AskDecision,
    policies=(LEARNING_RULES, ANSWER_MODE_RULES, ASK_QUESTION_RULES),
    max_tokens=1800,
    temperature=0.3,
)


# ---------------------------------------------------------------- 一回合


class Fallback(Exception):
    """下一问还没定下来就出了问题：这一轮走降级。`retry` 是告诉模型哪里不行的一句话（只有提议没过底线时才有），
    学生还什么都没看到时，Agent 拿着它重新决定一次。"""

    def __init__(self, reason: str, retry: str | None = None) -> None:
        super().__init__(reason)
        self.retry = retry


@dataclass(frozen=True)
class PlannedAsk:
    """过了底线的下一问。"""

    kind: Literal["clarify", "check", "handoff", "none"]
    question: str = ""
    choices: tuple[str, ...] = ()
    step: ScriptStep | None = None
    blocks: tuple[dict, ...] = ()  # 转讲题：固定的一句和卡片
    problem: Any = None  # 转讲题带走的题（Problem）；None 是请他拍下来


NO_ASK = PlannedAsk("none")


class _Phase(Enum):
    WAITING = auto()  # 下一问还没定下来
    MESSAGE = auto()  # 讲解正在一句一句下发
    TAIL = auto()  # 讲解说完了，只剩卡片和记账用的 reason


class AskStream:
    """一次流式决定。`events()` 产出这一轮剩下的事件（直到 turn_completed）。"""

    def __init__(
        self,
        agent: AskAgent,
        turn: AskTurn,
        reply: AskReply,
        observation: AskObservation,
        *,
        last: bool,
    ) -> None:
        self.agent, self.turn, self.reply, self.observation = agent, turn, reply, observation
        self.last = last
        self.trace = Trace(ASK_SKILL.name, session_id=agent.id)
        self.fields: dict[str, Any] = {}
        self.phase = _Phase.WAITING
        self.held: list[str] = []  # 定下来之前收到的讲解
        self.ask: PlannedAsk | None = None
        self.reading: AskReading | None = None
        self.sentences: SentenceFilter | None = None
        self.text_id: str | None = None
        self.committed = False  # 学生已经看到了模型写的话：之后不能再换成降级
        self.read_verdict: str | None = None  # 读出的判定已经记账、发了反馈块
        self.read_shown = ""
        self.offered = False
        self.done = False  # 转讲题：卡片发了就不再读下去

    def input(self) -> AskTurnInput:
        return AskTurnInput(self.agent, self.observation, self.last)

    async def events(self) -> AsyncIterator[TutorEvent]:
        loop = asyncio.get_running_loop()
        deadline = loop.time() + DECISION_TIMEOUT_S
        stream = self.agent.deps.harness.stream_object(
            ASK_SKILL,
            self.input(),
            stream_strings=("message",),
            trace=self.trace,
            settle_usage=True,  # 读完需要的字段就关流；剩下的部分后台读完，让这次调用记上用量
        )
        finished = False
        async with aclosing(stream) as source:
            events = aiter(source)
            while not finished and not self.done:
                try:
                    event = await asyncio.wait_for(anext(events), self._limit(deadline, loop))
                except StopAsyncIteration:
                    break
                except Exception as error:
                    if self.phase is _Phase.WAITING:
                        if isinstance(error, TimeoutError):
                            raise Fallback("ask decision timed out") from error
                        raise
                    if not isinstance(error, TimeoutError) or self.phase is _Phase.MESSAGE:
                        log.warning("ask.turn ended early for %s: %r", self.agent.id, error)
                    break
                if self.turn.cancelled:
                    return
                for out in self._handle(event):
                    yield out
                finished = isinstance(event, ObjectDone)
        if self.phase is _Phase.WAITING:
            for out in self._begin(final=True):
                yield out
        if self.turn.cancelled:
            return
        for out in self._finish_message():
            yield out
        if not self.offered and "next_step" in self.fields:
            for out in self._offer():
                yield out
        if self.turn.cancelled:
            return
        for out in self._complete():
            yield out

    def _limit(self, deadline: float, loop: asyncio.AbstractEventLoop) -> float:
        if self.phase is _Phase.WAITING:
            return max(0.1, deadline - loop.time())
        if self.phase is _Phase.MESSAGE:
            return MESSAGE_STALL_S
        return TAIL_GRACE_S if "next_step" in self.fields else NEXT_STEP_GRACE_S

    def _handle(self, event: ObjectEvent) -> list[TutorEvent]:
        out: list[TutorEvent] = []
        match event:
            case FieldDone(key="read", value=value):
                out += self._read(value)
            case FieldDone(key="focus", value=value):
                self.fields["focus"] = value
            case FieldDone(key="diagnosis", value=value):
                self.fields["diagnosis"] = value
            case FieldStarted(key="message"):
                out += self._begin()
            case FieldDelta(key="message", text=text):
                if self.phase is _Phase.WAITING:
                    self.held.append(text)
                else:
                    out += self._say(text)
            case FieldDone(key="message", value=value):
                self.fields["message"] = value
                out += self._begin()
                out += self._finish_message()
            case FieldDone(key="next_step", value=value):
                self.fields["next_step"] = value
                if self.phase is _Phase.TAIL:
                    out += self._offer()
            case FieldDone(key=key, value=value):
                self.fields[key] = value
                if key in ("move", "ask"):
                    out += self._begin()
        return out

    # ------------------------------------------------------------ 读学生的话

    def _read(self, value: Any) -> list[TutorEvent]:
        """模型读出的判定：只在程序判不了、他又在答一道等着的小题时才算数（只记这道小题）。"""
        self.fields["read"] = value
        if not self.observation.read or value is None or self.phase is not _Phase.WAITING:
            return []
        try:
            self.reading = AskReading.model_validate(value)
        except ValidationError:
            return []
        step = self.agent.pending_check()
        verdict = self.reading.verdict
        if self.reading.kind != "answer" or verdict in (None, "unsure") or step is None:
            return []
        self.read_verdict = verdict
        events = self.agent.apply_reading(self.reply, self.turn, step, verdict)
        self.read_shown = self.agent.shown(events)
        return events

    # ------------------------------------------------------------ 定下来：程序底线

    def _begin(self, *, final: bool = False) -> list[TutorEvent]:
        if self.phase is not _Phase.WAITING or not self._ready(final=final):
            return []
        out = self._start()
        if "message" in self.fields:
            out += self._finish_message()
        return out

    def _ready(self, *, final: bool = False) -> bool:
        """下一问能确定了就过底线、建好，返回 True；还要等字段返回 False；没过底线抛 Fallback。"""
        fields = self.fields
        if "move" not in fields:
            if not final:
                return False
            raise Fallback(
                "decision has no move", "上一次的输出里没有决定：要按字段顺序写出一个 JSON 对象。"
            )
        if "ask" not in fields and not final:
            return False  # 等 ask 写完（可以是 null）：讲解要按它的答案过防泄露
        move = fields["move"]
        if move not in MOVES:
            raise Fallback("decision has no valid move", "move 要从给出的几种里选一个。")
        if self.reading is not None and self.reading.kind == "problem" and move != "handoff":
            raise Fallback(
                "read says problem but move is not handoff",
                "你判断他带来的是一道具体的题（read.kind=problem），那就要转讲题：move=handoff，ask 用 handoff。",
            )
        self.ask = self.agent.plan_ask(move, fields.get("ask"), focus=fields.get("focus"))
        self.trace.event("step", "decision_ready")
        return True

    # ------------------------------------------------------------ 下发

    def _start(self) -> list[TutorEvent]:
        assert self.ask is not None
        # 焦点和诊断在这一轮定下来时才记账：没过底线重新决定的那一次不能留下痕迹（诊断会重复一条）
        self.agent.set_focus(self.fields.get("focus"))
        self.agent.note_diagnosis(self.fields.get("diagnosis"))
        out = self.reply.start()
        if self.ask.kind == "handoff":
            # 转讲题：学生看到的是程序写的固定一句和卡片；模型这一轮写的话不发，也不再读下去
            out += self.reply.blocks_of(list(self.ask.blocks))
            self.agent.hand_off(self.ask)
            self.phase = _Phase.TAIL
            self.offered = True
            self.done = True
            self.held = []
            return out
        self.sentences = SentenceFilter(
            (KeywordModeration(), NoQuestionGuard(), AnswerLeakGuard()),
            GuardContext(
                protected=self.agent.protected_answers(self.ask),
                public_text=self.agent.public_text,
            ),
            label=self.reply.turn_id,
            drop_rewrites=True,
        )
        self.phase = _Phase.MESSAGE
        held, self.held = "".join(self.held), []
        if held:
            out += self._say(held)
        return out

    def _say(self, text: str, *, final: bool = False) -> list[TutorEvent]:
        assert self.sentences is not None
        out: list[TutorEvent] = []
        for sentence in self.sentences.feed(text, final=final):
            if self.text_id is None:
                self.text_id, opened = self.reply.open_text()
                self.committed = True
                self.trace.event("step", "first_text")
                out += opened
            out.append(self.reply.text_delta(self.text_id, sentence))
        return out

    def _finish_message(self) -> list[TutorEvent]:
        """讲解说完：收尾这个文字块，摆出这一问。只做一次。"""
        if self.phase is not _Phase.MESSAGE:
            return []
        assert self.sentences is not None and self.ask is not None
        out = self._say("", final="message" in self.fields)
        if self.text_id is not None:
            out += self.reply.close_text(self.text_id, self.sentences.text)
        out += self.agent.pose(self.reply, self.ask)
        self.phase = _Phase.TAIL
        return out

    def _offer(self) -> list[TutorEvent]:
        """「下一步」卡片：只在收尾那一轮发（别的轮模型写了也不发：点卡片会离开还没讲完的会话）。
        过底线就发，不合格丢掉（讲解里不提按钮，丢掉不留缝）。"""
        if self.offered:
            return []
        self.offered = True
        if self.fields.get("move") != "wrap_up":
            return []
        block = self.agent.offer(self.fields.get("next_step"))
        return self.reply.block(block) if block else []

    def _complete(self) -> list[TutorEvent]:
        agent = self.agent
        agent.record_decision("model", str(self.fields.get("reason") or ""), self.partial())
        agent.fallbacks = 0
        # AI 判断这次讲完了（wrap_up）：这一轮照常下发讲解和卡片，然后收住会话
        return agent.finish_turn(self.turn, self.reply, close=self.fields.get("move") == "wrap_up")

    def partial(self) -> dict | None:
        """决定记录：读到了哪些字段就记哪些，讲解记实际下发的文字。"""
        fields = self.fields
        if "move" not in fields and "read" not in fields:
            return None
        return {
            "read": fields.get("read"),
            "focus": fields.get("focus"),
            "diagnosis": fields.get("diagnosis"),
            "move": fields.get("move"),
            "ask": fields.get("ask"),
            "message": self.sentences.text if self.sentences else "",
            "next_step": fields.get("next_step"),
            "reason": str(fields.get("reason") or "")[:120],
            # 守卫拦下 / 改写的句子（评测用）：多说明生成侧要改
            "guards": sorted({f"{h.guard}:{h.reason}" for h in self.sentences.hits})
            if self.sentences
            else [],
        }


def handoff_blocks(problem: Any) -> tuple[dict, ...]:
    if problem is None:
        return (text_block(HANDOFF_CAPTURE), {"type": "next_step", "action": "capture"})
    return (
        text_block(HANDOFF_TUTOR),
        {"type": "next_step", "action": "start_tutor", "problem": problem.to_wire()},
    )
