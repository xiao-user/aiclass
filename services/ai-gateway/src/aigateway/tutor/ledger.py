"""账本：程序守的规则（docs/tech/learning-agent-runtime.md 5.3）。

判定记账、提示解锁、是否解出原题、变式、进度、结果都在这里；它不决定“下一步教什么”，那是 Agent 的事。
- 判定只来自答题模块：选项、数值、式子由程序判（answers.py，与客户端 answer_matcher.dart 一致）
- 提示解锁按家长设置的严格度（hint_policy.py，与客户端一致），每个检查点各记各的
- 原题的最终核对全部判对才算解出；之后进入变式（独立作答，两次没做对就结束）
"""

from __future__ import annotations

from datetime import datetime
from typing import Literal

from pydantic import BaseModel, Field

from ..protocol.base import ErrorCause, HintLockReason
from ..protocol.problem import Problem
from ..protocol.tutor import (
    ChoiceInput,
    HintState,
    NumberInput,
    SessionOutcome,
    StepProgress,
    StudentInput,
    TextInput,
    VariantOutcome,
)
from .answers import AnyAnswer, ChoiceAnswer, ExpressionAnswer, NumberAnswer, TextAnswer
from .hint_policy import HintPolicy
from .script import ScriptStep, TutorScript

Verdict = Literal["correct", "partial", "incorrect", "unsure"]


def judge(step: ScriptStep, answer: StudentInput) -> Verdict | None:
    """程序能判就判：对 / 错；判不了（例如期望一个数，学生写了一句话）返回 None。
    文字答案（TextAnswer）程序不判：交给读学生的话的那一方（Agent 或最终核对的文字判题）。"""
    if not isinstance(answer, ChoiceInput | NumberInput | TextInput):
        return None
    accept = step.accept
    if isinstance(accept, TextAnswer | AnyAnswer) or not accept.can_evaluate(answer):
        return None
    return "correct" if accept.matches(answer) else "incorrect"


class StepRecord(BaseModel):
    attempts: int = Field(default=0, ge=0)  # 这一问答错 / 部分正确的次数（L4 解锁看它）
    since_hint: int = Field(default=0, ge=0)  # 上一次看提示之后又试了几次（L2、L3 解锁看它）
    hint_level: int = Field(default=0, ge=0, le=4)
    last_hint_at: datetime | None = None
    shown_at: datetime | None = None
    passed: bool = False


class VariantRecord(BaseModel):
    entered: bool = False  # 做对原题之后进入过变式（做完、没做对、跳过都算）
    attempts: int = Field(default=0, ge=0)
    hints_used: int = Field(default=0, ge=0)
    hint_level: int = Field(default=0, ge=0, le=4)
    # 独立做对（最深只看到 L2）为 True；跳过为 None
    correct: bool | None = None
    answer_correct: bool | None = None


class HelpExposure(BaseModel):
    step_id: str
    level: int = Field(ge=1, le=4)
    variant: bool = False
    # 只有显式提示/完整解法消耗提示阶梯；普通纠错解释只影响独立性。
    hint_request: bool = False
    # sent 是“准备交付，可能已看到”，不是物理屏幕的显示确认。
    delivery: Literal["sent"] = "sent"


class HelpHistory(BaseModel):
    """不可撤回的帮助暴露。与教学状态分开，按块 ID 幂等；发送前保守持久化。"""

    known: bool = True
    baseline_hints: int = 0
    baseline_variant_hints: int = 0
    blocks: dict[str, HelpExposure] = Field(default_factory=dict)

    def reconcile(self, ledger: Ledger) -> None:
        main = [e for e in self.blocks.values() if not e.variant]
        variant = [e for e in self.blocks.values() if e.variant]
        ledger.hints_used = max(ledger.hints_used, self.baseline_hints + len(main))
        ledger.max_hint_level = max([ledger.max_hint_level, *(e.level for e in main)])
        ledger.variant.hints_used = max(
            ledger.variant.hints_used, self.baseline_variant_hints + len(variant)
        )
        ledger.variant.hint_level = max([ledger.variant.hint_level, *(e.level for e in variant)])
        for exposure in self.blocks.values():
            if not exposure.hint_request:
                continue
            rec = ledger.record(exposure.step_id)
            rec.hint_level = max(rec.hint_level, exposure.level)


class Ledger(BaseModel):
    current: str = ""
    stage: Literal["main", "variant", "done"] = "main"
    steps: dict[str, StepRecord] = Field(default_factory=dict)
    # 原题的帮助用量与答错次数（变式另记）
    hints_used: int = Field(default=0, ge=0)
    max_hint_level: int = Field(default=0, ge=0, le=4)
    wrong_attempts: int = Field(default=0, ge=0)
    # 参考已核验的客观错答，与教学解释/模型参考下的尝试分开；旧状态保守按 0。
    verified_wrong_attempts: int = Field(default=0, ge=0)
    solved: bool = False
    # 卡住了怎么办（stuck.py）：连续答错几次（任何一次答对清零）、停下来问过几次、上次问的时候累计答错几次、
    # 现在摆着的是不是那道询问。旧检查点没有这些字段，按 0 / 否读
    consecutive_wrong: int = Field(default=0, ge=0)
    check_ins: int = Field(default=0, ge=0)
    wrong_at_check_in: int = Field(default=0, ge=0)
    checkin: bool = False
    variant: VariantRecord = Field(default_factory=VariantRecord)
    turn_counter: int = Field(default=0, ge=0)
    block_counter: int = Field(default=0, ge=0)

    # ------------------------------------------------------------ 查询

    @property
    def completed(self) -> bool:
        return self.stage == "done"

    @property
    def in_variant(self) -> bool:
        return self.stage == "variant"

    def record(self, step_id: str) -> StepRecord:
        if step_id not in self.steps:
            self.steps[step_id] = StepRecord()
        return self.steps[step_id]

    def passed(self, step_id: str) -> bool:
        return step_id in self.steps and self.steps[step_id].passed

    def finals_passed(self, script: TutorScript) -> bool:
        finals = script.finals
        return bool(finals) and all(self.passed(s.id) for s in finals)

    def hint_state(self, policy: HintPolicy, now: datetime) -> HintState:
        if self.completed:
            return HintState(available=False, locked_reason=HintLockReason.max_reached)
        rec = self.record(self.current)
        return policy.evaluate(
            used_level=rec.hint_level,
            attempts_in_step=rec.attempts,
            attempts_since_last_hint=rec.since_hint,
            since_last_hint=now - (rec.last_hint_at or rec.shown_at or now),
        )

    def progress(self, script: TutorScript) -> StepProgress:
        """做对了几个备课检查点（AI 现出的小问题不算）；解出原题就是全部，哪怕中间没逐步做。"""
        prepared = [s.id for s in script.steps if not s.generated]
        total = max(len(prepared), 1)
        if self.solved:
            return StepProgress(done=total, total=total)
        return StepProgress(done=min(sum(self.passed(i) for i in prepared), total), total=total)

    # ------------------------------------------------------------ 记账

    def show(self, step_id: str, now: datetime) -> None:
        """摆出这一问（答题模块等它的回答）。第一次摆出的时间供“停留 60 秒解锁下一级提示”用。"""
        self.current = step_id
        rec = self.record(step_id)
        if rec.shown_at is None:
            rec.shown_at = now

    def answered(self, step: ScriptStep, verdict: Verdict, *, objective: bool = False) -> None:
        """记一次作答的判定。部分正确按没做对记；没把握不记。"""
        if verdict == "unsure":
            return
        rec = self.record(step.id)
        if self.in_variant:
            if verdict == "correct":
                self.variant.answer_correct = True
                self.variant.correct = self.variant.hint_level < 3
                self.stage = "done"
                return
            self.variant.attempts += 1
            rec.attempts += 1
            rec.since_hint += 1
            if self.variant.attempts >= 2:
                self.variant.correct = False
                self.variant.answer_correct = False
                self.stage = "done"
            return
        if verdict == "correct":
            rec.passed = True
            self.consecutive_wrong = 0
            return
        rec.attempts += 1
        rec.since_hint += 1
        self.wrong_attempts += 1
        self.verified_wrong_attempts += int(objective)
        self.consecutive_wrong += 1

    def grant_hint(self, policy: HintPolicy, now: datetime) -> HintState:
        """学生要提示：按规则能给就给下一级并记账；返回给之前的状态（available 为假就是不给）。"""
        state = self.hint_state(policy, now)
        if not state.available:
            return state
        rec = self.record(self.current)
        rec.hint_level = state.next_level
        rec.since_hint = 0
        rec.last_hint_at = now
        if self.in_variant:
            self.variant.hints_used += 1
            self.variant.hint_level = max(self.variant.hint_level, rec.hint_level)
        else:
            self.hints_used += 1
            self.max_hint_level = max(self.max_hint_level, rec.hint_level)
        return state

    def entry(self, *, incorrect: bool, hints: int, objective: bool = False) -> None:
        """练习入口带来的作答与已用提示。"""
        if incorrect:
            self.verified_wrong_attempts += int(objective)
            self.wrong_attempts += 1
            self.consecutive_wrong += 1
        self.hints_used = max(self.hints_used, hints)
        self.max_hint_level = max(self.max_hint_level, min(hints, 4))

    def begin_check_in(self) -> None:
        """摆出“卡住了”的询问：记一次，并记下现在累计答错几次（之后要再答错这么多次才会再问）。"""
        self.checkin = True
        self.check_ins += 1
        self.wrong_at_check_in = self.wrong_attempts

    def resume(self) -> None:
        """学生没有选询问的选项，而是继续做：询问到此为止，现在这一问照旧。"""
        self.checkin = False

    def grant_full_solution(self, step_id: str) -> None:
        """学生在询问里选了看完整讲解：直接给这一问的第 4 级提示（解锁条件由询问的选项把关）。"""
        rec = self.record(step_id)
        rec.hint_level = 4
        rec.since_hint = 0
        self.hints_used += 1
        self.max_hint_level = 4

    def solve(self) -> None:
        self.solved = True

    def start_variant(self, step_id: str, now: datetime) -> None:
        self.stage = "variant"
        self.variant.entered = True
        self.show(step_id, now)

    def finish(self) -> None:
        self.stage = "done"

    def skip_variant(self) -> None:
        self.variant.correct = None
        self.stage = "done"

    def next_turn_id(self, session_id: str) -> str:
        self.turn_counter += 1
        return f"{session_id}-t{self.turn_counter}"

    def next_block_id(self, turn_id: str) -> str:
        block_id = f"{turn_id}-b{self.block_counter}"
        self.block_counter += 1
        return block_id

    # ------------------------------------------------------------ 结果

    @property
    def struggled(self) -> bool:
        return self.wrong_attempts > 0 or self.max_hint_level >= 3

    def counts_as_evidence(self, uncertain: bool) -> bool:
        """这次讲题能不能当学情的客观证据：备课有把握，并且解出了、或答错过。
        没解出来又一次都没答错的（比如还没开始就走了）说明不了什么。"""
        return not uncertain and (self.solved or self.verified_wrong_attempts > 0)

    def outcome(
        self,
        script: TutorScript,
        problem: Problem,
        *,
        error_cause: ErrorCause | None = None,
        diagnosis: str | None = None,
        focus_skill: str | None = None,
    ) -> SessionOutcome:
        summary = script.summary
        result_struggled = self.verified_wrong_attempts > 0 or self.max_hint_level >= 3
        return SessionOutcome(
            solved=self.solved,
            evidence_eligible=self.counts_as_evidence(not script.answers_trusted),
            answer_status=script.assessment.status,
            answer_source=script.assessment.source,
            hints_used=self.hints_used,
            max_hint_level=self.max_hint_level,
            wrong_attempts=self.verified_wrong_attempts,
            variant_correct=self.variant.correct,
            final_answer=summary.final_answer,
            method_points=summary.points,
            knowledge_point_ids=problem.knowledge_point_ids or script.knowledge_point_ids,
            variant_outcome=self._variant_outcome(script),
            suggested_error_cause=error_cause if result_struggled else None,
            diagnosis=diagnosis if result_struggled else None,
            focus_skill=focus_skill if result_struggled else None,
        )

    def _variant_outcome(self, script: TutorScript) -> VariantOutcome | None:
        variant = script.variant
        if variant is None or not self.variant.entered:
            return None
        answer = variant.step.accept
        label = variant.final_answer
        if not label:
            if isinstance(answer, NumberAnswer):
                label = f"{answer.value:g}"
            elif isinstance(answer, ExpressionAnswer):
                label = answer.expression
            elif isinstance(answer, ChoiceAnswer):
                label = "；".join(
                    f"{c.key.upper()}. {c.text}"
                    for c in variant.step.awaiting.choices
                    if c.key.lower() in answer.keys
                )
            elif isinstance(answer, TextAnswer):
                label = "；".join(answer.accepted)
        methods = [str(item) for block in variant.solution for item in block.get("items", [])]
        return VariantOutcome(
            problem=variant.problem,
            correct=self.variant.answer_correct,
            hints_used=self.variant.hints_used,
            max_hint_level=self.variant.hint_level,
            wrong_attempts=self.variant.attempts,
            final_answer=label,
            method_points=methods or script.summary.points,
            evidence_eligible=script.variant_assessment.eligible,
            answer_status=script.variant_assessment.status,
        )
