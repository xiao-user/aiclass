"""运行活动 → 对外的状态事件；事件名 → 协议模型（ai-protocol.md §4）。"""

from __future__ import annotations

from ..harness.progress import RunActivity
from ..protocol.tutor import (
    BlockCompleted,
    BlockDelta,
    BlockStarted,
    ErrorEvent,
    StatusEvent,
    TurnCompleted,
    TurnStarted,
)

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

ACTIVITY_LABELS = {
    "tutor.plan": "准备这道题的讲解",
    "problem.solve": "独立核对题目",
    "tutor.judge": "核对你的回答",
    "tutor.decide": "看你的回答，想下一步怎么带",
    "tutor.hint": "根据你的作答写提示",
    "tutor.wrapup": "整理这次的收获",
    "ask.turn": "想想怎么讲",
}


def activity_status(event: RunActivity) -> StatusEvent:
    """一条运行活动：描述的是实际在跑的技能，不是模型的思考内容。
    客户端按技能名取文字，不认识的技能显示通用的一句；所以模型调用和备课带上网关这边的一句话（summary）。"""
    label = ACTIVITY_LABELS.get(event.skill, "处理当前学习任务")
    if event.summary is None and event.operation in ("model", "prepare"):
        event = event.model_copy(update={"summary": label})
    return StatusEvent(turn_id="pending", text=event.summary or label, activity=event)
