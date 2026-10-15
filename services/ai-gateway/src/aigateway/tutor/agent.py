"""One-to-one learning Agent and adapter for the existing Tutor protocol.

Teaching decisions remain in the tutor domain. Runtime owns delivery and commits.
"""

from __future__ import annotations

from collections.abc import Callable
from contextlib import aclosing
from typing import TYPE_CHECKING

from ..harness.agent import Commit, Output, Reserve
from ..harness.context import TaskContext
from ..harness.definition import AgentDefinition, ContextField, ContextPolicy, ResultContract
from ..protocol.base import TutorPhase
from ..protocol.tutor import (
    BlockCompleted,
    ConversationMessage,
    TurnCompleted,
    TurnStarted,
)
from .context import TeachingContext
from .memory import NAMESPACE, project_result

if TYPE_CHECKING:
    from .service import TutorService, TutorSession


def verify_result(
    result: TurnCompleted, checkpoint: dict, completed: bool, context: TaskContext
) -> bool:
    state = checkpoint["engine"]
    if completed != state["completed"] or completed != (result.phase == TutorPhase.completed):
        return False
    outcome = result.outcome
    if outcome is None:
        return not completed
    if not completed or outcome.solved != state["main_solved"]:
        return False
    if outcome.final_answer != checkpoint["script"]["summary"]["finalAnswer"]:
        return False
    eligible = state["main_solved"] and not checkpoint["script"]["uncertain"]
    if outcome.evidence_eligible != eligible:
        return False
    if (outcome.hints_used, outcome.max_hint_level, outcome.wrong_attempts) != (
        state["hints_used"],
        state["max_hint_level"],
        state["wrong_attempts"],
    ):
        return False
    variant = outcome.variant_outcome
    if variant is None:
        return not state["in_variant"]
    script_variant = checkpoint["script"].get("variant")
    return bool(script_variant) and (
        state["in_variant"]
        and variant.problem.to_wire() == script_variant["problem"]
        and variant.correct == state["variant_answer_correct"]
        and variant.evidence_eligible == (not checkpoint["script"]["uncertain"])
        and (variant.hints_used, variant.max_hint_level, variant.wrong_attempts)
        == (state["variant_hints_used"], state["variant_hint_level"], state["variant_attempts"])
    )


TUTOR_AGENT = AgentDefinition(
    "tutor",
    "1",
    goal="根据当前题目、作答与学情选择教学方法，引导学生作答并验证真实结果。",
    skills=(
        "tutor.judge",
        "tutor.decide",
        "tutor.review_question",
        "tutor.respond",
        "tutor.explain",
    ),
    tools=("calc", "solve"),
    context=ContextPolicy(
        context=(
            ContextField("problem", "task-input"),
            ContextField("context", "client-learning-snapshot"),
            ContextField("memory_kps", "validated-bank-association"),
            ContextField("memory_eligible", "server-task-origin"),
        ),
        memory=(
            ContextField("conversation", "committed-conversation"),
            ContextField("learning_memory", "verified-result-history", shared=True),
            ContextField("conversation_focus_id", "committed-task-focus"),
        ),
    ),
    result=ResultContract(TurnCompleted, verify_result, project_result),
    memory_writes=(NAMESPACE,),
)


class TutorAgent:
    definition = TUTOR_AGENT

    def __init__(self, service: TutorService, session: TutorSession, produce: Callable):
        self.service = service
        self.session = session
        self.produce = produce

    def snapshot(self) -> dict:
        return self.service._snapshot(self.session)

    def restore(self, checkpoint: dict) -> None:
        self.service._apply_snapshot(self.session, checkpoint)

    async def execute(self, context: TaskContext):
        # Both views originate in the owner's committed checkpoint; never in model output.
        self.session.context = TeachingContext.attach(
            TeachingContext.model_validate(context.context("context").value),
            context.memory("learning_memory").value or [],
        )
        self.session.conversation = [
            ConversationMessage.model_validate(m) for m in context.memory("conversation").value
        ]
        rollback = self.snapshot()
        async with aclosing(self.produce()) as source:
            async for event in source:
                payload = {"event": event.event, **event.to_wire()}
                if isinstance(event, TurnStarted):
                    current = self.session.engine.export_state()
                    for name in ("turn_counter", "block_counter"):
                        rollback["engine"][name] = max(rollback["engine"][name], current[name])
                    yield Reserve(rollback)
                if isinstance(event, TurnCompleted):
                    yield Commit(payload, self.snapshot(), self.session.engine.completed)
                else:
                    yield Output(payload, durable=isinstance(event, TurnStarted | BlockCompleted))
