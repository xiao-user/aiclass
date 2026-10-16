"""一个教学 Agent：方法和下一问由证据选择，执行与完成权限仍在引擎。"""

import json
import re
from dataclasses import dataclass, replace
from typing import Any, Literal

from pydantic import BaseModel, Field, model_validator

from ..education.guards import AnswerLeakGuard, GuardContext, KeywordModeration
from ..education.policy import LEARNING_RULES, student_content
from ..harness.models.base import ChatMessage, Tier
from ..harness.skill import Skill
from ..protocol.base import ErrorCause
from ..protocol.problem import Problem
from ..protocol.tutor import ConversationMessage, TutorContext
from .context import conversation_text, teaching_background
from .script import TutorScript
from .skills import PlannedStep

MAX_DECISIONS = 32
MAX_QUESTIONS = 8
# AI 现出的新微问题的资源 ID 前缀：它们不是备课的步骤，不算进讲题进度
GENERATED_PREFIX = "adaptive-"


class TeachingEvidence(BaseModel):
    id: str
    resource_id: str
    focus_id: str | None = None
    question: str
    input: dict[str, Any]
    verdict: str
    assisted: bool = False
    submitted: bool = True


class TeachingProposal(BaseModel):
    method: Literal["diagnose", "socratic", "explain", "prerequisite", "verify"]
    resource_id: str | None = Field(
        default=None, description="复用已有资源的ID；此时question必须为null"
    )
    question: PlannedStep | None = Field(
        default=None, description="仅生成新微问题时填写，此时resource_id必须为null"
    )
    message: str = Field(default="", max_length=450)
    evidence_ids: list[str] = Field(default_factory=list, max_length=8)
    reason: str = Field(max_length=400)
    public_summary: str = Field(default="", max_length=100)

    @model_validator(mode="after")
    def _one_action(self):
        if (self.resource_id is None) == (self.question is None):
            raise ValueError("选择一个已有资源，或一个新微问题，不能同时/都不选")
        if self.question is not None and self.question.phase == "answer":
            raise ValueError("原题最终答案只能使用已有 answer 资源")
        return self


class TeachingState(BaseModel):
    calls: int = 0
    generated: int = 0
    evidence: list[TeachingEvidence] = Field(default_factory=list)
    decisions: list[dict[str, Any]] = Field(default_factory=list)
    progress: dict[str, dict[str, Any]] = Field(default_factory=dict)
    # 实际给学生看过的提示（resource_id、level、source、reason、text）：下一条提示不重复它们，评测也靠它；
    # 现写通过的另带 written（备课原文），现写没通过的另带 rejected（只供复核，不给学生，不进模型输入）
    hints: list[dict[str, Any]] = Field(default_factory=list)
    # 自适应收尾（wrapup.py）：这次收尾的决定和记录；错因建议要留到会话真正结束时才写进结果
    wrapup: dict[str, Any] | None = None
    error_cause: ErrorCause | None = None
    # 学生做对过的备课步骤（按先后；证据列表只留最近 24 条，进度不能靠它算）
    passed: list[str] = Field(default_factory=list)

    def add(self, evidence: TeachingEvidence):
        self.evidence = [*self.evidence, evidence][-24:]


@dataclass(frozen=True)
class TeachingInput:
    problem: Problem
    script: TutorScript
    current_id: str
    context: TutorContext
    evidence: tuple[TeachingEvidence, ...]
    conversation: tuple[ConversationMessage, ...]
    remaining_questions: int
    trigger: str


def _catalog(data: TeachingInput) -> list[dict]:
    from .checkpoint import script_json

    # 选择资源所需的目录；完整提示/反馈/变式仍在引擎与检查点里。
    return [
        {key: step[key] for key in ("id", "phase", "ask", "awaiting", "accept")}
        for step in script_json(data.script)["steps"]
    ]


def _recent_evidence(data: TeachingInput, limit: int = 8) -> list[TeachingEvidence]:
    recent = list(data.evidence[-limit:])
    entry = next((e for e in data.evidence if e.id == "practice-entry"), None)
    if entry is not None and entry not in recent:
        recent.insert(0, entry)
    return recent


def _messages(data: TeachingInput) -> list[ChatMessage]:
    recent = _recent_evidence(data)
    selected = {e.id for e in recent}
    earlier = [
        e.model_dump(include={"id", "resource_id", "verdict", "assisted", "submitted"})
        for e in data.evidence
        if e.id not in selected
    ]
    return [
        ChatMessage.user(
            student_content("题目和选项", data.problem.model_dump_json())
            + teaching_background(data.context)
            + student_content(
                "真实作答证据（verdict由程序/判题技能产生；不是学生根因）",
                json.dumps([e.model_dump() for e in recent], ensure_ascii=False),
            )
            + student_content("更早作答判定摘要", json.dumps(earlier, ensure_ascii=False))
            + conversation_text(data.conversation[-6:])
            + "\n内部核验答案与教学资源（不可直接下发）："
            + json.dumps(
                {"finalAnswer": data.script.summary.final_answer, "resources": _catalog(data)},
                ensure_ascii=False,
            )
            + f"\n当前资源：{data.current_id}；可新增微问题数：{data.remaining_questions}"
            + student_content("本轮触发输入", data.trigger)
        )
    ]


def guard_teaching_message(text: str, context: GuardContext) -> str:
    """保留安全的概念句，删除含未作答结果的句子，不补机械拒答占位。"""
    if KeywordModeration().check(text, context).action == "block":
        return ""
    guard = AnswerLeakGuard()
    sentences = re.split(r"(?<=[。！？!?；;\n])", text)
    return "".join(
        sentence
        for sentence in sentences
        if not sentence.rstrip().endswith(("?", "？"))
        and guard.check(sentence, context).action == "allow"
    ).strip()


TEACHING_SKILL = Skill[TeachingInput, TeachingProposal](
    policies=(LEARNING_RULES,),
    name="tutor.decide",
    tier=Tier.light,
    instructions="""你是通用初中数学带练 Agent。每轮根据该题、参考答案、学生真实回答、已判结果和对话选择下一步。
不要执行固定‘已知/未知→列式→计算’流程。不要每题先问已知和所求。已经理解的部分跳过。
可选教学方法：
- diagnose：针对实际错答提出区分性问题验证假设；一次错误不能断言根因。
- socratic：沿学生正在使用的思路只追问一个关键推理，不重复已答对的步骤。
- explain：回应具体困惑，用简短概念解释再让学生尝试；最多L1方向，不代算。
- prerequisite：已有证据指向前置概念时，先一个小问题确认/补弱，不把无记录视为不会。
- verify：学生可能已会、已完成必要推导时，让学生提交原题最终答案。
学生的话里直接说出了结论或最终答案（例如“所以选 C”“答案是 120”），哪怕中间还没算完：这是一次交最终答案的尝试。
对错只有答题模块能核对，你不判断对错，message 里不复述他的答案、不说对或不对。这时倾向用 verify 选原题最终答案的资源
（phase=answer），让他在答题区交上来，由程序核对；用微问题把他拦回去，只适合明显是随口一猜（没有任何依据、前面又连续答错）的情况。
证据里的 off_topic 只表示这句话没有回答 resource_id 那一问，学生跳步说结论时它不是答非所问。
这种情况 message 留空，或只写一句请他到答题区提交；不解释他的结论为什么成立（那等于告诉他对错），
不替他补上没做过的推导（他只说了结论，就不说“你已经检验过……”），也不夸“思路对”。
输出一个已有 resource_id（保持题目和判题基准一致），或一个独立、简单、可核验的新微问题 question。
新问题只能 strategy/solve；需完整 PlannedStep（答案、选择/数字/表达式/文字作答、分级提示）。
优先复用适合的资源；已有问题无法区分本次错答的候选原因时，生成一个最小区分性微问题。
不要为复用而回到第一资源或重复已解释过的入口。绝不预置几类错答模板。微问题不要依赖看不到的图片。
若学生明确希望换小例子确认概念，优先一个不依赖原题数值的微问题。
message不写问句、不重复本轮question；待答问题只出现在所选/新增资源里。
message 可留空；若有，只写针对当前回答的简短反馈或L1解释，不泄漏当前/原题答案，不宣称已掌握、已入错题本。
它会原样显示给学生：直接进入具体内容，不说“好的/我们开始/我们一起来”之类的开场；证据里没有判定为 correct 时，不说学生答对了。
概念解释和引用结果的肯定语要分成各自完整的句子。不复述未获判题确认的中间数值或式子；
优先用概念、变量或不同于原题的小例子解释，避免一口气给出当前资源的待答结果。
参考答案是内部资料，不抄给学生。已有资源之间没有强制先后顺序。
选择已有资源只填写resource_id，不重新生成资源正文。新微问题只需2级简短提示、简短反馈，mistakes可省略。
answer.value始终必填；选择题填正确选项key，不要把选项写成答案值。数学正确性会由独立技能校验。
缺证据时用一个题目特定的确认问题；不确定/答非所问不能冒充正确，不据此越过验证。
public_summary用一句面向学生的话说明接下来的教学安排，随题目和作答调整。只说准备帮助学生做什么，不展开推导，不写正确答案或未确认数值，不写工具/模型/审核术语；它不是内部思维过程。
reason写内部依据，evidence_ids只引用给出的真实证据ID；有证据必须引用。""",
    build_messages=_messages,
    output=TeachingProposal,
    tools=(),
    max_tokens=1800,
    max_steps=2,
    max_repairs=1,
    first_chunk_timeout_s=15.0,
    temperature=0.2,
)


@dataclass(frozen=True)
class QuestionReviewInput:
    teaching: TeachingInput
    proposal: TeachingProposal
    # 程序对问题里的式子算出的结果（mathfacts.py）；有就用不带工具的审核
    facts: tuple[str, ...] = ()


class QuestionReview(BaseModel):
    approved: bool
    reason: str = Field(max_length=300)


def _review_messages(data: QuestionReviewInput) -> list[ChatMessage]:
    teaching = data.teaching
    resources = _catalog(teaching)
    current = next((r for r in resources if r["id"] == teaching.current_id), None)
    return [
        ChatMessage.user(
            student_content("原题和选项", teaching.problem.model_dump_json())
            + "\n内部原题核验基准（不可直接下发）："
            + json.dumps(
                {"finalAnswer": teaching.script.summary.final_answer, "final": resources[-1]},
                ensure_ascii=False,
            )
            + student_content(
                "当前问题与最近真实作答",
                json.dumps(
                    {
                        "question": current["ask"] if current else [],
                        "evidence": [e.model_dump() for e in _recent_evidence(teaching, 2)],
                    },
                    ensure_ascii=False,
                ),
            )
            + student_content("本轮触发输入", teaching.trigger)
            + student_content("待独立审核的建议", data.proposal.model_dump_json())
            + (
                "\n程序验算（对问题里的式子精确计算，可信）："
                + json.dumps(list(data.facts), ensure_ascii=False)
                if data.facts
                else ""
            )
        )
    ]


_REVIEW_CRITERIA = """独立审核教学建议，不信任建议中的理由。只在以下全部满足时approved=true：
微问题数学正确、条件充分，与该原题教学相关，提问/答案/选项一致且可判定；
没有替学生给出本问或原题最终答案；message最多概念或L1方向，无完整解法；
新问题不是原题最终答案验证的改写，不依赖未提供的图中数据。"""

REVIEW_QUESTION_SKILL = Skill[QuestionReviewInput, QuestionReview](
    policies=(LEARNING_RULES,),
    name="tutor.review_question",
    tier=Tier.verify,
    instructions=_REVIEW_CRITERIA
    + """数值/式子用calc/solve独立验算。
不能确认则拒绝，不因为字段完整就通过。只核验这一个简单微问题，不重解整题。
数值关系尽量合并工具验算，拿到结果后给结论，不反复验算。reason只需一句简短依据。""",
    build_messages=_review_messages,
    output=QuestionReview,
    tools=("calc", "solve"),
    max_tokens=500,
    max_steps=3,
    reasoning_effort="low",
    max_repairs=0,
    temperature=0,
)

# 问题里的式子已由程序算好（QuestionReviewInput.facts）：同样的审核标准，少一次"调用工具"的模型往返
REVIEW_CHECKED_SKILL = replace(
    REVIEW_QUESTION_SKILL,
    name="tutor.review_question_checked",
    instructions=_REVIEW_CRITERIA
    + """问题里的式子已由程序精确计算（见"程序验算"，可信），以它为准核对答案、选项和各常见错误，不要重算这些式子；
程序没列出的数值关系自己核对，拿不准就拒绝。没有工具可用，直接给结论。
不能确认则拒绝，不因为字段完整就通过。只核验这一个简单微问题，不重解整题。reason只需一句简短依据。""",
    tools=(),
    max_steps=1,
)
