"""备课衔接：等共享备课做完，把它接进当前任务（ai-gateway.md 5.3）。"""

from __future__ import annotations

import asyncio
import logging
from collections.abc import AsyncIterator
from dataclasses import replace
from typing import TYPE_CHECKING

from ..harness.progress import RunActivity, publish
from ..protocol.base import TutorCommand
from ..protocol.tutor import (
    CommandInput,
    HintRequestInput,
    StudentInput,
    TutorContext,
    TutorEvent,
)
from .events import activity_status
from .script import ScriptSummary, TutorScript, feedback_block, offline_script
from .skills import plan_to_script

if TYPE_CHECKING:
    from .agent import Turn, TutorAgent

log = logging.getLogger(__name__)

PLAN_TIMEOUT_S = 90.0


def advances(student_input: StudentInput) -> bool:
    """会让讲题往前推进的输入：处理前必须先备好课。"""
    if isinstance(student_input, HintRequestInput):
        return False
    return not (
        isinstance(student_input, CommandInput)
        and student_input.command in (TutorCommand.dont_understand, TutorCommand.rephrase)
    )


async def await_lesson(agent: TutorAgent, turn: Turn) -> AsyncIterator[TutorEvent]:
    """备课还在做就转发真实的备课进度，做完后接进任务。"""
    task = agent.plan_task
    if task is None or task.done():
        await merge_lesson(agent)
        return
    waiting = RunActivity(id=f"prepare:{agent.id}", skill="tutor.plan", operation="prepare")
    yield activity_status(waiting)

    async def relay():
        async for event in agent.deps.plans.progress(task):
            publish(event)

    watcher = asyncio.create_task(relay())
    try:
        await merge_lesson(agent)
    finally:
        if not task.done() or turn.cancelled:
            watcher.cancel()
        await asyncio.gather(watcher, return_exceptions=True)
    if not turn.cancelled:
        yield activity_status(waiting.model_copy(update={"state": "completed"}))


async def merge_lesson(agent: TutorAgent) -> None:
    """等备课结果（共享任务不会因本次停止而取消），失败时如实收尾。"""
    script: TutorScript | None = None
    try:
        if agent.plan_task is None:
            agent.plan_task = agent.deps.plans.ensure(
                agent.problem,
                agent.context.grade.value,
                agent.reference,
                agent.id,
                TutorContext.model_validate(agent.context.to_wire()),
            )
        done, _ = await asyncio.wait((agent.plan_task,), timeout=PLAN_TIMEOUT_S)
        if agent.plan_task not in done:
            raise TimeoutError("lesson preparation timed out")
        prepared = agent.plan_task.result()
        script = replace(plan_to_script(prepared.plan, agent.problem), uncertain=prepared.uncertain)
    except Exception as error:
        log.warning("plan failed for %s: %r", agent.id, error)
    if script is None:
        # 备课失败：读懂题意之后直接收尾
        summary: ScriptSummary = replace(
            offline_script().summary,
            extra=[
                feedback_block(
                    "这道题的分步讲解暂时没准备好，我们先练到这里。可以稍后再试，或者问问老师。"
                )
            ],
        )
        script = TutorScript(can_solve=False, intro=[], steps=[], summary=summary)
    agent.strategy.merge_lesson(agent.engine, script)
    agent.planned = True
