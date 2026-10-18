"""答疑的一轮回复按协议产出事件：turn_started → 内容块 → turn_completed（ai-protocol.md 4.3、4.12）。

和讲题的 Reply 同一个做法；编号接着答疑任务自己的计数走（被打断的回复用过的编号不再复用）。
答疑的 turn_completed 不带进度和结果，提示状态是固定的（答疑页不显示提示按钮）。
"""

from __future__ import annotations

from typing import TYPE_CHECKING, Any

from ..protocol.blocks import TUTOR_BLOCK, block_text
from ..protocol.tutor import (
    BlockCompleted,
    BlockDelta,
    BlockStarted,
    HintState,
    TurnCompleted,
    TurnStarted,
    TutorEvent,
)

if TYPE_CHECKING:
    from .agent import AskAgent

NO_HINT = HintState(used_level=0, next_level=1, available=False)


def text_block(markdown: str) -> dict[str, Any]:
    return {"type": "text", "markdown": markdown}


class AskReply:
    def __init__(self, agent: AskAgent, status: str) -> None:
        self.agent = agent
        self.turn_id = agent.next_turn_id()
        self.status = status
        self.started = False
        self.blocks: list[Any] = []

    def start(self) -> list[TutorEvent]:
        if self.started:
            return []
        self.started = True
        return [TurnStarted(turn_id=self.turn_id, phase=self.agent.phase, status=self.status)]

    def block(self, raw: dict[str, Any]) -> list[TutorEvent]:
        """一个已经就绪的块：整段下发。"""
        built = TUTOR_BLOCK.validate_python({**raw, "id": self.agent.next_block_id(self.turn_id)})
        events = self.start()
        text = block_text(built)
        if text is not None:
            events.append(
                BlockStarted(
                    turn_id=self.turn_id,
                    block_id=built.id,
                    block_type=built.type,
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
        block_id = self.agent.next_block_id(self.turn_id)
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

    def complete(self) -> list[TutorEvent]:
        agent = self.agent
        return [
            *self.start(),
            TurnCompleted(
                turn_id=self.turn_id, phase=agent.phase, awaiting=agent.awaiting, hint=NO_HINT
            ),
        ]
