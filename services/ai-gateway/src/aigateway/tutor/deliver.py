"""回合的“行动”阶段：把计划变成内容块事件下发，并在 turn_completed 前让这一轮生效。"""

from __future__ import annotations

import asyncio
import logging
from collections.abc import AsyncIterator
from typing import TYPE_CHECKING, Any

from ..education.guards import GuardContext
from ..harness.blocks import BlockClosed, BlockOpened, BlockText
from ..harness.models.base import Tier
from ..harness.tracing import Trace
from ..protocol.blocks import block_text
from ..protocol.tutor import BlockCompleted, BlockDelta, BlockStarted, TurnStarted, TutorEvent
from .blocks import TUTOR_CODEC
from .engine import TurnPlan
from .events import block_started, turn_completed
from .skills import RESPOND_SKILL, RespondInput

if TYPE_CHECKING:
    from .agent import Turn, TutorAgent

log = logging.getLogger(__name__)


def deliver(agent: TutorAgent, turn: Turn, plan: TurnPlan) -> AsyncIterator[TutorEvent]:
    """有模型协助的计划（脚本外的输入）交给 tutor.respond，其余直接下发已就绪的内容块。"""
    if plan.assist and agent.deps.harness.available(Tier.light):
        return assisted(agent, turn, plan)
    return scripted(agent, turn, plan)


async def scripted(agent: TutorAgent, turn: Turn, plan: TurnPlan) -> AsyncIterator[TutorEvent]:
    yield TurnStarted(turn_id=plan.turn_id, phase=plan.phase, status=plan.status)
    for block in plan.blocks:
        async for event in stream_block(agent, plan.turn_id, block):
            if turn.cancelled:
                return
            yield event
    if agent.complete(turn, plan):
        yield turn_completed(plan)


async def stream_block(
    agent: TutorAgent, turn_id: str, block: Any, *, immediate: bool | None = None
) -> AsyncIterator[TutorEvent]:
    """一个内容块：已就绪的文字按策略决定要不要模拟逐字显示。"""
    immediate = agent.strategy.immediate if immediate is None else immediate
    text = block_text(block)
    if text is None:
        yield BlockCompleted(turn_id=turn_id, block=block)
        return
    yield BlockStarted(
        turn_id=turn_id,
        block_id=block.id,
        block_type=block.type,
        level=getattr(block, "level", None),
        tone=getattr(block, "tone", None),
    )
    settings = agent.deps.settings
    size = max(1, len(text) if immediate else settings.typing_chars_per_tick)
    tick = 0 if immediate else settings.typing_tick_ms / 1000
    for i in range(0, len(text), size):
        if tick:
            await asyncio.sleep(tick)
        yield BlockDelta(turn_id=turn_id, block_id=block.id, delta=text[i : i + size])
    yield BlockCompleted(turn_id=turn_id, block=block)


async def assisted(agent: TutorAgent, turn: Turn, plan: TurnPlan) -> AsyncIterator[TutorEvent]:
    assert plan.assist is not None
    yield TurnStarted(turn_id=plan.turn_id, phase=plan.phase, status=plan.status)
    scaffold = plan.assist.kind == "scaffold"
    if scaffold:
        for block in plan.blocks:
            async for event in stream_block(agent, plan.turn_id, block):
                if turn.cancelled:
                    return
                yield event
    engine = agent.engine
    focus = agent.focus()
    step = focus.step
    question = next((b["markdown"] for b in step.ask if b.get("type") == "question"), "")
    data = RespondInput(
        situation=plan.assist.kind,
        problem_stem=focus.stem,
        step_question=question,
        step_hints=tuple(step.hints[:1]),
        awaiting=step.awaiting,
        student_text=plan.assist.student_text,
        has_figure=bool(focus.problem.figures),
        context=agent.context,
        conversation=focus.conversation,
        focus_id=focus.id,
        objective=focus.objective,
        figures=agent.deps.plans.figure_data(focus.problem),
    )
    guard = GuardContext(protected=engine.protected_answers(), public_text=focus.stem)
    produced = False
    completed_blocks = []
    opened: dict[str, BlockOpened] = {}
    try:
        async for event in agent.deps.harness.stream_blocks(
            RESPOND_SKILL,
            data,
            id_prefix=f"{plan.turn_id}-m",
            guard_context=guard,
            codec=TUTOR_CODEC,
            trace=Trace("tutor.respond", session_id=agent.id),
        ):
            if turn.cancelled:
                return
            if isinstance(event, BlockOpened):
                opened[event.block_id] = event
            elif isinstance(event, BlockText):
                start = opened.pop(event.block_id, None)
                if start is not None:
                    yield block_started(plan.turn_id, start)
                yield BlockDelta(turn_id=plan.turn_id, block_id=event.block_id, delta=event.text)
            elif isinstance(event, BlockClosed):
                produced = True
                completed_blocks.append(event.block)
                yield BlockCompleted(turn_id=plan.turn_id, block=event.block)
    except Exception as error:
        log.warning("tutor.respond failed for %s: %r", agent.id, error)
    if not produced and not scaffold:
        for block in plan.blocks:
            async for event in stream_block(agent, plan.turn_id, block):
                yield event
    remembered = [*plan.blocks, *completed_blocks] if scaffold else completed_blocks
    if agent.complete(turn, plan, remembered if produced or scaffold else plan.blocks):
        yield turn_completed(plan)
