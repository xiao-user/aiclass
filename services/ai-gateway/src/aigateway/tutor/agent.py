"""一对一带练 Agent：持有一个任务的全部教学状态，自己编排每一回合（docs/tech/learning-agent-runtime.md 第 5 节）。

一回合：程序先做程序该做的（判定、记账、提示解锁、是否解出），再把“下一步教什么”交给 Agent（turn.py），
Agent 不可用时走降级路线。交付保证——输入幂等、失败回滚、提交前核验、预算——由通用 AgentRunner 负责。
"""

from __future__ import annotations

import asyncio
import logging
import re
from collections.abc import AsyncIterator, Callable
from contextlib import aclosing
from dataclasses import asdict, dataclass, replace
from datetime import datetime
from typing import Any, Literal

from pydantic import BaseModel

from ..bank import BankEntry, QuestionBank, Reference
from ..config import Settings
from ..content import SkillPoint
from ..education.guards import GuardContext, KeywordModeration, ProtectedAnswer
from ..education.policy import student_content
from ..harness import Harness
from ..harness.agent import AgentDefinition, Emit, Finish, Reserve, RunContext
from ..harness.models.base import Tier
from ..harness.progress import RunActivity, publish
from ..harness.tools.mathtools import normalize_math
from ..ops.learning_identity import task_owner
from ..protocol.base import ErrorCause, HintLockReason, TutorCommand, TutorPhase
from ..protocol.blocks import block_text
from ..protocol.problem import Problem
from ..protocol.tutor import (
    STUDENT_INPUT,
    AwaitingInput,
    BlockCompleted,
    BlockDelta,
    BlockStarted,
    ChoiceInput,
    CommandInput,
    ConversationMessage,
    HintRequestInput,
    HintState,
    NumberInput,
    SessionOutcome,
    StudentInput,
    TextInput,
    TurnCompleted,
    TurnStarted,
    TutorContext,
    TutorEvent,
)
from . import diagnosis, explain, hints, stuck, wrapup
from .answers import ChoiceAnswer, TextAnswer
from .assessment import AnswerAssessment
from .authoring import FINAL_ON_CORRECT, plan_to_script
from .check import check_finals, check_text
from .events import activity_status
from .hint_policy import HintPolicy
from .ledger import HelpExposure, HelpHistory, Ledger, Verdict, judge
from .planning import PlanService
from .reply import Reply, awaiting_for, checkin_for, may_help, phase_for
from .script import (
    FAILED_MESSAGE,
    OFFLINE_MESSAGE,
    ScriptMistake,
    ScriptStep,
    TutorScript,
    feedback_block,
    text_block,
    text_of,
    unavailable_script,
    verdict_block,
    with_checkpoint_assessments,
)
from .turn import (
    MAX_DECISIONS,
    DiagnosisUpdate,
    Fallback,
    Observation,
    Reading,
    TurnStream,
)

log = logging.getLogger(__name__)

TUTOR_AGENT = AgentDefinition(
    "tutor",
    "2",
    skills=("tutor.decide", "tutor.hint", "tutor.wrapup", "tutor.judge", "explain.script"),
)

PLAN_TIMEOUT_S = 90.0
RETRY_WITHIN_S = 12.0  # 被底线拒掉的提议，这么久以内才让 Agent 重新决定一次（学生多等 3～6 秒）
UNCERTAIN_NOTICE = "这道题的答案还不能确认，可以先讨论思路；最终结果建议请老师核对。"
# 未核验小问（模型写的答案键）、冲突小问的作答：程序不发对错标记、不写固定的话，由 Agent 的 ack 接住他的思路
# （2026-11-05 抽检 115 个备课中间步骤，3 个答案键明显错；docs/tech/learning-agent-runtime.md 第 10 节）
REFUSAL = "我不会直接告诉你答案——自己做出来的，才真正记得住。"
MAX_EVIDENCE = 24
MAX_DIAGNOSIS = 16
MAX_DECISION_RECORDS = 32
MAX_CONVERSATION = 12


class Evidence(BaseModel):
    """一次作答：问的是哪一问、学生写了什么、判定（谁判的）、命中了哪条误解。"""

    id: str
    resource_id: str  # 检查点 ID；练习入口的整题作答是 original
    question: str
    input: dict[str, Any]
    verdict: Verdict
    source: Literal["program", "agent", "check"] = "program"
    misconception: str | None = None
    assisted: bool = False  # 作答之前已经得到过帮助
    submitted: bool = True  # 练习里没提交的草稿为 False
    reference_assessment: AnswerAssessment = AnswerAssessment()
    objective: bool = False
    turn: int = 0


@dataclass
class TutorDeps:
    """带练 Agent 依赖的服务。同一个对象被所有任务共享。"""

    harness: Harness
    bank: QuestionBank
    plans: PlanService
    settings: Settings
    now: Callable[[], datetime]
    moderation: KeywordModeration
    # 细分知识点目录：收尾时把确认的误解落到一个细则上（outcome.focusSkill）
    skills: tuple[SkillPoint, ...] = ()

    def blocked(self, text: str) -> bool:
        return self.moderation.check(text, GuardContext()).action == "block"


@dataclass
class Turn:
    """一次运行的临时状态，运行结束就丢掉。"""

    run: RunContext | None = None
    input: StudentInput | None = None  # None 表示开场
    # 提交时写进对话记录、计入输入次数的作答；被拦截的输入不记
    record: StudentInput | None = None

    @property
    def cancelled(self) -> bool:
        return self.run is not None and self.run.cancelled

    @classmethod
    def of(cls, run: RunContext) -> Turn:
        payload = run.payload
        if "sessionId" in payload:  # StartSessionRequest：开场
            if payload.get("mode") == "explain":
                return cls(run, input=CommandInput(command=TutorCommand.show_explanation))
            return cls(run)
        return cls(run, input=STUDENT_INPUT.validate_python(payload))


class TutorAgent:
    definition = TUTOR_AGENT

    def __init__(
        self,
        deps: TutorDeps,
        *,
        owner: str,
        task_id: str,
        problem: Problem,
        context: TutorContext,
        script: TutorScript,
        source: str,
        reference: Reference | None = None,
        planned: bool = True,
    ) -> None:
        self.deps = deps
        self.owner = owner
        self.id = task_id
        self.problem = problem
        self.context = context
        self.script = script
        self.source = source
        # 题库里的标准答案（只有标准答案、没有教研脚本的题）：备课结果要和它一致
        self.reference = reference
        self.planned = planned
        # 备课任务由 PlanService 持有、可能被几个任务共用：任务结束时不取消它
        self.plan_task: asyncio.Future | None = None
        self.ledger = Ledger()
        self.help_history = HelpHistory()
        self.pending_help: dict[str, HelpExposure] = {}
        self.evidence: list[Evidence] = []
        self.diagnosis: list[dict] = []
        self.diagnosis_admissions: list[dict] = []
        self.decisions: list[dict] = []
        self.hints: list[dict] = []
        self.wrapup: dict | None = None
        self.conversation: list[ConversationMessage] = []
        # 板书讲解（explain.py）：模型正常写完的整块板存下来，再点直接重放
        self.explanation: list[dict] = []
        self.explained = False
        self.reply_at: datetime | None = None
        self.input_count = 0
        self.generated = 0
        self.calls = 0
        self.policy = HintPolicy(context.hint_strictness)

    # ------------------------------------------------------------ 创建与检查点

    @classmethod
    def create(
        cls, deps: TutorDeps, task_id: str, problem: Problem, context: TutorContext
    ) -> TutorAgent:
        """新任务：课来自教研题库、现场备课，或者没有模型时如实说明。"""
        entry = lookup(deps.bank, problem)
        reference: Reference | None = None
        if entry is not None:
            if not problem.knowledge_point_ids:
                problem = problem.model_copy(
                    update={"knowledge_point_ids": entry.problem.knowledge_point_ids}
                )
            if entry.problem.figures and not problem.figures:
                # 题库里这道题有配图，客户端交来的没带：以题库的为准，模型要看图
                problem = problem.model_copy(update={"figures": entry.problem.figures})
        if entry is not None and entry.script is not None:
            script, source, planned = entry.script, "bank", True
        elif deps.harness.available(Tier.reasoning):
            reference = entry.reference if entry is not None else None
            script, source, planned = unavailable_script(FAILED_MESSAGE), "generated", False
        else:
            script, source, planned = unavailable_script(OFFLINE_MESSAGE), "offline", True
        agent = cls(
            deps,
            owner=task_owner(),
            task_id=task_id,
            problem=problem,
            context=context,
            script=script,
            source=source,
            reference=reference,
            planned=planned,
        )
        if not planned:
            agent.plan_task = deps.plans.ensure(
                problem, context.grade.value, reference, task_id, context
            )
        log.info("tutor session %s: source=%s", task_id, source)
        return agent

    @classmethod
    def from_checkpoint(cls, deps: TutorDeps, owner: str, task_id: str, data: dict) -> TutorAgent:
        """进程重启后按最后提交的检查点重建：不重新备课，也不重判已完成的输入。"""
        agent = cls(
            deps,
            owner=owner,
            task_id=task_id,
            problem=Problem.model_validate(data["problem"]),
            context=TutorContext.model_validate(data["context"]),
            script=TutorScript.from_json(data["script"]),
            source=data["source"],
            reference=Reference(**data["reference"]) if data.get("reference") else None,
        )
        agent.restore(data)
        return agent

    def snapshot(self) -> dict:
        return {
            "problem": self.problem.to_wire(),
            "context": self.context.to_wire(),
            "source": self.source,
            "reference": asdict(self.reference) if self.reference else None,
            "planned": self.planned,
            "script": self.script.to_json(),
            "ledger": self.ledger.model_dump(mode="json"),
            "help_history": self.help_history.model_dump(mode="json"),
            "evidence": [e.model_dump(mode="json") for e in self.evidence],
            "diagnosis": self.diagnosis,
            "diagnosis_admissions": self.diagnosis_admissions,
            "decisions": self.decisions,
            "hints": self.hints,
            "wrapup": self.wrapup,
            "conversation": [m.to_wire() for m in self.conversation],
            "explanation": self.explanation,
            "explained": self.explained,
            "reply_at": self.reply_at.isoformat() if self.reply_at else None,
            "input_count": self.input_count,
            "generated": self.generated,
            "calls": self.calls,
        }

    def restore(self, checkpoint: dict) -> None:
        self.problem = Problem.model_validate(checkpoint["problem"])
        self.context = TutorContext.model_validate(checkpoint["context"])
        self.policy = HintPolicy(self.context.hint_strictness)
        self.planned = checkpoint["planned"]
        self.script = TutorScript.from_json(checkpoint["script"])
        self.ledger = Ledger.model_validate(checkpoint["ledger"])
        # 旧检查点无法证明被取消的帮助没有送达。保留既有次数，但不能声称独立。
        self.help_history = HelpHistory.model_validate(
            checkpoint.get("help_history")
            or {
                "known": False,
                "baseline_hints": self.ledger.hints_used,
                "baseline_variant_hints": self.ledger.variant.hints_used,
            }
        )
        self.help_history.reconcile(self.ledger)
        self.evidence = [Evidence.model_validate(e) for e in checkpoint["evidence"]]
        self.diagnosis = diagnosis.migrate(list(checkpoint["diagnosis"]))
        self.diagnosis_admissions = list(checkpoint.get("diagnosis_admissions", []))
        self.decisions = list(checkpoint["decisions"])
        self.hints = list(checkpoint["hints"])
        self.wrapup = checkpoint["wrapup"]
        self.conversation = [
            ConversationMessage.model_validate(m) for m in checkpoint["conversation"]
        ]
        self.explanation = list(checkpoint.get("explanation", []))
        self.explained = bool(checkpoint.get("explained", False))
        self.reply_at = (
            datetime.fromisoformat(checkpoint["reply_at"]) if checkpoint.get("reply_at") else None
        )
        self.input_count = checkpoint["input_count"]
        self.generated = checkpoint["generated"]
        self.calls = checkpoint["calls"]

    def verify(self, result: dict, checkpoint: dict, completed: bool) -> bool:
        """提交前核对：这一轮的结果和账本一致（领域规则，不是模型说了算）。"""
        turn = TurnCompleted.model_validate(result)
        ledger = Ledger.model_validate(checkpoint["ledger"])
        HelpHistory.model_validate(checkpoint.get("help_history") or {"known": False}).reconcile(
            ledger
        )
        script = checkpoint["script"]
        lesson = TutorScript.from_json(script)
        policy = HintPolicy(TutorContext.model_validate(checkpoint["context"]).hint_strictness)
        reply_at = (
            datetime.fromisoformat(checkpoint["reply_at"])
            if checkpoint.get("reply_at")
            else self.now()
        )
        if (
            completed != ledger.completed
            or turn.phase != phase_for(ledger, lesson)
            or turn.awaiting != awaiting_for(ledger, lesson, policy)
            or turn.hint != ledger.hint_state(policy, reply_at)
            or turn.progress != ledger.progress(lesson)
        ):
            return False
        outcome = turn.outcome
        if outcome is None:
            # 状态校验允许无结果；首次完成的结果要求由 verify_transition 核对执行起点。
            return True
        if not completed or outcome.solved != ledger.solved:
            return False
        if outcome.final_answer != script["summary"]["finalAnswer"]:
            return False
        expected_diagnosis = (
            diagnosis.description(
                lesson,
                checkpoint["diagnosis"],
                [Evidence.model_validate(e) for e in checkpoint["evidence"]],
            )
            if ledger.verified_wrong_attempts > 0 or ledger.max_hint_level >= 3
            else None
        )
        if outcome.diagnosis != expected_diagnosis:
            return False
        if outcome.evidence_eligible != ledger.counts_as_evidence(not lesson.answers_trusted):
            return False
        if (outcome.answer_status, outcome.answer_source) != (
            lesson.assessment.status,
            lesson.assessment.source,
        ):
            return False
        known = (checkpoint.get("help_history") or {}).get("known", False)
        if outcome.independence_eligible != (
            known
            and outcome.evidence_eligible
            and ledger.solved
            and ledger.hints_used == 0
            and ledger.wrong_attempts == 0
        ):
            return False
        if (outcome.hints_used, outcome.max_hint_level, outcome.wrong_attempts) != (
            ledger.hints_used,
            ledger.max_hint_level,
            ledger.verified_wrong_attempts,
        ):
            return False
        variant = outcome.variant_outcome
        if variant is None:
            return not ledger.variant.entered
        planned = script.get("variant")
        return (
            bool(planned)
            and ledger.variant.entered
            and variant.problem.to_wire() == planned["problem"]
            and variant.correct == ledger.variant.answer_correct
            and variant.evidence_eligible == lesson.variant_assessment.eligible
            and variant.answer_status == lesson.variant_assessment.status
            and variant.independence_eligible
            == (
                known
                and variant.evidence_eligible
                and variant.correct is True
                and ledger.variant.hints_used == 0
                and ledger.variant.attempts == 0
            )
            and (variant.hints_used, variant.max_hint_level, variant.wrong_attempts)
            == (ledger.variant.hints_used, ledger.variant.hint_level, ledger.variant.attempts)
        )

    def verify_transition(self, before: dict, result: dict, after: dict, completed: bool) -> bool:
        """只在首次完成时要求结算；执行起点由 Runner 提供，不采用 Reserve 的中间状态。"""
        was_completed = Ledger.model_validate(before["ledger"]).completed
        if was_completed and not completed:
            return False
        if completed and not was_completed and TurnCompleted.model_validate(result).outcome is None:
            return False
        return self.verify(result, after, completed)

    # ------------------------------------------------------------ 状态的视图

    def now(self) -> datetime:
        return self.deps.now()

    @property
    def public_context(self) -> TutorContext:
        return self.context

    @property
    def current_step(self) -> ScriptStep | None:
        return self.script.step(self.ledger.current)

    @property
    def phase(self) -> TutorPhase:
        return phase_for(self.ledger, self.script)

    @property
    def awaiting(self) -> AwaitingInput:
        return awaiting_for(self.ledger, self.script, self.policy)

    @property
    def hint_state(self) -> HintState:
        return self.ledger.hint_state(self.policy, self.now())

    def checkin_step(self) -> ScriptStep:
        """“卡住了”的询问（stuck.py）：阶段沿用现在这一问的；完整讲解进不进选项，看连续答错数和家长设的严格度。"""
        return checkin_for(self.ledger, self.script, self.policy)

    def next_final(self) -> ScriptStep:
        finals = self.script.finals
        return next((s for s in finals if not self.ledger.passed(s.id)), finals[0])

    def selectable(self, step_id: str) -> ScriptStep | None:
        """Agent 选的下一问：在课里；选了已经判对的最终核对就换成还没判对的那一问。"""
        step = self.script.step(step_id)
        if step is None or self.ledger.in_variant or self.ledger.completed:
            return None
        if step.phase == TutorPhase.variant or step.assessment.status == "conflict":
            return None
        if step.final and self.ledger.passed(step.id):
            return self.next_final()
        if self.ledger.passed(step.id):
            return None
        return step

    def add_step(self, step: ScriptStep) -> None:
        """Agent 现出的新小问题：放在最终核对之前。"""
        script = self.script
        self.script = replace(script, steps=[*script.teaching, step, *script.finals])

    def protected_answers(self, extra: ScriptStep | None = None) -> list[ProtectedAnswer]:
        """学生还没做出来的答案：原题最终答案、还没答对的检查点、这一轮要问的那一问。"""
        protected: list[ProtectedAnswer] = []
        if not self.ledger.solved:
            numbers = final_numbers(self.script, self.problem)
            if numbers:
                protected.append(ProtectedAnswer("final", numbers))
            for step in self.script.finals:
                values = step.accept.protected_values()
                if isinstance(step.accept, ChoiceAnswer):
                    values = (*values, *step.accept.keys)
                if values:
                    protected.append(ProtectedAnswer(f"step:{step.id}", values))
        for step in self.script.teaching:
            if not self.ledger.passed(step.id) or (extra is not None and step.id == extra.id):
                values = step.accept.protected_values()
                if values:
                    protected.append(ProtectedAnswer(f"step:{step.id}", values))
        if extra is not None and extra not in self.script.steps:
            values = extra.accept.protected_values()
            if values:
                protected.append(ProtectedAnswer(f"step:{extra.id}", values))
        return protected

    def verified_final_answers(self) -> list[ProtectedAnswer]:
        """备课核验过的原题最终答案（数值 / 式子）。没有核验值（题库脚本、选择题）就是空：
        新问题的文字只对它们做数字匹配，从答案那句话里取数会误拦合理的问题。"""
        if not self.script.summary.final_values or self.ledger.solved:
            return []
        numbers = final_numbers(self.script, self.problem)
        return [ProtectedAnswer("final", numbers)] if numbers else []

    def current_diagnosis(self) -> list[dict]:
        """每个假设的最新状态。保留历史，但排除/重新怀疑必须覆盖旧确认。"""
        return diagnosis.current(self.diagnosis, self.evidence)

    def diagnosis_text(self, *, confirmed_only: bool = True) -> str | None:
        """结果和收尾用的诊断描述：审定的确认，或客观错答（原题、练习入口、核验过的检查点）命中误解库最多的那条（diagnosis.attributed）。
        都没有时，confirmed_only 为真就是 None。"""
        found = diagnosis.description(self.script, self.diagnosis, self.evidence)
        if found is not None:
            return found
        if not confirmed_only and self.diagnosis:
            last = self.diagnosis[-1]
            described = self.script.misconception(last.get("misconception"))
            text = described.description if described else last.get("note") or ""
            return f"{text}（{last['status']}）" if text else None
        return None

    def error_cause(self) -> ErrorCause | None:
        """结果里的错因：先取归因的误解的类别（和 diagnosis 是同一条），再取收尾的建议，最后用备课的。"""
        found = diagnosis.attributed(self.script, self.diagnosis, self.evidence)
        if found is not None and found.cause is not None:
            return found.cause
        if self.wrapup and self.wrapup.get("error_cause"):
            return ErrorCause(self.wrapup["error_cause"])
        return self.script.summary.suggested_error_cause

    def outcome(self) -> SessionOutcome:
        outcome = self.ledger.outcome(
            self.script,
            self.problem,
            error_cause=self.error_cause(),
            diagnosis=self.diagnosis_text(),
            focus_skill=(self.wrapup or {}).get("focus_skill"),
        )
        return outcome.model_copy(
            update={
                "independence_eligible": self.help_history.known
                and outcome.evidence_eligible
                and self.ledger.solved
                and self.ledger.hints_used == 0
                and self.ledger.wrong_attempts == 0,
                "recap": self.recap(),
                "variant_outcome": outcome.variant_outcome.model_copy(
                    update={
                        "independence_eligible": self.help_history.known
                        and outcome.variant_outcome.evidence_eligible
                        and outcome.variant_outcome.correct is True
                        and self.ledger.variant.hints_used == 0
                        and self.ledger.variant.attempts == 0
                    }
                )
                if outcome.variant_outcome
                else None,
            }
        )

    def recap(self) -> str | None:
        """讲完面板上那段收尾的话（解出原题那一轮方法卡前面的文字块），随结果进错题本（ai-protocol.md 4.7）。
        只有解出原题、收尾是模型写的、检查后还有内容时才有；降级时备课的方法卡不是这段话。"""
        found = self.wrapup or {}
        message = str(found.get("message") or "").strip()
        if not self.ledger.solved or found.get("source") != "model" or not message:
            return None
        return message

    # ------------------------------------------------------------ Agent 回合里用到的记账

    def record_evidence(
        self,
        step: ScriptStep,
        answer: StudentInput,
        verdict: Verdict,
        source: Literal["program", "agent", "check"],
        misconception: str | None,
    ) -> None:
        record = self.ledger.record(step.id)
        assessment = (
            self.script.variant_assessment
            if self.ledger.in_variant
            else self.script.assessment
            if step.final
            else step.assessment
        )
        self.evidence = [
            *self.evidence,
            Evidence(
                id=self._evidence_id(step),
                resource_id=step.id,
                question=step.question[:300],
                input=answer.to_wire(),
                verdict=verdict,
                source=source,
                reference_assessment=assessment.model_copy(deep=True),
                objective=source in ("program", "check")
                and assessment.eligible
                and not self.script.uncertain
                and verdict != "unsure",
                turn=self.ledger.turn_counter,
                misconception=misconception if self.script.misconception(misconception) else None,
                assisted=record.hint_level > 0
                or any(
                    e.step_id == step.id and e.variant == self.ledger.in_variant
                    for e in self.help_history.blocks.values()
                ),
            ),
        ][-MAX_EVIDENCE:]

    def _evidence_id(self, step: ScriptStep) -> str:
        base = f"answer:{self.input_count + 1}"
        return base if all(e.id != base for e in self.evidence) else f"{base}:{step.id}"

    def apply_reading(self, turn: Turn, step: ScriptStep, reading: Reading) -> None:
        """Agent 读出了学生这句话是对这一问的作答：只记账。它不是程序判的，不发对错标记；
        给学生的回应在同一次决定的 ack 里（turn.py）。"""
        assert turn.input is not None and reading.verdict is not None
        self.record_evidence(step, turn.input, reading.verdict, "agent", reading.misconception)
        self.ledger.answered(step, reading.verdict, objective=False)

    def note_diagnosis(self, update: DiagnosisUpdate) -> None:
        note, reason = diagnosis.admit(
            update,
            evidence=self.evidence,
            script=self.script,
            history=self.diagnosis,
            turn=self.ledger.turn_counter,
        )
        self.record_diagnosis_admission(
            update.model_dump(mode="json"), reason, accepted=note is not None
        )
        if note is not None:
            self.diagnosis = [*self.diagnosis, note][-MAX_DIAGNOSIS:]

    def record_diagnosis_admission(
        self, proposal: Any, reason: str, *, accepted: bool = False
    ) -> None:
        self.diagnosis_admissions = [
            *self.diagnosis_admissions,
            {
                "proposal": proposal if isinstance(proposal, dict) else {"raw": proposal},
                "reason": reason,
                "accepted": accepted,
                "turn": self.ledger.turn_counter,
            },
        ][-MAX_DECISION_RECORDS:]

    def record_decision(self, source: str, reason: str, proposal: dict | None) -> None:
        self.decisions = [
            *self.decisions,
            {
                "source": source,
                "reason": reason[:400],
                "resource_id": self.ledger.current,
                "proposal": proposal,
            },
        ][-MAX_DECISION_RECORDS:]

    def remember(self, answer: StudentInput | None, blocks: list[Any]) -> None:
        """原题阶段的对话记录（最近 12 条），供下一回合的 Agent、提示和收尾参考。"""
        if self.ledger.solved or self.ledger.in_variant or self.ledger.completed:
            return
        if answer is not None:
            text = _input_text(answer)
            if text:
                self.conversation.append(ConversationMessage(role="student", content=text[:1200]))
        said = "\n".join(t for b in blocks if (t := block_text(b))).strip()
        if said:
            self.conversation.append(ConversationMessage(role="tutor", content=said[:1200]))
        self.conversation = self.conversation[-MAX_CONVERSATION:]

    def finish_turn(
        self, turn: Turn, reply: Reply, outcome: SessionOutcome | None = None
    ) -> list[TutorEvent]:
        """turn_completed 之前让这一轮生效：对话记录、输入次数。"""
        if turn.cancelled:
            return []
        self.remember(turn.record, reply.blocks)
        if turn.record is not None:
            self.input_count += 1
        return reply.complete(outcome)

    # ------------------------------------------------------------ 回合

    async def execute(self, run: RunContext):
        before = self.snapshot()
        self.pending_help = {}
        turn = Turn.of(run)
        async with aclosing(self._turn(turn)) as source:
            async for event in source:
                payload = {"event": event.event, **event.to_wire()}
                exposure_id = (
                    event.block_id
                    if isinstance(event, BlockStarted | BlockDelta)
                    else event.block.id
                    if isinstance(event, BlockCompleted)
                    else None
                )
                exposure = self.pending_help.get(exposure_id)
                newly_exposed = exposure is not None and exposure_id not in self.help_history.blocks
                if newly_exposed:
                    self.help_history.blocks[exposure_id] = exposure
                    self.help_history.reconcile(self.ledger)
                if isinstance(event, TurnStarted) or newly_exposed:
                    # 被打断的回复用过的轮次号、块号不再复用
                    for name in ("turn_counter", "block_counter"):
                        before["ledger"][name] = max(
                            before["ledger"][name], getattr(self.ledger, name)
                        )
                    # 只保留编号和暴露事实；判分、下一问、诊断仍随失败回滚。
                    before["help_history"] = self.help_history.model_dump(mode="json")
                    yield Reserve(before)
                if isinstance(event, TurnCompleted):
                    yield Finish(payload, self.snapshot(), self.ledger.completed)
                else:
                    yield Emit(payload, durable=isinstance(event, TurnStarted | BlockCompleted))

    async def _turn(self, turn: Turn) -> AsyncIterator[TutorEvent]:
        if self.planned and not self.ledger.completed:
            assessment = self.deps.plans.assessment_for(self.problem, self.context, self.script)
            if assessment is not None:
                # 迟到核验只影响之后的判断，不重写已交付结果。
                self.script = replace(
                    self.script, assessment=assessment, uncertain=not assessment.eligible
                )
            # 教学检查点的备课后核验同理：从这一回合起生效，已记下的作答证据不回改
            self.script = with_checkpoint_assessments(
                self.script,
                self.deps.plans.checkpoint_assessments_for(self.problem, self.context, self.script),
            )
        if turn.input is None:
            async for event in self._open(turn):
                yield event
            return
        answer = turn.input
        if isinstance(answer, CommandInput) and answer.command == TutorCommand.show_explanation:
            async with aclosing(self._explain(turn)) as events:
                async for event in events:
                    yield event
            return
        if self.ledger.completed:
            # 讲完之后再收到输入：阶段仍是"已完成"，没有新的结果
            turn.record = answer
            reply = Reply(self, "正在思考…")
            for event in reply.block(
                text_block("这道题已经讲完啦。可以回到首页，再拍一道题试试。")
            ):
                yield event
            for event in self.finish_turn(turn, reply):
                yield event
            return
        if (isinstance(answer, TextInput) and self.deps.blocked(answer.text)) or (
            isinstance(answer, CommandInput)
            and answer.focus_text
            and self.deps.blocked(answer.focus_text)
        ):
            reply = Reply(self, "正在思考…")
            for event in reply.block(
                text_block("我们把注意力放回题目上吧。说说你对这一步的想法？")
            ):
                yield event
            for event in self.finish_turn(turn, reply):
                yield event
            return
        if not self.planned and _advances(answer):
            async for event in self._ensure_lesson(turn):
                yield event
            if turn.cancelled:
                return
        if self.current_step is None:
            # 课没备好就开始了讲题（或备课失败）：开场那一轮已经如实说明并结束
            async for event in self._open(turn):
                yield event
            return
        if self.ledger.checkin:
            offered = {choice.key for choice in self.awaiting.choices}
            if isinstance(answer, ChoiceInput) and answer.key in offered:
                async with aclosing(self._checked_in(turn, answer)) as events:
                    async for event in events:
                        yield event
                return
            self.ledger.resume()  # 没选询问的选项而是继续做：当作“我再试试”，这个输入照常处理
        match answer:
            case HintRequestInput():
                stream = self._hint(turn)
            case CommandInput(command=TutorCommand.skip_variant):
                stream = self._skip(turn)
            case CommandInput(command=TutorCommand.i_solved_it):
                stream = self._solved_it(turn)
            case CommandInput():
                stream = self._command(turn, answer.command)
            case TextInput(text=text) | NumberInput(value=text) if asks_for_answer(text):
                stream = self._hint(turn, refusal=True)
            case _ if self.ledger.in_variant:
                stream = self._variant_answer(turn, answer)
            case _:
                stream = self._answer(turn, answer)
        async with aclosing(stream) as events:
            async for event in events:
                yield event

    # ------------------------------------------------------------ 开场与备课

    async def _open(self, turn: Turn) -> AsyncIterator[TutorEvent]:
        async for event in self._ensure_lesson(turn):
            yield event
        if turn.cancelled:
            return
        reply = Reply(self, "正在看题…")
        if not self.script.can_solve or not self.script.finals:
            # 课没备好：如实说明并结束，不用通用读题冒充教学，也不计解题证据
            for event in reply.blocks_of(self.script.summary.extra or [text_block(FAILED_MESSAGE)]):
                yield event
            self.ledger.finish()
            for event in self.finish_turn(turn, reply, outcome=self.outcome()):
                yield event
            return
        self._seed_entry()
        prelude = [text_block(UNCERTAIN_NOTICE)] if self.script.uncertain else []
        observation = Observation(kind="start", text=self._start_text())
        async for event in self._decide(turn, reply, observation, prelude):
            yield event

    def _start_text(self) -> str:
        entry = next((e for e in self.evidence if e.id == "practice-entry"), None)
        if entry is None:
            return "开始讲题。学生还没有作答。"
        shown = entry.input.get("value", entry.input.get("text", entry.input.get("key", "")))
        found = self.script.misconception(entry.misconception)
        return (
            "开始讲题。学生在练习里对这道题的作答："
            + student_content("作答", str(shown))
            + f"程序判定：{entry.verdict}"
            + (f"，命中误解 {found.id}（{found.description}）" if found else "")
            + ("" if entry.submitted else "（只是草稿，没有提交）")
            + "。"
        )

    async def _ensure_lesson(self, turn: Turn) -> AsyncIterator[TutorEvent]:
        """备课还在做就转发真实的备课进度，做完后接进任务。"""
        if self.planned:
            return
        if self.plan_task is None:
            self.plan_task = self.deps.plans.ensure(
                self.problem, self.context.grade.value, self.reference, self.id, self.context
            )
        task = self.plan_task
        if task.done():
            await self._merge_lesson()
            return
        waiting = RunActivity(id=f"prepare:{self.id}", skill="tutor.plan", operation="prepare")
        yield activity_status(waiting)

        async def relay():
            async for event in self.deps.plans.progress(task):
                publish(event)

        watcher = asyncio.create_task(relay())
        try:
            await self._merge_lesson()
        finally:
            if not task.done() or turn.cancelled:
                watcher.cancel()
            await asyncio.gather(watcher, return_exceptions=True)
        if not turn.cancelled:
            yield activity_status(waiting.model_copy(update={"state": "completed"}))

    async def _merge_lesson(self) -> None:
        """等备课结果（共享任务不会因本次停止而取消）；失败时如实收尾。"""
        assert self.plan_task is not None
        script: TutorScript | None = None
        try:
            done, _ = await asyncio.wait((self.plan_task,), timeout=PLAN_TIMEOUT_S)
            if self.plan_task not in done:
                raise TimeoutError("lesson preparation timed out")
            prepared = self.plan_task.result()
            script = replace(
                plan_to_script(prepared.plan, self.problem, checked=prepared.checks),
                uncertain=not prepared.assessment.eligible,
                assessment=prepared.assessment,
                answer_fingerprint=prepared.answer_fingerprint,
            )
        except Exception as error:
            log.warning("plan failed for %s: %r", self.id, error)
        self.script = script or unavailable_script(FAILED_MESSAGE)
        self.planned = True

    def _seed_entry(self) -> None:
        """练习入口带来的作答：拿原题最终核对去判，记成证据（只是诊断线索，不能直接完成）。"""
        if any(e.id == "practice-entry" for e in self.evidence):
            return
        attempt = self.context.initial_attempt
        hints_used = max(self.context.practice_hints_used, attempt.hints_used if attempt else 0)
        self.help_history.baseline_hints = max(self.help_history.baseline_hints, hints_used)
        if attempt is None:
            self.ledger.entry(incorrect=False, hints=hints_used)
            return
        entry: StudentInput = (
            ChoiceInput(key=attempt.value)
            if attempt.kind == "choice"
            else NumberInput(value=attempt.value)
            if attempt.kind == "number"
            else TextInput(text=attempt.value)
        )
        verdict: Verdict = "unsure"
        mistake: ScriptMistake | None = None
        finals = self.script.finals
        if len(finals) == 1 and self.script.answers_trusted:
            judged = judge(finals[0], entry)
            if judged is not None:
                verdict = judged
                mistake = finals[0].mistake_for(entry) if judged == "incorrect" else None
        self.evidence.append(
            Evidence(
                id="practice-entry",
                resource_id="original",
                question=self.problem.stem[:300],
                input=entry.to_wire(),
                verdict=verdict,
                misconception=mistake.misconception if mistake else None,
                assisted=hints_used > 0,
                submitted=attempt.reported_correct is not None,
                reference_assessment=self.script.assessment.model_copy(deep=True),
                objective=self.script.answers_trusted and verdict != "unsure",
                turn=0,
            )
        )
        self.ledger.entry(
            incorrect=verdict == "incorrect" and attempt.reported_correct is not None,
            hints=hints_used,
            objective=self.script.answers_trusted,
        )

    # ------------------------------------------------------------ 作答

    async def _answer(self, turn: Turn, answer: StudentInput) -> AsyncIterator[TutorEvent]:
        step = self.current_step
        assert step is not None
        turn.record = answer
        reply = Reply(self, "正在看你的回答…")
        if not step.final and step.assessment.status == "conflict":
            async for event in self._judged(turn, reply, step, answer, "unsure", "program"):
                yield event
            return
        verdict = judge(step, answer)
        if verdict is not None:
            async for event in self._judged(turn, reply, step, answer, verdict, "program"):
                yield event
            return
        typed: list[tuple[ScriptStep, Verdict, str]] = []
        if isinstance(answer, TextInput):
            # 打字写的回答里有原题的答案：答题模块当场核对（多小问可以一次写全），不让学生再去答题区交一遍
            typed = await self._check_finals(turn, step, answer.text)
            if turn.cancelled:
                return
        notes: list[str] = []
        for final, result, _ in typed:
            if final.id != step.id and result != "unsure":
                self.record_evidence(final, answer, result, "check", None)
                self.ledger.answered(final, result, objective=self.evidence[-1].objective)
                notes.append(f"这段话同时答对了原题最终核对 {final.id}。")
        mine = next(((r, fb) for f, r, fb in typed if f.id == step.id), None)
        if mine is not None and mine[0] != "unsure":
            async for event in self._judged(
                turn, reply, step, answer, mine[0], "check", checked=mine[1], notes=notes
            ):
                yield event
            return
        if self.ledger.finals_passed(self.script):
            # 话里写出的原题答案经答题模块核对全对：和在答题区答对一样，标对勾、收尾
            async for event in self._solved(turn, reply, [verdict_block("correct")]):
                yield event
            return
        # 程序判不了、答题模块也没确认答案的一段话：交给 Agent 读（原题最终核对只认答题模块，Agent 只负责回应）
        said = student_content("学生的话", _input_text(answer))
        if step.final:
            self.record_evidence(step, answer, "unsure", "program", None)
            unclear = f"（{mine[1]}）" if mine and mine[1] else ""
            observation = Observation(
                kind="said",
                text=(
                    "学生在原题最终核对这一问没有用下面的答题区，而是写了："
                    + said
                    + f"答题模块没能从这段话里确认他的答案{unclear}。"
                    + "你不判断他的结论：回应他的话，需要时请他在下面的答题区提交。"
                    + "".join(notes)
                ),
                step_id=step.id,
            )
        else:
            observation = Observation(
                kind="said",
                text=f"学生在 {step.id} 这一问写了："
                + said
                + "程序判不了，需要你读。"
                + "".join(notes),
                read=True,
                step_id=step.id,
            )
        async for event in self._decide(turn, reply, observation, []):
            yield event

    async def _judged(
        self,
        turn: Turn,
        reply: Reply,
        step: ScriptStep,
        answer: StudentInput,
        verdict: Verdict,
        source: Literal["program", "check"],
        *,
        checked: str = "",
        notes: list[str] | None = None,
    ) -> AsyncIterator[TutorEvent]:
        """答题模块判出了对错：记账；判定能断言就立刻发对错标记（verdict 块，客户端画在这次作答上、放声音）。
        解出原题就收尾；否则交给 Agent：它的 ack 回应这次作答（备课写好的反馈给它当素材），再定下一步。
        程序不再写“对了 / 还差一点 / 和预想的答案……”这类固定的反馈卡片（learning-agent-runtime.md 第 10 节）。"""
        note, conflict = "", False
        if step.final and not self.script.answers_trusted:
            verdict, note = "unsure", UNCERTAIN_NOTICE
        elif not step.final and step.assessment.status == "conflict":
            verdict, conflict = "unsure", True
        mistake = step.mistake_for(answer) if verdict == "incorrect" else None
        self.record_evidence(
            step, answer, verdict, source, mistake.misconception if mistake else None
        )
        self.ledger.answered(step, verdict, objective=self.evidence[-1].objective)
        # 能断言：原题最终核对要原题答案可信，教学检查点要答案键核验过；没核验、冲突的不标对错
        asserted = verdict != "unsure" and (
            self.script.answers_trusted if step.final else step.assessment.eligible
        )
        prelude = [verdict_block(verdict)] if asserted else []
        if note:
            # 原题答案还不能确认：这是程序的事实，如实说一句，不交给模型转述
            prelude.append(text_block(note))
        reference = self._reference_feedback(step, verdict, mistake, checked)
        if verdict == "correct" and step.final and self.ledger.finals_passed(self.script):
            async for event in self._solved(turn, reply, prelude, fallback=reference):
                yield event
            return
        for event in reply.start():  # 判出来了就开始这一轮，不等 AI
            yield event
        observation = Observation(
            kind="answered",
            text=(
                f"学生在 {step.id} 这一问作答："
                + student_content("作答", _input_text(answer))
                + f"答题模块判定：{verdict}；参考资格：{self.evidence[-1].reference_assessment.status}；"
                + f"可作客观证据：{self.evidence[-1].objective}"
                + (
                    f"，命中误解 {mistake.misconception}"
                    if mistake and mistake.misconception
                    else ""
                )
                + "。"
                + ("这一问的参考答案有冲突，不判对错。" if conflict else "")
                + "".join(notes or ())
            ),
            shown=note,
            step_id=step.id,
            verdict=verdict,
            asserted=asserted,
            # 没核验的答案键可能是错的：它的反馈不给 Agent，也不补发
            feedback=reference if asserted else "",
            fallback=reference if asserted else "",
            acked=bool(note),
        )
        async for event in self._decide(turn, reply, observation, prelude):
            yield event

    def _reference_feedback(
        self, step: ScriptStep, verdict: Verdict, mistake: ScriptMistake | None, checked: str
    ) -> str:
        """备课写好的、针对这次作答的话：给 Agent 当素材；判定能断言而 Agent 没写出回应时，程序把它作为
        老师的话补上（turn.py 的 _fallback_response）。不能判的没有。"""
        if verdict == "unsure":
            return ""
        if verdict == "correct":
            return text_of(step.on_correct) or FINAL_ON_CORRECT
        if mistake is not None and mistake.feedback:
            return mistake.feedback
        if checked:
            return checked
        return text_of(step.on_wrong) or "还差一点，再检查一下这一步。"

    async def _check_finals(
        self, turn: Turn, step: ScriptStep, text: str
    ) -> list[tuple[ScriptStep, Verdict, str]]:
        """一段话里写出的原题答案交给答题模块核对：当前这一问（如果是最终核对）和话里看得到核验值的
        其他最终核对（check.py 守底线）。未核验或冲突时不作客观判分。"""
        if not self.script.answers_trusted:
            return []
        pending = [f for f in self.script.finals if not self.ledger.passed(f.id)]
        if not pending:
            return []
        return await check_finals(
            self.deps.harness,
            problem=self.problem,
            current=step,
            finals=pending,
            text=text,
            protected=self.protected_answers(step),
            figures=self.deps.plans.figure_data(self.problem),
            session_id=self.id,
        )

    async def _check(self, turn: Turn, step: ScriptStep, text: str) -> tuple[Verdict, str]:
        """变式里文字形式的作答（说明理由、证明）。"""
        assert isinstance(step.accept, TextAnswer)
        problem = (
            self.script.variant.problem
            if self.ledger.in_variant and self.script.variant
            else self.problem
        )
        return await check_text(
            self.deps.harness,
            problem=problem,
            question=text_of(step.ask),
            student_text=text,
            expected=(*step.accept.accepted, self.script.summary.final_answer or ""),
            protected=self.protected_answers(step),
            figures=self.deps.plans.figure_data(problem),
            session_id=self.id,
        )

    async def _solved(
        self, turn: Turn, reply: Reply, prelude: list[dict], *, fallback: str = FINAL_ON_CORRECT
    ) -> AsyncIterator[TutorEvent]:
        """原题解出：对错标记 → 收尾的话 → 方法卡 → 变式（或今天先到这里）。
        收尾的话没写出来（模型不可用）时，用备课写好的那句（fallback）代替。"""
        self.ledger.solve()
        for event in reply.blocks_of(prelude):
            yield event
        close = await wrapup.close_out(self, turn)
        if turn.cancelled:
            return
        summary = self.script.summary
        blocks: list[dict] = []
        if close.message or fallback:
            blocks.append(text_block(close.message or fallback))
        blocks += [
            *summary.extra,
            {"type": "summary", "title": summary.title, "points": summary.points},
        ]
        variant = self.script.variant
        if variant is not None and not close.skip_variant:
            blocks += [{"type": "variant", "problem": variant.problem.to_wire()}, *variant.step.ask]
            self.ledger.start_variant(variant.step.id, self.now())
            for event in reply.blocks_of(blocks):
                yield event
            for event in self.finish_turn(turn, reply):
                yield event
            return
        if variant is not None:
            # 收尾判断这次太吃力：和学生点「跳过」一样，变式存进错题本之后再练，不记客观证据
            blocks.append(text_block(wrapup.SKIP_NOTICE))
            self.ledger.variant.entered = True
            self.ledger.skip_variant()
        else:
            self.ledger.finish()
        for event in reply.blocks_of(blocks):
            yield event
        for event in self.finish_turn(turn, reply, outcome=self.outcome()):
            yield event

    async def _variant_answer(self, turn: Turn, answer: StudentInput) -> AsyncIterator[TutorEvent]:
        """变式是独立作答：程序判，不讲解；两次没做对给讲解并结束。"""
        variant = self.script.variant
        assert variant is not None
        step = variant.step
        turn.record = answer
        reply = Reply(self, "正在检查你的这一步…")
        if not self.script.variant_assessment.eligible:
            # 原题的独立求解不证明新题正确；保留活动，不把学生判错或困在无效重试里。
            self.ledger.skip_variant()
            for event in reply.block(
                text_block("这道同类题的答案还不能确认，这次先不判分，之后请老师核对。")
            ):
                yield event
            for event in self.finish_turn(turn, reply, outcome=self.outcome()):
                yield event
            return
        verdict = judge(step, answer)
        checked = ""
        if (
            verdict is None
            and isinstance(step.accept, TextAnswer)
            and isinstance(answer, TextInput)
        ):
            verdict, checked = await self._check(turn, step, answer.text)
            if turn.cancelled:
                return
        if verdict is None or verdict == "unsure":
            hint = checked or {
                "number": "这道同类题请输入一个数，比如 96 或 3/4。",
                "choice": "点下面的一个选项来回答就可以。",
            }.get(step.awaiting.kind.value, "可以再说具体一点吗？")
            for event in reply.block(text_block(hint)):
                yield event
            for event in self.finish_turn(turn, reply):
                yield event
            return
        mistake = step.mistake_for(answer) if verdict == "incorrect" else None
        self.record_evidence(step, answer, verdict, "program", None)
        self.ledger.answered(step, verdict)
        # 同类题的答案核验过才走到这里：对错能断言，标在作答上；程序写的那句话是老师的话，不是卡片
        for event in reply.block(verdict_block(verdict)):
            yield event
        if verdict == "correct":
            praise = text_of(step.on_correct)
            blocks = [*([text_block(praise)] if praise else []), text_block("同类题也做对了！")]
        else:
            said = self._reference_feedback(step, verdict, mistake, checked)
            # 纠错的话可能教会答案：和原来的纠错反馈一样按帮助记账
            for event in reply.block(text_block(said), assistance=1 if may_help(said) else 0):
                yield event
            blocks = (
                [
                    *variant.solution,
                    text_block("没关系，先看看这道同类题的讲解，之后再独立试一次。"),
                ]
                if self.ledger.completed
                else []
            )
        for event in reply.blocks_of(blocks):
            yield event
        outcome = self.outcome() if self.ledger.completed else None
        for event in self.finish_turn(turn, reply, outcome=outcome):
            yield event

    # ------------------------------------------------------------ 提示与指令

    async def _hint(self, turn: Turn, *, refusal: bool = False) -> AsyncIterator[TutorEvent]:
        """提示：账本决定能不能给、给几级；文字能现写就现写（hints.py）。"""
        turn.record = turn.input
        reply = Reply(self, "正在准备提示…")
        step = self.current_step
        assert step is not None
        state = self.ledger.grant_hint(self.policy, self.now())
        blocks: list[dict] = []
        if not state.available:
            message = self._locked_message(state)
            blocks.append(text_block(f"{REFUSAL}{message}" if refusal else message))
        else:
            level = self.ledger.record(step.id).hint_level
            text = await hints.hint_text(self, turn, step, level)
            if turn.cancelled:
                return
            if refusal:
                blocks.append(text_block(f"{REFUSAL}先给你一个提示："))
            blocks.append({"type": "hint", "level": level, "markdown": text})
        for event in reply.blocks_of(blocks):
            yield event
        for event in self.finish_turn(turn, reply):
            yield event

    def _locked_message(self, state: HintState) -> str:
        if state.locked_reason == HintLockReason.need_attempts:
            return (
                f"完整讲解要在你自己尝试 {self.policy.attempts_required_for_full_solution} 次之后才能看，"
                f"还差 {state.attempts_needed or 1} 次。错了也没关系，先试试看！"
            )
        if state.locked_reason == HintLockReason.max_reached:
            return "提示已经全部给你了。照着讲解，把这一步的答案写出来吧！"
        return "先按刚才的提示试一试，写下你的想法，再来拿下一个提示。"

    async def _solved_it(self, turn: Turn) -> AsyncIterator[TutorEvent]:
        """学生说“我已经做出来了”：直接摆出最终核对（变式里就请他在下面作答）。"""
        turn.record = turn.input
        reply = Reply(self, "好的…")
        if self.ledger.in_variant:
            blocks = [text_block("太好了！把你的答案填在下面，我来检查。")]
        else:
            final = self.next_final()
            self.ledger.show(final.id, self.now())
            blocks = [text_block("太好了！直接把你的最终答案告诉我，我来帮你检查。"), *final.ask]
        for event in reply.blocks_of(blocks):
            yield event
        for event in self.finish_turn(turn, reply):
            yield event

    async def _skip(self, turn: Turn) -> AsyncIterator[TutorEvent]:
        turn.record = turn.input
        reply = Reply(self, "好的…")
        if not self.ledger.in_variant:
            for event in self.finish_turn(turn, reply):
                yield event
            return
        for event in reply.block(text_block("好的，今天先到这里。这道同类题之后再练。")):
            yield event
        self.ledger.skip_variant()
        for event in self.finish_turn(turn, reply, outcome=self.outcome()):
            yield event

    async def _command(self, turn: Turn, command: TutorCommand) -> AsyncIterator[TutorEvent]:
        """“我不懂这一步”“换个说法”：交给 Agent 换一种讲法；变式是独立作答，不讲解。"""
        turn.record = turn.input
        reply = Reply(self, "换个说法…")
        if self.ledger.in_variant:
            for event in reply.block(
                text_block("这道同类题要你自己独立完成。卡住了可以点「给我提示」。")
            ):
                yield event
            for event in self.finish_turn(turn, reply):
                yield event
            return
        label = "我不懂这一步" if command == TutorCommand.dont_understand else "换个说法"
        observation = Observation(
            kind="command",
            text=f"学生点了「{label}」（当前这一问：{self.ledger.current}）。"
            + (
                "\n学生圈选了以下内容并请求解释；这是提问，不是作答：\n"
                + student_content("圈选内容", turn.input.focus_text)
                if isinstance(turn.input, CommandInput) and turn.input.focus_text
                else ""
            ),
            step_id=self.ledger.current,
        )
        async for event in self._decide(turn, reply, observation, []):
            yield event

    async def _explain(self, turn: Turn) -> AsyncIterator[TutorEvent]:
        """直接看完整板书，不代替学生作答；未完成会话的帮助暴露由 Reply 记录。"""
        if not self.planned:
            async for event in self._ensure_lesson(turn):
                yield event
        if turn.cancelled:
            return
        reply = Reply(self, "正在备课板书…")
        blocked = explain.gate(self)
        if blocked is not None:
            # 板书页把 feedback 块当提示条显示（explain_controller.dart），不进讲题对话的这条不改
            for event in reply.block(feedback_block(blocked)):
                yield event
        elif self.explained:
            for event in explain.replay(self, reply):
                yield event
        else:
            async with aclosing(explain.generate(self, turn, reply)) as events:
                async for event in events:
                    yield event
        if turn.cancelled:
            return
        for event in reply.complete():
            yield event

    # ------------------------------------------------------------ Agent 决策与降级

    async def _decide(
        self, turn: Turn, reply: Reply, observation: Observation, prelude: list[dict]
    ) -> AsyncIterator[TutorEvent]:
        """把这一轮交给 Agent。它的提议没过底线、学生还没看到它的讲解时，告诉它哪里不行、让它重新决定一次
        （已经说出的回应 ack 不算：重新决定时告诉它说过什么，不再重复）；
        模型不可用、预算用尽、超时，或者重新决定也不行，走降级路线。"""
        for event in reply.blocks_of(prelude):
            yield event
        stream: TurnStream | None = None
        if stuck.forced(self.ledger):
            # 连续答错到了上限：不管 Agent 怎么想，现在就停下来问他（不调模型）。这次作答没有 Agent 来回应：
            # 判定能断言就先补上备课写好的那句（纠错的话按帮助记账），和以前的纠错反馈一样
            if observation.fallback and not observation.acked:
                helped = observation.verdict != "correct" and may_help(observation.fallback)
                for event in reply.block(
                    text_block(observation.fallback), assistance=1 if helped else 0
                ):
                    yield event
            self.record_decision("program", "连续答错到了上限，停下来问他", None)
            async for event in self._check_in(turn, reply):
                yield event
            return
        reason = "教学模型不可用或决策次数已达上限"
        proposal: dict | None = None
        asked = observation  # 给模型看的这一轮（重新决定时带上被拒的原因）
        loop = asyncio.get_running_loop()
        began = loop.time()
        for attempt in range(2):
            if not (self.deps.harness.available(Tier.light) and self.calls < MAX_DECISIONS):
                break
            self.calls += 1
            stream = TurnStream(self, turn, reply, asked)
            retry: str | None = None
            try:
                async for event in stream.events():
                    yield event
                return
            except Fallback as error:
                reason, retry = str(error)[:400], error.retry
            except Exception as error:
                if stream.committed:
                    raise  # 模型的决定已经生效：不能再换成降级路线，让 Runner 按检查点回滚这一轮
                log.warning("tutor.decide fell back for %s: %r", self.id, error)
                reason = str(error)[:400] or type(error).__name__
            proposal = stream.partial()
            if stream.read_verdict is not None and stream.read_verdict != "unsure":
                # Agent 已经读出了判定（记了账），只是后面的决定没过底线：按这次作答的判定走
                observation = replace(
                    observation, kind="answered", read=False, verdict=stream.read_verdict
                )
            if (
                retry is None
                or attempt
                or stream.committed
                or turn.cancelled
                or loop.time() - began > RETRY_WITHIN_S
            ):
                break
            self.record_decision("rejected", reason, proposal)
            asked = replace(
                asked,
                text=asked.text
                + f"\n你刚才的决定没被采用：{retry}这一轮重新决定（学生还没看到你的讲解）。",
                read=asked.read and stream.read_verdict is None,
                shown="；".join(x for x in (asked.shown, stream.ack_shown) if x),
                acked=asked.acked or stream.acked,
                # 上一次读出了判定却没写回应：重新决定的这一次也没写的话，补的就是那一句
                fallback=asked.fallback or stream.fallback_response(),
            )
        if turn.cancelled:
            return
        self.record_decision("fallback", reason, proposal)
        # 降级时回应作答：ack 没说出来，就补上备课写好的话（判定能断言时），或读出判定的那一句
        if stream is not None:
            respond = stream.fallback_response()
        else:
            respond = "" if observation.acked else observation.fallback
        async for event in self._fallback(turn, reply, observation, respond=respond):
            yield event

    # ------------------------------------------------------------ 卡住了怎么办

    async def _check_in(self, turn: Turn, reply: Reply) -> AsyncIterator[TutorEvent]:
        """程序兜底的询问：固定的一句话 + 三选一，没有模型参与。"""
        step = self.checkin_step()
        self.ledger.begin_check_in()
        blocks = [{"type": "text", "markdown": stuck.BACKSTOP_MESSAGE}, *step.ask]
        for event in reply.blocks_of(blocks):
            yield event
        for event in self.finish_turn(turn, reply):
            yield event

    async def _checked_in(self, turn: Turn, answer: ChoiceInput) -> AsyncIterator[TutorEvent]:
        """学生回答了询问：再试试交回 Agent 接着带；看完整讲解、今天先到这里由程序直接办。"""
        self.ledger.resume()
        turn.record = TextInput(text=stuck.LABELS[answer.key])
        if answer.key == stuck.STOP:
            stream = self._stop(turn)
        elif answer.key == stuck.EXPLAIN:
            stream = self._full_solution(turn)
        else:
            observation = Observation(
                kind="command",
                text=f"{stuck.RETRY_NOTE}（当前这一问：{self.ledger.current}）",
                step_id=self.ledger.current,
            )
            stream = self._decide(turn, Reply(self, "好的…"), observation, [])
        async with aclosing(stream) as events:
            async for event in events:
                yield event

    async def _full_solution(self, turn: Turn) -> AsyncIterator[TutorEvent]:
        """“看这道题的完整讲解”：直接给原题最终核对的第 4 级提示，然后回到最终核对，答案仍要他自己写出来。"""
        reply = Reply(self, "正在准备讲解…")
        final = self.next_final()
        self.ledger.show(final.id, self.now())
        self.ledger.grant_full_solution(final.id)
        text = await hints.hint_text(self, turn, final, HintPolicy.MAX_LEVEL)
        if turn.cancelled:
            return
        blocks = [
            text_block(stuck.EXPLAIN_NOTE),
            {"type": "hint", "level": HintPolicy.MAX_LEVEL, "markdown": text},
            *final.ask,
        ]
        for event in reply.blocks_of(blocks):
            yield event
        for event in self.finish_turn(turn, reply):
            yield event

    async def _stop(self, turn: Turn) -> AsyncIterator[TutorEvent]:
        """“今天先到这里”：没解出来也能结束。给答案和方法卡，不出变式；结果里 solved=false，答错过的算证据。"""
        reply = Reply(self, "好的…")
        summary = self.script.summary
        blocks = [text_block(stuck.STOP_NOTE)]
        if summary.final_answer:
            blocks.append({"type": "text", "markdown": f"这道题的答案：{summary.final_answer}"})
        blocks += [
            *summary.extra,
            {"type": "summary", "title": summary.title, "points": summary.points},
        ]
        self.ledger.finish()
        for event in reply.blocks_of(blocks):
            yield event
        for event in self.finish_turn(turn, reply, outcome=self.outcome()):
            yield event

    async def _fallback(
        self, turn: Turn, reply: Reply, observation: Observation, *, respond: str = ""
    ) -> AsyncIterator[TutorEvent]:
        """降级路线：没有 Agent 也是完整的一轮。答对了问下一个没做过的检查点（或最终核对），
        答错了留在这一问（对错标记已经发了），读不了的话请他用选项或数字回答。
        respond：ack 没说出来时补的回应（备课写好的话，_decide 定），作为老师的话放在最前面。"""
        current = self.current_step
        if respond:
            # 纠错的话可能教会答案：没答对时按帮助记账（和讲解的句子同一条规则）
            helped = observation.verdict != "correct" and may_help(respond)
            for event in reply.block(text_block(respond), assistance=1 if helped else 0):
                yield event
        blocks: list[dict] = []
        if observation.kind == "said":
            blocks.append(
                text_block(
                    "还不能确认这一步，可以再说说你的想法，或者用选项、数字来回答。"
                    if observation.read
                    else "最终答案请在下面的答题区提交，我来核对。"
                )
            )
        elif observation.kind == "command" and current is not None:
            blocks += current.rephrase or [
                text_block(
                    f"换个角度想：{current.hints[0]}"
                    if current.hints
                    else "我们再读一遍题目，找找关键条件。"
                )
            ]
        elif observation.kind == "answered" and observation.verdict != "correct" and current:
            record = self.ledger.record(current.id)
            if record.attempts >= 2 and record.hint_level == 0:
                blocks.append(text_block("卡住了也没关系，可以点下面的「给我提示」。"))
            elif not respond and not observation.acked:
                # 没核验的一问没对上、模型又不在：不能说对错，但也别一句话都没有就留在这一问
                blocks.append(text_block("我们再一起看看这一步。"))
        step = self._fallback_step(observation)
        if observation.kind == "start" or step.id != self.ledger.current:
            self.ledger.show(step.id, self.now())
            blocks += step.ask
        for event in reply.blocks_of(blocks):
            yield event
        for event in self.finish_turn(turn, reply):
            yield event

    def _fallback_step(self, observation: Observation) -> ScriptStep:
        script, ledger = self.script, self.ledger
        open_steps = [s for s in script.teaching if not ledger.passed(s.id) and not s.generated]
        if observation.kind == "start":
            entry = next((e for e in self.evidence if e.id == "practice-entry"), None)
            if entry is not None and entry.verdict == "correct":
                return self.next_final()
            if entry is not None and entry.misconception:
                for step in script.teaching:
                    if any(m.misconception == entry.misconception for m in step.mistakes):
                        return step
            return open_steps[0] if open_steps else self.next_final()
        current = self.current_step
        if observation.kind == "answered" and observation.verdict == "correct":
            if current is not None and current in script.teaching:
                later = script.teaching[script.teaching.index(current) + 1 :]
                following = [s for s in later if not ledger.passed(s.id) and not s.generated]
                if following:
                    return following[0]
            return open_steps[0] if open_steps else self.next_final()
        if current is None:
            return open_steps[0] if open_steps else self.next_final()
        return current


def final_numbers(script: TutorScript, problem: Problem) -> tuple[str, ...]:
    """原题最终答案里要保护的数。公开条件数字由守卫豁免，但显式答案断言不豁免。

    有核验值（现场备课的数值 / 式子答案）就只保护它们和式子里的数：答案那句话常带着算式
    （"(-3)^2-(-(-3))=9-3=6"），指数、中间结果都不是答案。没有核验值（选择题、题库脚本）就从答案那句话里取数；
    选择题只取正确选项里的数，解析里的其他数是推理过程，全保护会把"当 a=0 时……"这类问题也拦掉。"""
    summary = script.summary
    if not summary.final_values:
        source = summary.final_answer or ""
        finals = script.finals
        if len(finals) == 1 and isinstance(finals[0].accept, ChoiceAnswer):
            keys = finals[0].accept.keys
            source = " ".join(c.text for c in finals[0].awaiting.choices if c.key.lower() in keys)
        return tuple(_NUMBER.findall(source))
    candidates: list[str] = []
    for value in summary.final_values:
        candidates.append(value)
        if _PLAIN_NUMBER.fullmatch(normalize_math(value).strip()) is None:
            candidates.extend(_NUMBER.findall(normalize_math(value)))
    return tuple(dict.fromkeys(candidates))


_NUMBER = re.compile(r"-?\d+(?:\.\d+)?")
_PLAIN_NUMBER = re.compile(r"-?\d+(?:\.\d+)?(?:/\d+(?:\.\d+)?)?")


def asks_for_answer(text: str) -> bool:
    return "答案" in text and any(word in text for word in ("告诉", "直接", "给我"))


def _advances(answer: StudentInput) -> bool:
    """会让讲题往前走的输入：处理前必须先备好课（要提示、我不懂、换个说法不用等）。"""
    if isinstance(answer, HintRequestInput):
        return False
    return not (
        isinstance(answer, CommandInput)
        and answer.command in (TutorCommand.dont_understand, TutorCommand.rephrase)
    )


def _input_text(answer: StudentInput) -> str:
    match answer:
        case TextInput(text=text):
            return text
        case NumberInput(value=value):
            return value
        case ChoiceInput(key=key):
            return key
        case CommandInput(command=command, focus_text=focus):
            return f"{command.value}: {focus}" if focus else command.value
        case HintRequestInput():
            return "请求提示"
    return ""


def lookup(bank: QuestionBank, problem: Problem) -> BankEntry | None:
    entry = bank.by_id(problem.id)
    if entry is None:
        match = bank.search(problem.stem, [o.text for o in problem.options])
        entry = match.entry if match else None
    return entry
