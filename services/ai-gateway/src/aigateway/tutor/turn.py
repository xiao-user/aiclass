"""Agent 的一回合（技能 `tutor.decide`）：读学生的话、更新诊断、选下一问、讲解，一次调用、边生成边下发。

模型只提出建议；程序守几条立刻能判的底线（docs/tech/learning-agent-runtime.md 5.4、5.5）：
- 读学生的话得出的判定只记教学检查点，原题最终核对只认答题模块（程序判）
- 下一问要在课里（或是一个合法的新小问题：程序能判、答案不是原题最终答案、文字过审核且不写出原题最终答案）
- 讲解逐句过守卫：内容审核、不写问句、不含任何还没作答的答案
出题的质量要求写在生成规则里（QUESTION_RULES），没有事后的模型审核。

一回合的节奏：模型按 read → ack → diagnosis → move → resource_id / question → message → reason 的顺序写，
这里边读边做：读到判定就记账；ack（回应这次作答）一写完就过守卫、作为一段话先发（它不定下一步，不算模型的决定已生效）；
读到下一问并过了底线，决策就绪——选定这一问；ack 没说出来而判定能断言，就先补上备课写好的反馈；讲解的句子随到随推，
说完立刻摆出这一问，等 reason 读完（最多再等一小会儿）提交。就绪之前出任何问题都走降级路线（agent.py），
学生看到的仍是完整的一轮；模型的讲解已经给学生看到之后不再换路线，尽力把这一轮做完。
对错的标记（verdict 块）由程序在作答时发，这里不发（docs/tech/learning-agent-runtime.md 第 10 节）。
"""

from __future__ import annotations

import asyncio
import logging
from collections.abc import AsyncIterator
from contextlib import aclosing
from dataclasses import dataclass
from enum import Enum, auto
from typing import TYPE_CHECKING, Any, Literal

from pydantic import BaseModel, Field, ValidationError

from ..education.guards import (
    AnswerLeakGuard,
    GuardContext,
    KeywordModeration,
    NoQuestionGuard,
)
from ..education.policy import ANSWER_MODE_RULES, LEARNING_RULES, QUESTION_RULES, student_content
from ..harness import Trace
from ..harness.guards import SentenceFilter, filter_text, run_output_guards
from ..harness.models.base import ChatMessage, Tier
from ..harness.objects import FieldDelta, FieldDone, FieldStarted, ObjectDone, ObjectEvent
from ..harness.skill import Skill
from ..protocol.problem import Problem
from ..protocol.tutor import ConversationMessage, TutorContext, TutorEvent
from . import stuck
from .answers import ChoiceAnswer, ExpressionAnswer, NumberAnswer, TextAnswer
from .assessment import AnswerAssessment
from .authoring import PlannedStep, checkpoint, repeats_final
from .diagnosis import DiagnosisUpdate
from .ledger import Ledger
from .prompts import (
    conversation_text,
    problem_text,
    subject_name,
    subject_note,
    teaching_background,
)
from .reply import may_help
from .script import GENERATED_PREFIX, ScriptStep, TutorScript, text_block, text_of

if TYPE_CHECKING:
    from .agent import Evidence, Turn, TutorAgent
    from .reply import Reply

log = logging.getLogger(__name__)

MAX_DECISIONS = 32  # 一个会话最多让 Agent 决策几次，之后走降级路线
MAX_QUESTIONS = 8  # 一个会话最多现出几个新小问题
DECISION_TIMEOUT_S = 20.0  # 决策就绪之前最多等这么久
MESSAGE_STALL_S = 10.0  # 就绪之后讲解两个片段之间最多隔这么久，超过就当作说完了
TAIL_GRACE_S = 1.5  # 这一问摆出来之后，最多再等这么久读完 reason（只供记账）
MOVES = ("diagnose", "socratic", "explain", "prerequisite", "verify", "check_in")

# ---------------------------------------------------------------- 输出结构


class Reading(BaseModel):
    kind: Literal["answer", "question", "other"] = Field(
        description="answer：在回答当前这一问；question：在提问；other：别的话"
    )
    verdict: Literal["correct", "partial", "incorrect", "unsure"] | None = Field(
        default=None, description="kind=answer 时的判定；没把握写 unsure"
    )
    misconception: str | None = Field(default=None, description="命中的误解编号（m1……）")


class TurnDecision(BaseModel):
    """一回合的决定。字段的顺序就是模型写的顺序，也是程序读的顺序：先读学生的话、回应他的作答
    （写完就发给学生，不等下一问），再更新诊断、定下一问（程序先判底线），讲解在后，只供记账的依据在最后。"""

    read: Reading | None = Field(default=None, description="只有本轮“需要你读学生的话”时才写")
    ack: str = Field(
        default="",
        max_length=120,
        description="回应他这一轮的作答，一两句；没有作答、或本轮已经回应过，写空字符串",
    )
    diagnosis: DiagnosisUpdate | None = None
    move: Literal["diagnose", "socratic", "explain", "prerequisite", "verify", "check_in"]
    resource_id: str | None = Field(
        default=None, description="用一个已有检查点；此时 question 写 null"
    )
    question: PlannedStep | None = Field(
        default=None, description="出一个新的小问题；此时 resource_id 写 null"
    )
    message: str = Field(default="", max_length=450)
    reason: str = Field(default="", max_length=120, description="一句内部依据，写在最后")


# ---------------------------------------------------------------- 输入


@dataclass(frozen=True)
class Observation:
    """这一轮发生了什么：给模型的描述，以及程序已经做了什么。"""

    kind: Literal["start", "answered", "said", "command"]
    text: str  # 给模型看的一句描述（学生写的部分已经包好）
    shown: str = ""  # 这一轮已经显示给学生的话（重新决定时：上一次已经说出的回应）
    read: bool = False  # 要模型读学生的话（程序判不了）
    step_id: str = ""  # 学生作答 / 说话时面对的那一问
    verdict: str | None = None  # 程序的判定
    # 判定能断言（答案键核验过 / 原题答案可信）：对错标记已经显示，Agent 可以说对错
    asserted: bool = False
    # 备课写好的、针对这次作答的反馈（命中误解的反馈、答对后的话、文字核对的那句话），给 Agent 当素材；
    # 只在能断言时给：没核验的答案键可能是错的，它写的反馈会把 Agent 带去断言对错
    feedback: str = ""
    # Agent 没写出回应（ack）时程序补的话：能断言时是上面的备课反馈；重新决定时带上一次读出判定的那句
    fallback: str = ""
    acked: bool = False  # 这一轮已经回应过作答（重新决定时）：ack 不再写、也不再补


@dataclass(frozen=True)
class TurnInput:
    problem: Problem
    script: TutorScript
    ledger: Ledger
    evidence: tuple[Evidence, ...]
    diagnosis: tuple[dict, ...]
    context: TutorContext
    conversation: tuple[ConversationMessage, ...]
    remaining_questions: int
    observation: Observation
    pending_evidence_id: str = ""
    diagnosis_feedback: tuple[dict, ...] = ()


INSTRUCTIONS = """\
你是一位经验丰富的初中老师，正在一对一带一个学生做一道题。目标是找到他真正卡在哪里，用最少的帮助让他自己做出来，并且明白为什么这样做（知其然，也知其所以然）。
你手里有：这道题的教研分析（内部答案、检查点、误解库）、他每一次作答的真实记录（判定、命中的误解）、你之前的诊断、学情快照和最近的对话。
怎么带：
1. 先诊断再讲。错答是线索：对照误解库形成假设；还不能确定时，用一个能区分的小问题验证，不要一上来就讲一大段。
2. 只给刚好够用的帮助，但要问到点子上。答对了就往前走、少说话；关键的一步答对了，确认他知道凭什么：ack 里用一句话点出依据
   （哪个概念、性质、定理），或者下一问用 socratic 追问为什么（用选项问依据，不出开放题），别让他只会套步骤。
   连续答错再加帮助（换小例子、退一步确认前置、讲清一个概念）；他已经会的不再问。
3. 让他自己想：不替他算，不说出当前这一问和原题的答案；讲解先讲为什么、再讲怎么做：用概念、对比或不同于原题的小例子
   讲清道理，不只报步骤或结论。
4. 证据够了就请他交原题答案（move=verify，选原题最终核对那一问）：他已经做出关键一步，或者直接说出了结论（例如“所以选 C”）。
   不要再出一个换了说法的原题（答案就是原题答案的那种），那只会让他把同一件事答两遍。
   原题的对错只有答题模块能判：他在话里说出原题结论时，你不判断，ack 和 message 都不复述他的答案、不说对不对，只请他在下面的答题区提交。
5. 回应他说的话：问概念就讲到道理上（为什么是这样，不只给定义或结论；不给答案），说不懂就换一种讲法，说无关的话就温和地拉回题目。
6. 卡住了要换路子，别越退越简单。“帮助与卡点”一行会写他连续答错了几次：连续答错 3 次起，说明现在的做法没有帮到他——
   不要再退一步问更简单的题，也不要把同一件事换个说法再问；选 check_in 停下来：message 里承认这题不好做、说清他接下来可以选
   “再试试 / 看完整讲解 / 今天先到这里”（不写问句，问句和选项由程序给），resource_id 和 question 都写 null。
   他选了“再试试”以后，用一个具体的帮助带他：讲清一个概念，或一个不同于原题的小例子。
   已经问过他的，要等“距上次询问又答错”到 2 次及以上才能再选 check_in；不到就换别的帮助。
7. 新问题额度是 0 时不能再出新问题，只能用已有的检查点，或者 check_in。
8. 诊断是模型假设。模型参考下的对错不等于客观事实；参考 unverified 时不要断言学生错。
   只有检查点标明教研审定的诊断目标、判断有核验依据，才可提出 confirmed / ruled_out / repaired。
   其他情况用 suspected。repaired 还要求当前已 confirmed，之后在同一目标上无帮助答对；算术做对不能修复无关概念。
每一轮按顺序写这些字段：
- read：只有本轮写着“需要你读学生的话：是”时才写，否则写 null。kind 判断他这句话是在回答当前这一问（answer）、提问（question）还是别的（other）；
  回答时给 verdict（correct / partial / incorrect，没把握写 unsure）和命中误解库的哪一条（misconception）。给他的回应写在 ack 里。
- ack：回应他这一轮的作答（在答题区作答，或你读出是作答的那句话），一两句，直接说内容；写完就先给他看。
  “判定能断言：是”时，对错已经用对勾或标记显示给他了：答对就点出对在哪个关键处、凭的是什么，不要只说“对了”；答错就针对他的错法说清问题出在哪
  （“备课写好的反馈”是参考，用自己的话说，不照抄），不说出这一问的正确答案。
  判定不能断言时（参考没核验、有冲突，或是你自己读出的判定），不用“对 / 错 / 不对 / 还差一点”这类说法，接住他的答案和想法往下带。
  没有作答（开场、要提示、提问、闲聊），或本轮写着“已经回应过作答”，写空字符串。不写问句，不安排下一步。
- diagnosis：你现在对他的误解的判断。misconception 写误解库的编号（库里没有就写 new，在 note 里一句话写清），status 写
  suspected（怀疑）/ confirmed（证据确认）/ ruled_out（排除）/ repaired（已经纠正过来）。support_ids 和 contradict_ids 只填作答记录里的 ID；
  每次更新明确填 support_ids（支持本次状态变更的作答 ID），不得省略，不得与 contradict_ids 重叠；有未解决反证不能给强结论。
  历史反证不会因省略或改成 suspected 而清除。纠正/排除后重新确认，须有晚于历史反证及 reconsider_after_turn 的新审定错答。
  已有假设更新填 hypothesis_id；新假设留空。多个 new 表示不同实例，不按文案合并。没有线索写 null。
- move：diagnose（用区分性问题验证假设）/ socratic（顺着他的思路追问一个关键推理）/ explain（针对一个具体困惑或已确认的误解讲清楚，再让他试）/
  prerequisite（退一步确认一个前置概念）/ verify（请他交原题最终答案）/ check_in（停下来问他想怎样，见第 6 条）。
- 下一问：resource_id（用一个已有检查点；verify 就选原题最终核对）或 question（一个新的小问题），二选一，另一个写 null；
  move=check_in 时两个都写 null。
  优先用合适的已有检查点，不重复他已经答对的。
  新问题写完整的 PlannedStep：hints 写两句简短的
  提示，是字符串数组，从浅到深；answer.value 必填，选择题填正确选项的 key。
- message：接在 ack 后面给学生的话，一到三句，直接说内容，引出下一问；作答已经在 ack 里回应过，不要再说一遍对错。不写问句（问题只在下一问里），
  不说出待答的答案，不夸他没做过的推导，不宣称“已掌握”“加入错题本”。可以留空。
- reason：一句内部依据，30 字以内，写在最后。"""


def _answer_label(step: ScriptStep) -> str:
    accept = step.accept
    if isinstance(accept, ChoiceAnswer):
        return "、".join(sorted(accept.keys))
    if isinstance(accept, NumberAnswer):
        return f"{accept.value:g}"
    if isinstance(accept, ExpressionAnswer):
        return accept.expression
    if isinstance(accept, TextAnswer):
        return "关键词：" + "、".join(accept.accepted)
    return "（任意回答）"


def _status(ledger: Ledger, step: ScriptStep) -> str:
    current = "当前这一问；" if step.id == ledger.current else ""
    rec = ledger.steps.get(step.id)
    if rec is None or rec.shown_at is None:
        return current + "没问过"
    if rec.passed:
        return current + "答对过"
    if rec.attempts:
        return current + f"答错 {rec.attempts} 次"
    return current + "问过，还没答对"


def _checkpoint_line(
    ledger: Ledger, step: ScriptStep, assessment: AnswerAssessment | None = None
) -> str:
    reference = assessment or step.assessment
    choices = "；".join(f"{c.key}. {c.text}" for c in step.awaiting.choices)
    mistakes = "、".join(
        f"{_mistake_answer(m.match)}（{m.misconception}）" for m in step.mistakes if m.misconception
    )
    return (
        f"- {step.id} [{step.phase.value}，{step.awaiting.kind.value}] 问：{text_of(step.ask)}"
        + (f"（选项：{choices}）" if choices else "")
        + f"｜答案：{_answer_label(step)}"
        + f"｜本问参考：{reference.status}/{reference.source}"
        + f"｜教研审定诊断目标：{list(step.diagnosis_targets)}"
        + (f"｜常见错答：{mistakes}" if mistakes else "")
        + f"｜{_status(ledger, step)}"
    )


def _mistake_answer(spec) -> str:
    if isinstance(spec, ChoiceAnswer):
        return "、".join(sorted(spec.keys))
    if isinstance(spec, NumberAnswer):
        return f"{spec.value:g}"
    if isinstance(spec, ExpressionAnswer):
        return spec.expression
    return "?"


def _evidence_line(evidence: Evidence, problem: Problem, script: TutorScript) -> str:
    raw = evidence.input
    shown = str(raw.get("value", raw.get("text", raw.get("key", ""))))[:200]
    if raw.get("type") == "choice":
        step = script.step(evidence.resource_id)
        options = step.awaiting.choices if step is not None else problem.options
        text = next((o.text for o in options if o.key.lower() == shown.lower()), "")
        shown = f"{shown}（{text}）" if text else shown
    where = "整道题（练习里的作答）" if evidence.resource_id == "original" else evidence.resource_id
    return (
        f"- {evidence.id}｜{where}｜学生：{shown}｜判定：{evidence.verdict}"
        + f"｜判断来源：{evidence.source}"
        + f"｜参考：{evidence.reference_assessment.status}/{evidence.reference_assessment.source}"
        + f"｜可作客观证据：{evidence.objective}"
        + f"｜问题：{evidence.question}"
        + (f"｜命中误解（仅线索）：{evidence.misconception}" if evidence.misconception else "")
        + ("｜当时已经得到过帮助" if evidence.assisted else "｜当时未记录帮助")
        + ("" if evidence.submitted else "｜（练习里的草稿，没有提交）")
    )


def _messages(data: TurnInput) -> list[ChatMessage]:
    problem, script, ledger = data.problem, data.script, data.ledger
    summary = script.summary
    figure = (
        f"\n图中事实（备课老师看着图写的；学生看得到图，你看不到）：{script.figure_facts}"
        if script.figure_facts
        else ("\n这道题有配图，你看不到：不要描述图里的内容。" if problem.figures else "")
    )
    misconceptions = (
        "\n".join(
            f"- {m.id}：{m.description}"
            + (f"（{m.cause.value}）" if m.cause else "")
            + (f"｜纠正：{m.repair}" if m.repair else "")
            for m in script.misconceptions
        )
        or "（没有）"
    )
    steps = [*script.steps]
    checkpoints = "\n".join(
        _checkpoint_line(ledger, s, script.assessment if s.final else s.assessment) for s in steps
    )
    # 当前输入优先，其次活跃假设引用，最后近期记录；不突破已保存证据的 24 条上限。
    references = {
        i
        for d in data.diagnosis
        for i in (
            *d.get("support_ids", []),
            *d.get("contradict_ids", []),
            *d.get("confirmation_ids", []),
            *d.get("counterevidence_ids", []),
        )
    }
    selected = {e.id for e in data.evidence[-1:]}
    for item in reversed(data.evidence):
        if len(selected) >= 24:
            break
        if item.id in references:
            selected.add(item.id)
    for item in reversed(data.evidence[-12:]):
        if len(selected) >= 24:
            break
        selected.add(item.id)
    evidence = (
        "\n".join(_evidence_line(e, problem, script) for e in data.evidence if e.id in selected)
        or "（还没有）"
    )
    unavailable = sorted(references - selected)
    diagnosed = (
        "；".join(
            f"{d.get('misconception') or '（未定）'}，{d.get('status')}：{d.get('note', '')}"
            + f"（实例 {d.get('hypothesis_id', 'legacy')}）"
            + f"（模型假设；依据 {d.get('support_ids', [])}；反证 {d.get('contradict_ids', [])}；"
            + f"历史反证/纠正依据 {d.get('counterevidence_ids', [])}；"
            + f"重验须晚于回合 {d.get('reconsider_after_turn', 0)}）"
            for d in data.diagnosis
        )
        or "（还没有）"
    )
    observation = data.observation
    return [
        ChatMessage.user(
            f"学科：{subject_name(problem)}（{subject_note(problem)}）\n"
            + student_content("题目", problem_text(problem))
            + figure
            + "\n\n内部资料（不给学生看）："
            + f"\n原题最终答案：{summary.final_answer or '（见检查点）'}"
            + f"\n答案资格：{script.assessment.status}；依据：{script.assessment.source}。未核验/冲突只讨论思路，不断言答案正确。"
            + f"\n方法：{summary.title}：{'；'.join(summary.points)}"
            + f"\n误解库：\n{misconceptions}"
            + f"\n检查点（可以任意顺序使用；phase=answer 的是原题最终核对）：\n{checkpoints}\n"
            + student_content("作答记录（判定来自答题模块或你之前的阅读；判定不是根因）", evidence)
            + f"\n你之前的诊断：{diagnosed}\n"
            + f"诊断引用但已不可用的证据：{unavailable}；缺失不能算验证通过。\n"
            + f"近期诊断准入反馈：{list(data.diagnosis_feedback)}\n"
            + f"帮助与卡点：连续答错 {ledger.consecutive_wrong} 次；这道题累计答错 {ledger.wrong_attempts} 次，"
            + f"用过 {ledger.hints_used} 次帮助；已经停下来问过他 {ledger.check_ins} 次"
            + (
                f"，距上次询问又答错 {ledger.wrong_attempts - ledger.wrong_at_check_in} 次"
                if ledger.check_ins
                else ""
            )
            + "\n"
            + teaching_background(data.context)
            + "\n"
            + conversation_text(data.conversation[-6:])
            + f"\n本轮发生了什么：{observation.text}"
            + (
                f"\n判定能断言：{'是（对错标记已经显示给他）' if observation.asserted else '否'}"
                if observation.kind == "answered"
                else ""
            )
            + (f"\n备课写好的反馈（参考）：{observation.feedback}" if observation.feedback else "")
            + (
                f"\n已经回应过作答：{observation.shown}（ack 写空字符串）"
                if observation.acked
                else f"\n本轮已经显示：{observation.shown or '（还没有）'}"
            )
            + f"\n需要你读学生的话：{'是' if observation.read else '否'}"
            + (
                f"；若 read 判为作答，本轮记录 ID 为 {data.pending_evidence_id}（尚未判定，只可先提出疑似）"
                if data.pending_evidence_id
                else ""
            )
            + f"\n当前这一问：{ledger.current or '（还没有）'}；"
            + f"还可以新出的小问题：{data.remaining_questions} 个"
        )
    ]


DECIDE_SKILL = Skill[TurnInput, TurnDecision](
    policies=(LEARNING_RULES, ANSWER_MODE_RULES, QUESTION_RULES),
    name="tutor.decide",
    tier=Tier.light,
    instructions=INSTRUCTIONS,
    build_messages=_messages,
    output=TurnDecision,
    max_tokens=1800,
    # 首个片段超时用轻档的默认值（MODEL_FIRST_CHUNK_LIGHT_S，8 秒），不另设：轻档首个片段通常 1～3 秒
    # （2026-10-17 真实评测 26 次：P50 1.1、P90 2.8、最长 5.4 秒）。原来这里设 15 秒，20 秒的决策期限
    # 只剩 5 秒给备用模型，服务商变慢的那一分钟里 3 次决策都这样超时
    temperature=0.2,
)


# ---------------------------------------------------------------- 一回合


class Fallback(Exception):
    """决策还没就绪就出了问题：这一轮走降级路线。

    `retry` 是告诉模型哪里不行的一句话：只有模型的提议没过底线（不是超时、出错）才有。学生还什么都
    没看到时，Agent 拿着这句话重新决定一次（例如练卡住的那一步时换一组数），再不行才走降级路线。"""

    def __init__(self, reason: str, retry: str | None = None) -> None:
        super().__init__(reason)
        self.retry = retry


class _Phase(Enum):
    WAITING = auto()  # 决策还没就绪
    MESSAGE = auto()  # 讲解正在一句一句下发
    TAIL = auto()  # 这一问已经摆出，只剩记账用的 reason


class TurnStream:
    """一次流式决策。`events()` 产出这一轮剩下的事件（直到 turn_completed）。"""

    def __init__(
        self, agent: TutorAgent, turn: Turn, reply: Reply, observation: Observation
    ) -> None:
        self.agent, self.turn, self.reply, self.observation = agent, turn, reply, observation
        self.trace = Trace(DECIDE_SKILL.name, session_id=agent.id)
        self.fields: dict[str, Any] = {}
        self.phase = _Phase.WAITING
        self.held: list[str] = []  # 就绪之前收到的讲解
        self.resource: ScriptStep | None = None
        self.new_question = False
        self.checking_in = False  # 这一轮是“卡住了”的询问：下一问是程序摆的三选一，不在课里
        self.previous_id = agent.ledger.current
        self.sentences: SentenceFilter | None = None
        self.text_id: str | None = None
        # 模型写的话已经给学生看到了（讲解的句子）：之后不能再换成降级路线
        self.committed = False
        # 读出的判定已经记账：降级路线要接着它走，不能再说“还不能确认”；重新决定时也不再读一遍
        self.read_verdict: str | None = None
        self.read_step: ScriptStep | None = None
        # 这一轮已经回应过作答（ack 发了，或补上了备课写好的反馈）。它只回应作答、不定下一步，
        # 所以不算 committed：没过底线照样可以重新决定，重新决定时把说过的话告诉模型（agent.py 的 _decide）
        self.acked = observation.acked
        self.ack_shown = ""
        self.pending_diagnosis: DiagnosisUpdate | None = None

    def input(self) -> TurnInput:
        agent = self.agent
        return TurnInput(
            agent.problem,
            agent.script,
            agent.ledger.model_copy(deep=True),
            tuple(agent.evidence),
            tuple(agent.current_diagnosis()),
            agent.public_context,
            tuple(agent.conversation),
            MAX_QUESTIONS - agent.generated,
            self.observation,
            pending_evidence_id=agent._evidence_id(agent.current_step)
            if self.observation.read and agent.current_step
            else "",
            diagnosis_feedback=tuple(
                {"reason": a["reason"], "status": a["proposal"].get("status")}
                for a in agent.diagnosis_admissions[-3:]
            ),
        )

    async def events(self) -> AsyncIterator[TutorEvent]:
        loop = asyncio.get_running_loop()
        deadline = loop.time() + DECISION_TIMEOUT_S
        stream = self.agent.deps.harness.stream_object(
            DECIDE_SKILL,
            self.input(),
            stream_strings=("message",),
            trace=self.trace,
            settle_usage=True,  # 读到对象结尾就关流；剩下的只有用量，后台读完记账
        )
        finished = False
        async with aclosing(stream) as source:
            events = aiter(source)
            while not finished:
                try:
                    event = await asyncio.wait_for(anext(events), self._limit(deadline, loop))
                except StopAsyncIteration:
                    break
                except Exception as error:
                    if self.phase is _Phase.WAITING:
                        if isinstance(error, TimeoutError):
                            raise Fallback("teaching decision timed out") from error
                        raise
                    if not isinstance(error, TimeoutError) or self.phase is _Phase.MESSAGE:
                        log.warning("tutor.decide ended early for %s: %r", self.agent.id, error)
                    break
                if self.turn.cancelled:
                    return
                for out in self._before(event):
                    yield out
                for out in self._handle(event):
                    yield out
                finished = isinstance(event, ObjectDone)
        if self.phase is _Phase.WAITING:  # 对象写完（或提前结束）了还没就绪：现在就绪，或者降级
            for out in self._fill_in():
                yield out
            for out in self._begin(final=True):
                yield out
        if self.turn.cancelled:
            return
        for out in self._finish_message():
            yield out
        if self.turn.cancelled:
            return
        for out in self._complete():
            yield out

    def _limit(self, deadline: float, loop: asyncio.AbstractEventLoop) -> float:
        if self.phase is _Phase.WAITING:
            return max(0.1, deadline - loop.time())
        return MESSAGE_STALL_S if self.phase is _Phase.MESSAGE else TAIL_GRACE_S

    def _before(self, event: ObjectEvent) -> list[TutorEvent]:
        """定下一问的字段到了、作答却还没回应（模型没写 ack）：先补上该补的那句再往下处理。
        单独先发：后面的底线检查可能抛 Fallback，同一批里的事件就发不出去了。"""
        if self.acked or self.phase is not _Phase.WAITING:
            return []
        match event:
            case FieldDone(key="move" | "resource_id" | "question" | "message"):
                return self._fill_in()
            case FieldStarted(key="message") | FieldDelta(key="message"):
                return self._fill_in()
        return []

    def _handle(self, event: ObjectEvent) -> list[TutorEvent]:
        out: list[TutorEvent] = []
        match event:
            case FieldDone(key="read", value=value):
                out += self._read(value)
            case FieldDone(key="ack", value=value):
                self.fields["ack"] = value
                out += self._ack(str(value or ""))
            case FieldDone(key="diagnosis", value=value):
                self._diagnose(value)
            case FieldStarted(key="message"):
                out += self._begin(speaking=True)
            case FieldDelta(key="message", text=text):
                if self.phase is _Phase.WAITING:
                    self.held.append(text)  # 字段顺序颠倒了：先扣着，决策就绪后再放
                else:
                    out += self._say(text)
            case FieldDone(key="message", value=value):
                self.fields["message"] = value
                out += self._begin(speaking=True)
                out += self._finish_message()
            case FieldDone(key=key, value=value):
                self.fields[key] = value
                if key in ("move", "resource_id", "question"):
                    out += self._begin()
        return out

    # ------------------------------------------------------------ 读学生的话、诊断

    def _read(self, value: Any) -> list[TutorEvent]:
        """模型读出的判定：只在程序判不了、并且不是原题最终核对时才算数。"""
        observation = self.observation
        self.fields["read"] = value
        if not observation.read or value is None or self.phase is not _Phase.WAITING:
            return []
        try:
            reading = Reading.model_validate(value)
        except ValidationError:
            return []
        step = self.agent.script.step(observation.step_id)
        if reading.kind != "answer" or reading.verdict is None or step is None or step.final:
            return []
        self.read_verdict, self.read_step = reading.verdict, step
        # 只记账：Agent 读出的判定不是程序判的，不发对错标记；回应在 ack 里
        self.agent.apply_reading(self.turn, step, reading)
        return []

    def _ack(self, text: str) -> list[TutorEvent]:
        """回应这次作答：过守卫后整段发出。不等决策就绪（回应约 3 秒就到）；讲解已经开始了就不再插进来。
        没写、或全被守卫去掉：当场补上该补的那句（还没摆出下一问，帮助记在答的这一问上）。"""
        if self.acked or self.text_id is not None:
            return []
        agent = self.agent
        checked = filter_text(
            text,
            (KeywordModeration(), NoQuestionGuard(), AnswerLeakGuard()),
            # 这一问还没答对，它的答案仍受保护；原题最终答案始终受保护
            GuardContext(protected=agent.protected_answers(), public_text=agent.problem.stem),
        ).strip()
        if not checked:
            return self._fill_in()
        self.trace.event("step", "ack")
        return self._respond(checked)

    def _fill_in(self) -> list[TutorEvent]:
        """Agent 没回应作答：补上该补的那句（没有就不补）。要在摆出下一问之前补——补的话若是纠错，
        按帮助记账时记在答的这一问上，不能记到下一问头上（那会让下一问的作答被当成有帮助）。"""
        fallback = self.fallback_response()
        return self._respond(fallback) if fallback else []

    def _respond(self, text: str) -> list[TutorEvent]:
        """回应作答的一段话（ack，或补上的备课反馈）。纠错的解释可能教会答案：没答对时按帮助记账，
        和讲解的句子同一条规则（reply.may_help）；答对时只是点出对在哪，不算帮助。"""
        self.acked, self.ack_shown = True, text
        verdict = self.observation.verdict or self.read_verdict
        helped = verdict != "correct" and may_help(text)
        return self.reply.block(text_block(text), assistance=1 if helped else 0)

    def fallback_response(self) -> str:
        """ack 没写出来（或全被守卫去掉）时补的话：判定能断言才补，用备课写好的；不能断言不补固定的话。
        Agent 读出了判定的，按它的判定补一句（和原来的读题反馈同一套说法）。降级路线也用它（agent.py）。"""
        if self.acked:
            return ""
        if self.observation.fallback:
            return self.observation.fallback
        if self.read_verdict is not None and self.read_step is not None:
            return reading_fallback(self.read_verdict, self.read_step)
        return ""

    def _diagnose(self, value: Any) -> None:
        self.fields["diagnosis"] = value
        if value is None:
            return
        try:
            update = DiagnosisUpdate.model_validate(value)
        except ValidationError:
            return
        self.pending_diagnosis = update

    # ------------------------------------------------------------ 就绪：程序底线

    def _begin(self, *, speaking: bool = False, final: bool = False) -> list[TutorEvent]:
        if self.phase is not _Phase.WAITING or not self._ready(speaking=speaking, final=final):
            return []
        out = self._start()
        if "message" in self.fields:
            out += self._finish_message()
        return out

    def _ready(self, *, speaking: bool = False, final: bool = False) -> bool:
        """决策能确定了就建好下一问（过底线、在账本里摆出），返回 True；还要等别的字段返回 False；
        没法确定或没过底线抛 Fallback。字段顺序只是让一轮尽早开始的约定，不是前提。"""
        fields = self.fields
        resource_id, question = fields.get("resource_id"), fields.get("question")
        if "move" not in fields and not final:
            return False
        if "move" not in fields:
            raise Fallback(
                "decision has no move", "上一次的输出里没有决定：要按字段顺序写出一个 JSON 对象。"
            )
        if fields["move"] not in MOVES:
            raise Fallback("decision has no valid move", "move 要从给出的几种里选一个。")
        if fields["move"] == "check_in":
            return self._ready_check_in()
        if question is None and resource_id is None:
            if not final:
                return False
            raise Fallback(
                "decision chose neither a checkpoint nor a new question",
                "下一问没有选：resource_id 和 question 要写一个。",
            )
        if question is None and "question" not in fields and not (speaking or final):
            return (
                False  # 复用已有检查点：等 question 字段（通常是 null）确认，免得晚到的新问题被忽略
            )
        if resource_id is not None and question is not None:
            raise Fallback(
                "decision chose both a checkpoint and a new question",
                "resource_id 和 question 只能写一个，另一个写 null。",
            )
        agent = self.agent
        if question is None:
            resource = agent.selectable(str(resource_id))
            if resource is None:
                raise Fallback(
                    "checkpoint is outside the lesson or already finished",
                    f"检查点 {resource_id} 不存在或已经答对过，只能从还没答对的检查点里选。",
                )
            self.new_question = False
        else:
            resource = self._new_resource(question)
            self.new_question = True
            agent.add_step(resource)
        agent.ledger.show(resource.id, agent.now())
        self.resource = resource
        self.trace.event("step", "decision_ready")
        return True

    def _ready_check_in(self) -> bool:
        """Agent 选了停下来问他：要有依据（连续答错、距上次询问又答错），否则告诉它原因、让它重新决定。"""
        if not stuck.allowed(self.agent.ledger):
            raise Fallback("check-in without grounds", stuck.TOO_SOON)
        self.resource = self.agent.checkin_step()
        self.checking_in = True
        self.trace.event("step", "decision_ready")
        return True

    def _new_resource(self, question: Any) -> ScriptStep:
        agent = self.agent
        if agent.generated >= MAX_QUESTIONS:
            raise Fallback(
                "new question budget exhausted", "新问题已经出满了，这一轮只能用已有的检查点。"
            )
        try:
            planned = PlannedStep.model_validate(question)
        except ValidationError as error:
            problem = error.errors(include_url=False)[:1]
            raise Fallback(
                f"invalid question: {problem}", f"新问题的格式不对：{problem}。"
            ) from error
        resource = checkpoint(f"{GENERATED_PREFIX}{agent.generated + 1}", planned)
        if repeats_final(resource, agent.script.finals):
            raise Fallback(
                "new question's answer is the original final answer",
                "新问题的答案就是原题的最终答案，等于把原题换个说法再问一遍；要练卡住的那一步就换一组数，"
                "或者用已有的检查点。",
            )
        text = text_of(resource.ask)
        checked = run_output_guards(
            text,
            (KeywordModeration(), AnswerLeakGuard()),
            GuardContext(protected=agent.verified_final_answers(), public_text=agent.problem.stem),
        )
        if checked.text != text:
            raise Fallback(
                "new question failed output guards",
                "新问题的文字里写出了原题的最终答案（或不该出现的内容）。",
            )
        assessment = resource.assessment
        if assessment.status == "conflict":
            # 全文是四则运算，精确算出来和答案键不一致：答案键错了，不下发
            raise Fallback(
                f"new question answer {assessment.status}: {assessment.source}",
                "新问题的答案键算错了：按题目里的算式精确计算，结果和你给的答案不一致。重算一遍，或者换一道题。",
            )
        # 核验一致的照常算客观证据；不是纯四则运算的题作为未核验的教学参考下发：判定只记教学尝试，
        # 不进客观错答、不能支撑诊断确认（2026-11-05：只认四则运算时，合理的诊断小题全被拦下）
        return resource

    # ------------------------------------------------------------ 下发

    def _start(self) -> list[TutorEvent]:
        """决策就绪：发 turn_started（还没发的话），把等待期间收到的讲解放进句子过滤器。"""
        assert self.resource is not None
        self.sentences = SentenceFilter(
            (KeywordModeration(), NoQuestionGuard(), AnswerLeakGuard()),
            GuardContext(
                protected=self.agent.protected_answers(self.resource),
                public_text=self.agent.problem.stem,
            ),
            label=self.reply.turn_id,
            drop_rewrites=True,  # 含未作答答案的句子整句去掉，不补“这一步先不说”之类的占位
        )
        self.phase = _Phase.MESSAGE
        out = self.reply.start(self.resource.phase)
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
        """讲解说完：收尾这个文字块，然后摆出这一问。只做一次。
        message 写完了，不满一句的尾巴也是一句；流中途断了（超时、出错），半句话不放出来。"""
        if self.phase is not _Phase.MESSAGE:
            return []
        assert self.sentences is not None and self.resource is not None
        out = self._say("", final="message" in self.fields)
        if self.checking_in and not self.sentences.text:
            out += self._say(
                stuck.BACKSTOP_MESSAGE, final=True
            )  # 模型没写（或被守卫去掉了）：用固定的一句
        text = self.sentences.text
        if self.text_id is not None:
            out += self.reply.close_text(self.text_id, text)
        agent = self.agent
        # 讲解由 Reply 标注、execute 下发前持久化；没有讲解而退到前置问题也保守记帮助。
        if self.checking_in:
            agent.ledger.begin_check_in()
        order = [s.id for s in agent.script.steps]
        stepped_back = (
            self.previous_id in order
            and self.resource.id in order
            and order.index(self.resource.id) < order.index(self.previous_id)
        )
        # 实际新增小题/退回前置才是帮助依据；不能靠 move 自报，且同一讲解不重复计数。
        explained = self.text_id is not None and self.text_id in agent.pending_help
        out += self.reply.blocks_of(
            self.resource.ask,
            assistance=1 if (self.new_question or stepped_back) and not explained else 0,
        )
        self.trace.event("step", "asks_sent")
        self.phase = _Phase.TAIL
        return out

    def _complete(self) -> list[TutorEvent]:
        assert self.resource is not None
        agent = self.agent
        if self.pending_diagnosis is not None:
            agent.note_diagnosis(self.pending_diagnosis)
        elif self.fields.get("diagnosis") is not None:
            agent.record_diagnosis_admission(self.fields["diagnosis"], "invalid_schema")
        if self.new_question:
            agent.generated += 1
        agent.record_decision("model", str(self.fields.get("reason") or ""), self.partial())
        return agent.finish_turn(self.turn, self.reply)

    def partial(self) -> dict | None:
        """决策记录：读到了哪些字段就记哪些，讲解记实际下发的文字。"""
        fields = self.fields
        if "move" not in fields and "read" not in fields:
            return None
        question = fields.get("question")
        return {
            "read": fields.get("read"),
            "ack": self.ack_shown,
            "diagnosis": fields.get("diagnosis"),
            "move": fields.get("move"),
            "resource_id": fields.get("resource_id"),
            "question": question if isinstance(question, dict) else None,
            "message": self.sentences.text if self.sentences else "",
            "reason": str(fields.get("reason") or "")[:120],
        }


def reading_fallback(verdict: str, step: ScriptStep) -> str:
    """Agent 读出了判定、却没写出回应时补的一句（老师的话，不是对错标记）。没把握的不补。"""
    return {
        "correct": text_of(step.on_correct) or "对了！",
        "partial": "还差一点，再补充完整。",
        "incorrect": "还差一点，再检查一下这一步。",
    }.get(verdict, "")
