"""一轮回复按协议产出事件：turn_started → 内容块 → turn_completed（ai-protocol.md 4.3）。

块的编号接着账本走（被打断的回复用过的编号不再复用）；送达过的块记下来，供对话记忆用。
turn_started 在第一个块之前才发：先确定这一轮要说什么，再开始。
"""

from __future__ import annotations

from typing import TYPE_CHECKING, Any

from ..protocol.base import TutorPhase
from ..protocol.blocks import TUTOR_BLOCK, block_text
from ..protocol.tutor import (
    BlockCompleted,
    BlockDelta,
    BlockStarted,
    SessionOutcome,
    TurnCompleted,
    TurnStarted,
    TutorEvent,
)

if TYPE_CHECKING:
    from .agent import TutorAgent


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

    def block(self, raw: dict[str, Any]) -> list[TutorEvent]:
        """一个已经就绪的块：整段下发（文字块也一次给全，不模拟逐字）。"""
        built = TUTOR_BLOCK.validate_python(
            {**raw, "id": self.agent.ledger.next_block_id(self.turn_id)}
        )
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

    def blocks_of(self, raws: list[dict[str, Any]]) -> list[TutorEvent]:
        events: list[TutorEvent] = []
        for raw in raws:
            events.extend(self.block(raw))
        return events

    # ------------------------------------------------------------ 边生成边下发的文字块

    def open_text(self) -> tuple[str, list[TutorEvent]]:
        block_id = self.agent.ledger.next_block_id(self.turn_id)
        events = self.start()
        events.append(BlockStarted(turn_id=self.turn_id, block_id=block_id, block_type="text"))
        return block_id, events

    def text_delta(self, block_id: str, text: str) -> TutorEvent:
        return BlockDelta(turn_id=self.turn_id, block_id=block_id, delta=text)

    def close_text(self, block_id: str, text: str) -> list[TutorEvent]:
        built = TUTOR_BLOCK.validate_python({"id": block_id, "type": "text", "markdown": text})
        self.blocks.append(built)
        return [BlockCompleted(turn_id=self.turn_id, block=built)]

    # ------------------------------------------------------------ 结束

    def complete(self, outcome: SessionOutcome | None = None) -> list[TutorEvent]:
        agent = self.agent
        return [
            *self.start(),
            TurnCompleted(
                turn_id=self.turn_id,
                phase=agent.phase,
                awaiting=agent.awaiting,
                hint=agent.hint_state,
                progress=agent.ledger.progress(agent.script),
                outcome=outcome,
            ),
        ]
