"""回合的“决策”阶段：AI 按真实证据选下一步；任何一步失败都降级为引擎里已有的资源。

模型只提出建议（方法、已有资源或一个新微问题、一段说明）。选哪个资源、能不能新增问题、
说明能不能下发，都由这里的程序规则检查；Agent 没有完成、写学情的权限。
"""

from __future__ import annotations

import asyncio
import json
import logging
from typing import TYPE_CHECKING

from ..education.guards import AnswerLeakGuard, GuardContext, KeywordModeration, ProtectedAnswer
from ..harness import Trace
from ..harness.guards import run_output_guards
from ..harness.models.base import Tier
from ..harness.progress import RunActivity, publish
from ..protocol.base import TutorCommand, TutorPhase
from ..protocol.tutor import CommandInput, HintRequestInput, NumberInput, StudentInput
from .engine import TurnPlan, asks_for_answer
from .mathfacts import question_facts
from .script import ScriptStep
from .skills import _step
from .teaching import (
    GENERATED_PREFIX,
    MAX_DECISIONS,
    MAX_QUESTIONS,
    REVIEW_CHECKED_SKILL,
    REVIEW_QUESTION_SKILL,
    TEACHING_SKILL,
    QuestionReviewInput,
    TeachingInput,
    TeachingProposal,
    guard_teaching_message,
)

if TYPE_CHECKING:
    from .agent import Turn, TutorAgent

log = logging.getLogger(__name__)

SKILL_TIMEOUT_S = 20.0
MATH_TIMEOUT_S = 2.0  # 程序验算问题里的式子，和计算工具同一个上限


def should_decide(agent: TutorAgent, student_input: StudentInput) -> bool:
    """哪些输入交给 AI 决策：提示、索要答案、变式和已完成的任务仍走引擎规则。"""
    engine = agent.engine
    if (
        engine.completed
        or engine.in_variant
        or not engine.script.can_solve
        or engine.script.uncertain
    ):
        return False
    if isinstance(student_input, HintRequestInput):
        return False
    if isinstance(student_input, CommandInput):
        return student_input.command in (TutorCommand.rephrase, TutorCommand.dont_understand)
    return not asks_for_answer(getattr(student_input, "text", getattr(student_input, "value", "")))


async def decide(agent: TutorAgent, fallback: TurnPlan, turn: Turn, *, trigger: dict) -> TurnPlan:
    """返回这一轮的计划：模型决策通过全部检查就用它，否则就是 `fallback`。"""
    engine, state = agent.engine, agent.engine.teaching
    source, reason = "fallback", "教学模型不可用或预算已达上限"
    proposal: TeachingProposal | None = None
    plan = fallback
    if agent.deps.harness.available(Tier.light) and state.calls < MAX_DECISIONS:
        try:
            state.calls += 1
            data = TeachingInput(
                agent.problem,
                engine.script,
                engine.step.id,
                agent.context,
                tuple(state.evidence),
                tuple(agent.conversation),
                MAX_QUESTIONS - state.generated,
                json.dumps(trigger, ensure_ascii=False),
            )
            proposal = await _call(agent, TEACHING_SKILL, data)
            known = {e.id for e in state.evidence}
            if not set(proposal.evidence_ids) <= known or (known and not proposal.evidence_ids):
                raise ValueError("decision must cite actual evidence")
            # 程序能判断的先判断，最贵的独立审核（两次串行的模型调用，十来秒）放在最后：
            # 前面任何一步不通过都立刻降级，不白等它。
            resource = _resource_for(agent, proposal)
            message, summary = _checked_text(agent, resource, proposal)
            if proposal.question is not None:
                _reject_final_answer(agent, resource)
                await _review(agent, data, proposal)
            if turn.cancelled:
                return fallback
            # 帮助记账看实际送达的内容，不看模型自己写的方法标签：只有说明句真的送达、
            # 或确实换到了另一个问题，才算给了 L1 帮助（learning-agent-runtime.md 13.3）
            helped = (proposal.method == "explain" and bool(message)) or (
                proposal.method == "prerequisite" and resource.id != engine.step.id
            )
            engine.select_resource(resource, assisted=helped)
            if proposal.question is not None:
                state.generated += 1
            source, reason = "model", proposal.reason
            if summary:
                publish(
                    RunActivity(
                        id=f"{fallback.turn_id}:approach",
                        skill="tutor.decide",
                        operation="prepare",
                        state="completed",
                        summary=summary,
                    )
                )
            plan = engine.selected_plan(message, turn_id=fallback.turn_id)
        except Exception as error:
            log.warning("tutor.decide fallback for %s: %r", agent.id, error)
            reason, plan = str(error)[:400], fallback
    state.decisions = [
        *state.decisions,
        {
            "source": source,
            "reason": reason,
            "resource_id": engine.step.id,
            "proposal": proposal.model_dump(mode="json") if proposal is not None else None,
        },
    ][-32:]
    return plan


async def _call(agent: TutorAgent, skill, data):
    async with asyncio.timeout(SKILL_TIMEOUT_S):
        return await agent.deps.harness.run(
            skill, data, trace=Trace(skill.name, session_id=agent.id)
        )


def _resource_for(agent: TutorAgent, proposal: TeachingProposal) -> ScriptStep:
    """这条建议要用的资源：课里已有的，或由程序把新微问题建成资源（还没审核，不能用）。"""
    engine, state = agent.engine, agent.engine.teaching
    if proposal.question is None:
        resource = next((s for s in engine.script.steps if s.id == proposal.resource_id), None)
        if resource is None:
            raise ValueError("resource is outside current lesson")
        return resource
    if state.generated >= MAX_QUESTIONS:
        raise ValueError("question budget exhausted")
    if not agent.deps.harness.available(Tier.verify):
        raise ValueError("independent review unavailable")
    q = proposal.question
    return _step(
        f"{GENERATED_PREFIX}{state.generated + 1}",
        TutorPhase(q.phase),
        q.question,
        q.answer,
        q.hints,
        q.mistakes,
        q.on_correct,
    )


def _reject_final_answer(agent: TutorAgent, resource: ScriptStep) -> None:
    """新微问题的答案就是原题的最终答案：学生答对它，等于拿到了原题的答案。程序先判，不等审核。"""
    for value in agent.engine.script.summary.final_values:
        if resource.accept.matches(NumberInput(value=value)):
            raise ValueError("new question's answer is the original final answer")


async def _review(agent: TutorAgent, data: TeachingInput, proposal: TeachingProposal) -> None:
    """新微问题必须先过独立审核才能用；不通过就抛错，由调用方降级。

    式子能由程序算出来时，把结果交给审核（一次不带工具的调用）；算不出来的走带工具的审核。
    """
    assert proposal.question is not None
    try:
        facts = await asyncio.wait_for(
            asyncio.to_thread(question_facts, proposal.question.question), MATH_TIMEOUT_S
        )
    except TimeoutError:
        facts = None
    skill = REVIEW_CHECKED_SKILL if facts else REVIEW_QUESTION_SKILL
    reviewed = await _call(agent, skill, QuestionReviewInput(data, proposal, facts or ()))
    if not reviewed.approved:
        raise ValueError("question review rejected: " + reviewed.reason)


def _checked_text(
    agent: TutorAgent, resource: ScriptStep, proposal: TeachingProposal
) -> tuple[str, str]:
    """要下发给学生的文字（说明句、一句教学安排）：先整体审核，再逐句去掉会泄漏答案的句子。

    新问题的文字只对原题的最终答案做程序拦截。问题里写出的已知数常常就是它自己的答案
    （“当 $a=0$ 时，$|a|=$ ？”），数字匹配分不清“已知”和“答案”；问题有没有替学生答出本问，
    交给独立审核（`_review`）判；别的步骤的答案是 Agent 自己的教学安排，不在这里拦。
    """
    if proposal.question is not None:
        question_text = "\n".join(b.get("markdown", "") for b in resource.ask)
        checked = run_output_guards(
            question_text,
            (KeywordModeration(), AnswerLeakGuard()),
            GuardContext(
                protected=agent.engine.protected_final_answers(), public_text=agent.problem.stem
            ),
        )
        if checked.text != question_text:
            raise ValueError("new question failed output guards")
    protected = agent.engine.protected_answers()
    protected.append(ProtectedAnswer("selected-resource", resource.accept.protected_values()))
    context = GuardContext(protected=protected, public_text=agent.problem.stem)
    return (
        guard_teaching_message(proposal.message, context),
        guard_teaching_message(proposal.public_summary, context),
    )
