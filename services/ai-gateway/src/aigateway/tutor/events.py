"""把引擎计划与运行活动转成对外的 TutorEvent（ai-protocol.md §4）。"""

from __future__ import annotations

from ..harness.blocks import BlockOpened
from ..harness.progress import RunActivity
from ..protocol.base import FeedbackTone
from ..protocol.tutor import (
    BlockCompleted,
    BlockDelta,
    BlockStarted,
    ErrorEvent,
    StatusEvent,
    TurnCompleted,
    TurnStarted,
)
from .engine import TurnPlan

EVENT_TYPES = {
    cls.event: cls
    for cls in (
        TurnStarted,
        BlockStarted,
        BlockDelta,
        BlockCompleted,
        TurnCompleted,
        StatusEvent,
        ErrorEvent,
    )
}

_ACTIVITY_LABELS = {
    "tutor.plan": "准备这道题的讲解",
    "tutor.solve": "独立核对题目",
    "tutor.judge": "核对你的回答",
    "tutor.decide": "选择适合当前作答的讲法",
    "tutor.review_question": "核验接下来的问题",
    "tutor.review_question_checked": "核验接下来的问题",
    "tutor.hint": "根据你的作答写提示",
    "tutor.wrapup": "整理这次的收获",
    "tutor.respond": "组织讲解",
}


def activity_status(event: RunActivity) -> StatusEvent:
    # 兼容旧客户端的文字描述的是实际在跑的技能，不是模型的思考内容。
    return StatusEvent(
        turn_id="pending",
        text=event.summary or _ACTIVITY_LABELS.get(event.skill, "处理当前学习任务"),
        activity=event,
    )


def block_started(turn_id: str, opened: BlockOpened) -> BlockStarted:
    level = opened.attrs.get("level")
    tone = opened.attrs.get("tone")
    return BlockStarted(
        turn_id=turn_id,
        block_id=opened.block_id,
        block_type=opened.block_type,
        level=int(level)
        if level and level.isdigit()
        else (1 if opened.block_type == "hint" else None),
        tone=(
            FeedbackTone(tone)
            if tone in FeedbackTone.__members__
            else (FeedbackTone.neutral if opened.block_type == "feedback" else None)
        ),
    )


def turn_completed(plan: TurnPlan) -> TurnCompleted:
    return TurnCompleted(
        turn_id=plan.turn_id,
        phase=plan.phase,
        awaiting=plan.awaiting,
        hint=plan.hint,
        progress=plan.progress,
        outcome=plan.outcome,
    )
