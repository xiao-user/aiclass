"""讲题引擎：程序决定"怎么教"（docs/tech/ai-gateway.md 5.1）。

从客户端 MockTutorEngine（apps/pad/lib/features/tutor/data/mock/mock_tutor_engine.dart）移植，
行为与测试用例保持一致。网关版多两件事：
- 脚本处理不了的输入（答非所问、没有准备"换个说法"），在计划里附上 assist，
  由服务层交给模型回应；没有模型时使用计划里的固定回复
- extend()：后台备课完成后，把生成的步骤接到"读懂题意"之后
"""

from __future__ import annotations

import re
from collections.abc import Callable
from dataclasses import dataclass, replace
from datetime import datetime
from typing import Any, Literal

from ..education.guards import ProtectedAnswer
from ..harness.tools.mathtools import normalize_math
from ..protocol.base import FeedbackTone, HintLockReason, TutorCommand, TutorPhase
from ..protocol.blocks import TUTOR_BLOCK
from ..protocol.problem import Problem
from ..protocol.tutor import (
    AwaitingInput,
    CommandInput,
    HintRequestInput,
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
from .judging import Judgment
from .script import ScriptStep, ScriptSummary, TutorScript
from .teaching import GENERATED_PREFIX, TeachingState

_NUMBER = re.compile(r"-?\d+(?:\.\d+)?")
_PLAIN_NUMBER = re.compile(r"-?\d+(?:\.\d+)?(?:/\d+(?:\.\d+)?)?")


def _final_numbers(
    summary: ScriptSummary, stem: str, choice_text: str | None = None
) -> tuple[str, ...]:
    """原题最终答案里要保护的数（题干里本来就有的数除外）。

    有核验值（现场备课）就只保护它们：答案那句话常带着算式，例如"(-3)^2-(-(-3))=9-3=6"，
    指数、中间结果都不是答案，保护它们会把"(-3)^2 等于多少"这样合理的新问题也拦掉。
    核验值写成式子或带文字时（"x=3 或 x=-1"），里面的数也要保护。
    没有核验值（选择题、题库脚本、旧的检查点）就从答案那句话里取数；选择题的答案是选项本身，
    只取正确选项里的数（`choice_text`）：解析里的其他数是推理过程，由各步的答案保护，
    全保护会把"当 a=0 时……"这类只是用到已知数的新问题也拦掉。
    """
    if not summary.final_values:
        source = (summary.final_answer or "") if choice_text is None else choice_text
        return tuple(n for n in _NUMBER.findall(source) if n not in stem)
    candidates: list[str] = []
    for value in summary.final_values:
        candidates.append(value)
        if _PLAIN_NUMBER.fullmatch(normalize_math(value).strip()) is None:
            candidates.extend(_NUMBER.findall(normalize_math(value)))
    return tuple(dict.fromkeys(n for n in candidates if n not in stem))


@dataclass(frozen=True)
class Assist:
    """需要模型协助的情况。fallback 仍在计划的 blocks 里，模型不可用时直接用。"""

    kind: Literal["cannot_evaluate", "rephrase", "scaffold"]
    student_text: str = ""


@dataclass(frozen=True)
class TurnPlan:
    turn_id: str
    status: str
    blocks: list[Any]  # 协议中的 TutorBlock
    phase: TutorPhase
    awaiting: AwaitingInput
    hint: HintState
    progress: StepProgress | None = None
    outcome: SessionOutcome | None = None
    assist: Assist | None = None


def _feedback(tone: FeedbackTone, markdown: str) -> dict[str, Any]:
    return {"type": "feedback", "tone": tone.value, "markdown": markdown}


# 两次求解对不上时告诉学生（ai-gateway.md 5.6）
UNCERTAIN_NOTICE = "这道题我不太有把握，讲完以后建议再问问老师。"


class TutorEngine:
    def __init__(
        self,
        *,
        session_id: str,
        problem: Problem,
        script: TutorScript,
        policy: HintPolicy,
        now: Callable[[], datetime],
        assist_available: bool = False,
    ) -> None:
        self.session_id = session_id
        self.problem = problem
        self.script = script
        self.policy = policy
        self._now = now
        # 为 True 时，脚本外的输入交给模型处理，不再用提示顶替"换个说法"
        self.assist_available = assist_available

        self._step_index = 0
        self._in_variant = False
        self._completed = False
        self._turn_counter = 0
        self._block_counter = 0

        self._attempts_in_step = 0
        self._attempts_since_hint = 0
        self._hint_level = 0
        self._last_hint_at: datetime | None = None
        self._step_started_at = now()

        self._hints_used = 0
        self._max_hint_level = 0
        self._wrong_attempts = 0
        self._variant_attempts = 0
        self._variant_hint_level = 0
        self._variant_correct: bool | None = None
        self._variant_answer_correct: bool | None = None
        self._variant_hints_used = 0
        self._main_solved = False
        self._teaching = TeachingState()

    # ------------------------------------------------------------ 查询

    @property
    def step(self) -> ScriptStep:
        if self._in_variant:
            assert self.script.variant is not None
            return self.script.variant.step
        return self.script.steps[self._step_index]

    @property
    def active_problem(self) -> Problem:
        if self._in_variant:
            assert self.script.variant is not None
            return self.script.variant.problem
        return self.problem

    @property
    def completed(self) -> bool:
        return self._completed

    @property
    def on_last_step(self) -> bool:
        return not self._in_variant and self._step_index == len(self.script.steps) - 1

    @property
    def wrong_attempts(self) -> int:
        return self._wrong_attempts

    @property
    def hints_used(self) -> int:
        return self._hints_used

    @property
    def max_hint_level(self) -> int:
        return self._max_hint_level

    @property
    def progress(self) -> StepProgress:
        """学生做对了几个备课步骤。AI 现出的小问题不算；原题做对了就是全部，哪怕中间没逐步做。"""
        prepared = [s.id for s in self.script.steps if not s.id.startswith(GENERATED_PREFIX)]
        total = max(len(prepared), 1)
        if self._main_solved:
            return StepProgress(done=total, total=total)
        done = len(set(prepared) & set(self._teaching.passed))
        return StepProgress(done=min(done, total), total=total)

    def _correct_option_text(self) -> str | None:
        """原题最终验证是选择题时，正确选项的文字；不是选择题就是 None。"""
        final = self.script.steps[-1]
        if not isinstance(final.accept, ChoiceAnswer):
            return None
        options = self.problem.options or final.awaiting.choices
        return " ".join(o.text for o in options if o.key.lower() in final.accept.keys)

    def protected_final_answers(self) -> list[ProtectedAnswer]:
        """原题最终答案的保护：核验值（选择题取正确选项里的数）和最后一步（最终验证）的答案。

        AI 现出的新微问题的文字只对它们做程序拦截（decide.py）：问题自己的答案、别的步骤的答案
        是 Agent 自己的教学安排，不由数字匹配拦。
        """
        protected: list[ProtectedAnswer] = []
        summary = self.script.summary
        if summary.final_answer and not self._completed and not self._in_variant:
            numbers = _final_numbers(summary, self.problem.stem, self._correct_option_text())
            if numbers:
                protected.append(ProtectedAnswer("final", numbers))
        final = self.script.steps[-1]
        values = final.accept.protected_values()
        if values:
            protected.append(ProtectedAnswer(f"step:{final.id}", values))
        return protected

    def protected_answers(self) -> list[ProtectedAnswer]:
        """学生还没做出来的答案：最终答案、当前及以后各步的答案。"""
        protected: list[ProtectedAnswer] = []
        summary = self.script.summary
        if summary.final_answer and not self._completed and not self._in_variant:
            numbers = _final_numbers(summary, self.problem.stem, self._correct_option_text())
            if numbers:
                protected.append(ProtectedAnswer("final", numbers))
        if self._in_variant:
            steps = [self.step]
        elif self._teaching.calls or self._teaching.evidence or self._teaching.decisions:
            confirmed = {e.resource_id for e in self._teaching.evidence if e.verdict == "correct"}
            steps = [s for s in self.script.steps if s.id not in confirmed or s.id == self.step.id]
        else:
            steps = self.script.steps[self._step_index :]
        for step in steps:
            values = step.accept.protected_values()
            if values:
                protected.append(ProtectedAnswer(f"step:{step.id}", values))
        return protected

    # ------------------------------------------------------------ 计划

    def plan_start(self) -> TurnPlan:
        blocks: list[Any] = [*self.script.intro]
        if self.script.uncertain:
            blocks.append(_feedback(FeedbackTone.neutral, UNCERTAIN_NOTICE))
        return self._plan(status="正在看题…", blocks=[*blocks, *self.step.ask])

    def plan(self, input: StudentInput, judgment: Judgment | None = None) -> TurnPlan:
        if self._completed:
            # 结束之后再收到输入：阶段保持"已完成"，没有新的结果（原来的结果不变）。
            return self._plan(
                status="正在思考…",
                blocks=[
                    _feedback(
                        FeedbackTone.neutral, "这道题已经讲完啦。可以回到首页，再拍一道题试试。"
                    )
                ],
                phase=TutorPhase.completed,
            )
        match input:
            case HintRequestInput():
                return self._on_hint_request()
            case CommandInput(command=command):
                return self._on_command(command)
            case TextInput(text=text) if asks_for_answer(text):
                return self._on_answer_requested()
            case NumberInput(value=value) if asks_for_answer(value):
                return self._on_answer_requested()
            case _:
                return self._on_answer(input, judgment)

    def needs_judgment(self, input: StudentInput) -> bool:
        return (
            not self.completed
            and self.script.can_solve
            and isinstance(input, TextInput | NumberInput)
            and (
                isinstance(self.step.accept, AnyAnswer | TextAnswer)
                or (
                    not self.step.accept.can_evaluate(input)
                    and not _asks_for_explanation(
                        input.text if isinstance(input, TextInput) else input.value
                    )
                )
            )
            and not asks_for_answer(input.text if isinstance(input, TextInput) else input.value)
        )

    def plan_message(self, blocks: list[Any]) -> TurnPlan:
        """不改变教学状态的一轮，例如提醒学生回到题目上。"""
        return self._plan(status="正在思考…", blocks=blocks)

    def extend(self, tail: TutorScript) -> None:
        """把备课结果接在现有步骤之后（ai-gateway.md 5.3）。"""
        steps = list(tail.steps)
        if tail.uncertain and steps:
            # 开场时课还没备好，没法提前说"没把握"：放在备好的第一步前面
            notice = _feedback(FeedbackTone.neutral, UNCERTAIN_NOTICE)
            steps[0] = replace(steps[0], ask=[notice, *steps[0].ask])
        self.script = replace(
            tail,
            intro=self.script.intro,
            steps=[*self.script.steps, *steps],
        )

    @property
    def teaching(self) -> TeachingState:
        return self._teaching

    @property
    def in_variant(self) -> bool:
        return self._in_variant

    def remember_resource(self) -> None:
        if self._completed or self._in_variant:
            return
        self._teaching.progress[self.step.id] = {
            name: getattr(self, f"_{name}")
            for name in (
                "attempts_in_step",
                "attempts_since_hint",
                "hint_level",
                "last_hint_at",
                "step_started_at",
            )
        }

    def select_resource(self, resource: ScriptStep, *, assisted: bool = False) -> None:
        """只选择问题，无权完成会话；原题最终验证始终是最后一个资源。"""
        if self._completed or self._in_variant:
            raise ValueError("cannot route completed/variant interaction")
        self.remember_resource()
        previous_id = self.step.id
        steps = self.script.steps
        if resource.id not in {step.id for step in steps}:
            if resource.phase == TutorPhase.answer:
                raise ValueError("cannot replace final answer verification")
            steps = [*steps[:-1], resource, steps[-1]]
            self.script = replace(self.script, steps=steps)
        index = next(i for i, step in enumerate(steps) if step.id == resource.id)
        self._step_index = index
        if previous_id != resource.id:
            self._reset_step()
            self._restore_resource_progress()
        if assisted:
            self._hint_level = max(1, self._hint_level)
            self._max_hint_level = max(1, self._max_hint_level)
            self._hints_used += 1

    def _restore_resource_progress(self) -> None:
        for name, value in self._teaching.progress.get(self.step.id, {}).items():
            if name in ("last_hint_at", "step_started_at") and isinstance(value, str):
                value = datetime.fromisoformat(value)
            setattr(self, f"_{name}", value)

    def record_entry_attempt(self, *, incorrect: bool, hints_used: int) -> None:
        if incorrect:
            self._wrong_attempts += 1
        self._hints_used += hints_used
        self._max_hint_level = max(self._max_hint_level, hints_used)

    @property
    def current_assisted(self) -> bool:
        return self._hint_level > 0

    def selected_plan(self, message: str = "", *, turn_id: str | None = None) -> TurnPlan:
        """当前资源的一轮：可选的一段讲解（text 块）加上这个资源要问的问题。"""
        return self._plan(
            status="正在选择合适的下一步…",
            blocks=([{"type": "text", "markdown": message}] if message else []) + self.step.ask,
            turn_id=turn_id,
        )

    def export_state(self) -> dict:
        from .checkpoint import EngineState

        state = EngineState.model_validate(
            {name: getattr(self, f"_{name}") for name in EngineState.model_fields}
        )
        return state.model_dump(mode="json")

    def restore_state(self, data: dict) -> None:
        from .checkpoint import EngineState

        state = EngineState.model_validate(data)
        if state.step_index >= len(self.script.steps):
            raise ValueError("checkpoint step is outside script")
        if state.in_variant and self.script.variant is None:
            raise ValueError("checkpoint variant is missing")
        for name in EngineState.model_fields:
            setattr(self, f"_{name}", getattr(state, name))

    def checkpoint(self) -> Callable[[], None]:
        """记下教学状态，返回恢复函数（ai-protocol.md 4.8）。轮次、块编号不回退。"""
        script = self.script
        teaching = self._teaching.model_copy(deep=True)
        saved = (
            self._step_index,
            self._in_variant,
            self._completed,
            self._attempts_in_step,
            self._attempts_since_hint,
            self._hint_level,
            self._last_hint_at,
            self._step_started_at,
            self._hints_used,
            self._max_hint_level,
            self._wrong_attempts,
            self._variant_attempts,
            self._variant_hint_level,
            self._variant_correct,
            self._variant_answer_correct,
            self._variant_hints_used,
            self._main_solved,
        )

        def restore() -> None:
            self.script = script
            self._teaching = teaching.model_copy(deep=True)
            (
                self._step_index,
                self._in_variant,
                self._completed,
                self._attempts_in_step,
                self._attempts_since_hint,
                self._hint_level,
                self._last_hint_at,
                self._step_started_at,
                self._hints_used,
                self._max_hint_level,
                self._wrong_attempts,
                self._variant_attempts,
                self._variant_hint_level,
                self._variant_correct,
                self._variant_answer_correct,
                self._variant_hints_used,
                self._main_solved,
            ) = saved

        return restore

    # ------------------------------------------------------------ 各类输入

    def _on_answer(self, input: StudentInput, judgment: Judgment | None = None) -> TurnPlan:
        step = self.step
        if not self.needs_judgment(input):
            judgment = None
        if self.needs_judgment(input) and judgment is None:
            judgment = Judgment(verdict="uncertain", confidence=0)
        if judgment is not None:
            if judgment.confidence < 0.7 or judgment.verdict in ("uncertain", "off_topic"):
                return self._plan(
                    status="正在看你的回答…",
                    blocks=[
                        _feedback(
                            FeedbackTone.neutral,
                            judgment.feedback or "还不能确认这一步，请再说说你的想法。",
                        )
                    ],
                )
            if judgment.verdict == "correct":
                return self._on_correct()
            return self._on_wrong(input, judgment.feedback or "再检查一下条件，补充你的想法。")
        if not step.accept.can_evaluate(input):
            fallback = {
                "number": "我没太看懂。这一步只需要输入一个数，比如 96 或 3/4。",
                "choice": "点下面的一个选项来回答就可以。",
            }.get(step.awaiting.kind.value, "可以再说具体一点吗？")
            text = input.text if isinstance(input, TextInput) else ""
            return self._plan(
                status="正在看你的回答…",
                blocks=[_feedback(FeedbackTone.neutral, fallback)],
                assist=Assist("cannot_evaluate", text) if text else None,
            )
        if step.accept.matches(input):
            return self._on_correct()

        return self._on_wrong(input)

    def _on_wrong(self, input: StudentInput, feedback: str | None = None) -> TurnPlan:
        step = self.step

        self._attempts_in_step += 1
        self._attempts_since_hint += 1
        if self._in_variant:
            self._variant_attempts += 1
        else:
            self._wrong_attempts += 1

        targeted = next((m for m in step.mistakes if m.match.matches(input)), None)
        if feedback:
            blocks: list[Any] = [_feedback(FeedbackTone.corrective, feedback)]
        elif targeted is not None:
            blocks: list[Any] = [_feedback(FeedbackTone.corrective, targeted.feedback)]
        elif step.on_wrong:
            blocks = [*step.on_wrong]
        else:
            blocks = [_feedback(FeedbackTone.corrective, "还差一点，再检查一下这一步。")]

        if self._in_variant and self._variant_attempts >= 2:
            self._variant_correct = False
            self._variant_answer_correct = False
            assert self.script.variant is not None
            return self._complete(
                [
                    *blocks,
                    *self.script.variant.solution,
                    _feedback(
                        FeedbackTone.neutral,
                        "没关系，先看看这道同类题的讲解，之后再独立试一次。",
                    ),
                ]
            )
        if self._attempts_in_step >= 2 and self._hint_level == 0:
            blocks.append(
                _feedback(FeedbackTone.neutral, "卡住了也没关系，可以点下面的「给我提示」。")
            )
        text = input.text if isinstance(input, TextInput) else getattr(input, "value", "")
        return self._plan(
            status="正在检查你的这一步…",
            blocks=blocks,
            assist=Assist("scaffold", text)
            if self.assist_available and self._attempts_in_step >= 2 and not self._in_variant
            else None,
        )

    def _on_correct(self) -> TurnPlan:
        self.remember_resource()
        step = self.step
        blocks: list[Any] = (
            [*step.on_correct] if step.on_correct else [_feedback(FeedbackTone.positive, "对了！")]
        )
        if self._in_variant:
            self._variant_correct = self._variant_hint_level < 3
            self._variant_answer_correct = True
            return self._complete(
                [
                    *blocks,
                    _feedback(FeedbackTone.positive, "同类题也做对了！"),
                ]
            )
        if step.id not in self._teaching.passed:
            self._teaching.passed.append(step.id)
        if self._step_index < len(self.script.steps) - 1:
            self._step_index += 1
            self._reset_step()
            self._restore_resource_progress()
            return self._plan(status="正在检查你的这一步…", blocks=[*blocks, *self.step.ask])

        summary = self.script.summary
        self._main_solved = self.script.can_solve and step.phase == TutorPhase.answer
        blocks.extend(summary.extra)
        blocks.append({"type": "summary", "title": summary.title, "points": summary.points})
        variant = self.script.variant
        if variant is None:
            return self._complete(blocks)

        self._in_variant = True
        self._reset_step()
        return self._plan(
            status="正在准备同类题…",
            blocks=[
                *blocks,
                {"type": "variant", "problem": variant.problem.to_wire()},
                *variant.step.ask,
            ],
        )

    def _on_hint_request(self) -> TurnPlan:
        state = self._hint_state()
        if not state.available:
            return self._plan(
                status="正在思考…",
                blocks=[_feedback(FeedbackTone.neutral, self._locked_message(state))],
            )
        self._hint_level = state.next_level
        self._attempts_since_hint = 0
        self._last_hint_at = self._now()
        if self._in_variant:
            self._variant_hints_used += 1
            self._variant_hint_level = max(self._variant_hint_level, self._hint_level)
        else:
            self._hints_used += 1
            self._max_hint_level = max(self._max_hint_level, self._hint_level)
        hints = self.step.hints
        text = (
            hints[min(self._hint_level, len(hints)) - 1]
            if hints
            else "想一想这一步和题目里哪个条件有关。"
        )
        return self._plan(
            status="正在准备提示…",
            blocks=[{"type": "hint", "level": self._hint_level, "markdown": text}],
        )

    def _on_answer_requested(self) -> TurnPlan:
        state = self._hint_state()
        refusal = "我不会直接告诉你答案——自己做出来的，才真正记得住。"
        if not state.available:
            return self._plan(
                status="正在思考…",
                blocks=[_feedback(FeedbackTone.neutral, f"{refusal}{self._locked_message(state)}")],
            )
        hint_plan = self._on_hint_request()
        return self._plan(
            status=hint_plan.status,
            blocks=[
                _feedback(FeedbackTone.neutral, f"{refusal}先给你一个提示："),
                *hint_plan.blocks,
            ],
            turn_id=hint_plan.turn_id,
        )

    def _on_command(self, command: TutorCommand) -> TurnPlan:
        match command:
            case TutorCommand.dont_understand | TutorCommand.rephrase:
                step = self.step
                if step.rephrase:
                    return self._plan(status="换个说法…", blocks=[*step.rephrase])
                fallback = _feedback(
                    FeedbackTone.neutral,
                    f"换个角度想：{step.hints[0]}"
                    if step.hints
                    else "我们再读一遍题目，找找关键条件。",
                )
                if self.assist_available:
                    # 由模型换一种讲法；不消耗提示
                    return self._plan(
                        status="换个说法…",
                        blocks=[fallback],
                        assist=Assist(
                            "rephrase",
                            "我不懂这一步"
                            if command == TutorCommand.dont_understand
                            else "换个说法",
                        ),
                    )
                if self._hint_state().available:
                    return self._on_hint_request()
                return self._plan(status="换个说法…", blocks=[fallback])
            case TutorCommand.i_solved_it:
                if not self._in_variant and self._step_index < len(self.script.steps) - 1:
                    self.remember_resource()
                    self._step_index = len(self.script.steps) - 1
                    self._reset_step()
                    self._restore_resource_progress()
                return self._plan(
                    status="好的…",
                    blocks=[
                        _feedback(
                            FeedbackTone.positive,
                            "太好了！直接把你的最终答案告诉我，我来帮你检查。",
                        ),
                        *self.step.ask,
                    ],
                )
            case TutorCommand.skip_variant:
                if not self._in_variant:
                    return self._plan(status="好的…", blocks=[])
                return self.skip_variant(
                    [_feedback(FeedbackTone.neutral, "好的，今天先到这里。这道同类题之后再练。")]
                )

    def skip_variant(self, blocks: list[Any]) -> TurnPlan:
        """不做这道变式就结束：学生点「跳过」，或自适应收尾判断这次太吃力。
        变式不记客观证据，和结果一起交给客户端存进错题本，之后再练。"""
        assert self._in_variant
        self._variant_correct = None
        return self._complete(blocks)

    def new_block(self, turn_id: str, block: dict[str, Any]) -> Any:
        """给已经算好的一轮再加一个块：编号接着用，不和这一轮已有的块重复。"""
        built = TUTOR_BLOCK.validate_python({**block, "id": f"{turn_id}-b{self._block_counter}"})
        self._block_counter += 1
        return built

    # ------------------------------------------------------------ 内部工具

    def _hint_state(self) -> HintState:
        return self.policy.evaluate(
            used_level=self._hint_level,
            attempts_in_step=self._attempts_in_step,
            attempts_since_last_hint=self._attempts_since_hint,
            since_last_hint=self._now() - (self._last_hint_at or self._step_started_at),
        )

    def _locked_message(self, state: HintState) -> str:
        if state.locked_reason == HintLockReason.need_attempts:
            return (
                f"完整讲解要在你自己尝试 {self.policy.attempts_required_for_full_solution} 次之后才能看，"
                f"还差 {state.attempts_needed or 1} 次。错了也没关系，先试试看！"
            )
        if state.locked_reason == HintLockReason.max_reached:
            return "提示已经全部给你了。照着讲解，把这一步的答案写出来吧！"
        return "先按刚才的提示试一试，写下你的想法，再来拿下一个提示。"

    def _reset_step(self) -> None:
        self._attempts_in_step = 0
        self._attempts_since_hint = 0
        self._hint_level = 0
        self._last_hint_at = None
        self._step_started_at = self._now()

    def _complete(self, blocks: list[Any]) -> TurnPlan:
        self._completed = True
        struggled = self._wrong_attempts > 0 or self._max_hint_level >= 3
        summary = self.script.summary
        return self._plan(
            status="正在总结…",
            blocks=blocks,
            phase=TutorPhase.completed,
            awaiting=AwaitingInput(),
            outcome=SessionOutcome(
                solved=self._main_solved,
                evidence_eligible=self._main_solved and not self.script.uncertain,
                hints_used=self._hints_used,
                max_hint_level=self._max_hint_level,
                wrong_attempts=self._wrong_attempts,
                variant_correct=self._variant_correct,
                final_answer=summary.final_answer,
                method_points=summary.points,
                knowledge_point_ids=self.problem.knowledge_point_ids
                or self.script.knowledge_point_ids,
                variant_outcome=self._variant_outcome(),
                suggested_error_cause=self._teaching.error_cause
                or (
                    summary.suggested_error_cause
                    if struggled and not self._teaching.decisions
                    else None
                ),
            ),
        )

    def _variant_outcome(self) -> VariantOutcome | None:
        variant = self.script.variant
        if not self._in_variant or variant is None:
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
            correct=self._variant_answer_correct,
            hints_used=self._variant_hints_used,
            max_hint_level=self._variant_hint_level,
            wrong_attempts=self._variant_attempts,
            final_answer=label,
            method_points=methods or self.script.summary.points,
            evidence_eligible=not self.script.uncertain,
        )

    def _plan(
        self,
        *,
        status: str,
        blocks: list[Any],
        phase: TutorPhase | None = None,
        awaiting: AwaitingInput | None = None,
        outcome: SessionOutcome | None = None,
        turn_id: str | None = None,
        assist: Assist | None = None,
    ) -> TurnPlan:
        if turn_id is None:
            self._turn_counter += 1
            turn_id = f"{self.session_id}-t{self._turn_counter}"
        built: list[Any] = []
        for block in blocks:
            if isinstance(block, dict):
                built.append(
                    TUTOR_BLOCK.validate_python(
                        {**block, "id": f"{turn_id}-b{self._block_counter}"}
                    )
                )
                self._block_counter += 1
            else:
                built.append(block)
        return TurnPlan(
            turn_id=turn_id,
            status=status,
            blocks=built,
            phase=phase or (TutorPhase.variant if self._in_variant else self.step.phase),
            awaiting=awaiting or (AwaitingInput() if self._completed else self.step.awaiting),
            hint=(
                HintState(available=False, locked_reason=HintLockReason.max_reached)
                if self._completed
                else self._hint_state()
            ),
            progress=self.progress,
            outcome=outcome,
            assist=assist,
        )


def asks_for_answer(text: str) -> bool:
    return "答案" in text and any(word in text for word in ("告诉", "直接", "给我"))


def _asks_for_explanation(text: str) -> bool:
    return bool(re.search(r"为什么|怎么|怎样|不会|不懂|不明白|请解释|[？?]", text))
