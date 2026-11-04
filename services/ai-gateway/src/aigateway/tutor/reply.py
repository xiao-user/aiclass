"""一轮回复按协议产出事件：turn_started → 内容块 → turn_completed（ai-protocol.md 4.3）。

块的编号接着账本走（被打断的回复用过的编号不再复用）；送达过的块记下来，供对话记忆用。
turn_started 在第一个块之前才发：先确定这一轮要说什么，再开始。
"""

from __future__ import annotations

import re
from typing import TYPE_CHECKING, Any

from ..protocol.base import TutorPhase
from ..protocol.blocks import TUTOR_BLOCK, block_text
from ..protocol.tutor import (
    AwaitingInput,
    BlockCompleted,
    BlockDelta,
    BlockStarted,
    SessionOutcome,
    TurnCompleted,
    TurnStarted,
    TutorEvent,
)
from . import stuck
from .hint_policy import HintPolicy
from .ledger import HelpExposure, Ledger
from .script import ScriptStep, TutorScript


def may_help(text: str) -> bool:
    """仅豁免可识别的寒暄/提交提示。其他讲解保守记帮助，不相信 move 标签。"""
    return (
        bool(text.strip())
        and re.fullmatch(
            r"(?:好的|对了|继续|再试试|现在回到原题|请在下面(?:的答题区)?提交(?:原题)?答案)[。！!，,\s]*",
            text.strip(),
        )
        is None
    )


if TYPE_CHECKING:
    from .agent import TutorAgent


def phase_for(ledger: Ledger, script: TutorScript) -> TutorPhase:
    """回复与提交校验共用同一领域投影。"""
    if ledger.completed:
        return TutorPhase.completed
    if ledger.in_variant:
        return TutorPhase.variant
    step = script.step(ledger.current)
    return step.phase if step is not None else TutorPhase.understand


def checkin_for(ledger: Ledger, script: TutorScript, policy: HintPolicy) -> ScriptStep:
    finals = script.finals
    final = next((s for s in finals if not ledger.passed(s.id)), finals[0])
    return stuck.checkin_step(
        phase_for(ledger, script), explain=stuck.can_explain(ledger, policy, final.id)
    )


def awaiting_for(ledger: Ledger, script: TutorScript, policy: HintPolicy) -> AwaitingInput:
    if ledger.completed:
        return AwaitingInput()
    if ledger.checkin:
        return checkin_for(ledger, script, policy).awaiting
    step = script.step(ledger.current)
    return step.awaiting if step is not None else AwaitingInput()


class Reply:
    def __init__(self, agent: TutorAgent, status: str) -> None:
        self.agent = agent
        self.turn_id = agent.ledger.next_turn_id(agent.id)
        self.status = status
        self.started = False
        self.blocks: list[Any] = []

    def start(self, phase: TutorPhase | None = None) -> list[TutorEvent]:
        if self.started:
            return []
        self.started = True
        return [
            TurnStarted(turn_id=self.turn_id, phase=phase or self.agent.phase, status=self.status)
        ]

    def block(self, raw: dict[str, Any], *, assistance: int = 0) -> list[TutorEvent]:
        """一个已经就绪的块：整段下发（文字块也一次给全，不模拟逐字）。"""
        built = TUTOR_BLOCK.validate_python(
            {**raw, "id": self.agent.ledger.next_block_id(self.turn_id)}
        )
        level = getattr(built, "level", 0) if built.type == "hint" else assistance
        if built.type == "beat":
            level = max(level, 4)  # 完整解法提前暴露后，后续作答不能算独立完成。
        # 程序/模型给出的纠错解释也可能教会答案；取消只能回滚判分，不能撤回这段帮助。
        if (
            built.type == "feedback"
            and getattr(built, "tone", None) == "corrective"
            and may_help(built.markdown)
        ):
            level = max(level, 1)
        if level:
            self.mark_help(built.id, level, hint_request=built.type == "hint")
        events = self.start()
        text = block_text(built)
        if text is not None:
            events.append(
                BlockStarted(
                    turn_id=self.turn_id,
                    block_id=built.id,
                    block_type=built.type,
                    level=getattr(built, "level", None),
                    tone=getattr(built, "tone", None),
                )
            )
            events.append(BlockDelta(turn_id=self.turn_id, block_id=built.id, delta=text))
        events.append(BlockCompleted(turn_id=self.turn_id, block=built))
        self.blocks.append(built)
        return events

    def blocks_of(self, raws: list[dict[str, Any]], *, assistance: int = 0) -> list[TutorEvent]:
        events: list[TutorEvent] = []
        for raw in raws:
            events.extend(self.block(raw, assistance=assistance))
        return events

    # ------------------------------------------------------------ 边生成边下发的文字块

    def open_text(self) -> tuple[str, list[TutorEvent]]:
        block_id = self.agent.ledger.next_block_id(self.turn_id)
        events = self.start()
        events.append(BlockStarted(turn_id=self.turn_id, block_id=block_id, block_type="text"))
        return block_id, events

    def text_delta(self, block_id: str, text: str) -> TutorEvent:
        if may_help(text):
            self.mark_help(block_id, 1)
        return BlockDelta(turn_id=self.turn_id, block_id=block_id, delta=text)

    def mark_help(self, block_id: str, level: int, *, hint_request: bool = False) -> None:
        ledger = self.agent.ledger
        if ledger.completed or (ledger.solved and not ledger.in_variant):
            return
        self.agent.pending_help[block_id] = HelpExposure(
            step_id=ledger.current,
            level=level,
            variant=ledger.in_variant,
            hint_request=hint_request,
        )

    def close_text(self, block_id: str, text: str) -> list[TutorEvent]:
        built = TUTOR_BLOCK.validate_python({"id": block_id, "type": "text", "markdown": text})
        self.blocks.append(built)
        return [BlockCompleted(turn_id=self.turn_id, block=built)]

    # ------------------------------------------------------------ 结束

    def complete(self, outcome: SessionOutcome | None = None) -> list[TutorEvent]:
        agent = self.agent
        agent.reply_at = agent.now()
        return [
            *self.start(),
            TurnCompleted(
                turn_id=self.turn_id,
                phase=agent.phase,
                awaiting=agent.awaiting,
                hint=agent.ledger.hint_state(agent.policy, agent.reply_at),
                progress=agent.ledger.progress(agent.script),
                outcome=outcome,
            ),
        ]
