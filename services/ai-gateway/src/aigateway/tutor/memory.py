"""Tutor's trusted fact projection and relevance filter, independent of model claims."""

import hashlib
import json

from ..harness.context import TaskContext
from ..harness.memory import MEMORY_CAPACITY, MemoryWrite
from ..harness.tasks import TaskRuntime
from ..protocol.problem import Problem
from ..protocol.tutor import TurnCompleted

NAMESPACE = "learning.tutor-result.v1"


def fingerprint(problem: Problem) -> str:
    content = {
        "stem": problem.stem.strip(),
        "options": [o.to_wire() for o in problem.options],
        "figures": [f.to_wire() for f in problem.figures],
    }
    return hashlib.sha256(
        json.dumps(content, ensure_ascii=False, sort_keys=True).encode()
    ).hexdigest()


def bank_knowledge(problem: Problem, bank) -> list[str]:
    entry = bank.by_id(problem.id)
    if entry is None or entry.problem.stem.strip() != problem.stem.strip():
        return []
    if [o.to_wire() for o in entry.problem.options] != [o.to_wire() for o in problem.options]:
        return []
    return list(entry.problem.knowledge_point_ids)


def relevant_history(tasks: TaskRuntime, owner: str, problem: Problem, bank) -> list[dict]:
    if not owner.startswith("learning/"):
        return []
    key, kps = fingerprint(problem), set(bank_knowledge(problem, bank))
    return [
        fact
        for fact in tasks.read_memory(owner, NAMESPACE, limit=MEMORY_CAPACITY)
        if fact["value"]["problemFingerprint"] == key
        or kps.intersection(fact["value"]["knowledgePointIds"])
    ][:8]


def project_result(
    result: TurnCompleted, checkpoint: dict, completed: bool, context: TaskContext
) -> tuple[MemoryWrite, ...]:
    # Only credential-scoped new tasks are eligible; never promote legacy/client history.
    if (
        not completed
        or result.outcome is None
        or not context.owner.startswith("learning/")
        or context.context("memory_eligible").value is not True
    ):
        return ()
    outcome = result.outcome
    writes = []

    def fact(key, problem, correct, hints, level, wrong, kps):
        return MemoryWrite(
            NAMESPACE,
            key,
            {
                "problemId": problem.id,
                "problemFingerprint": fingerprint(problem),
                "knowledgePointIds": kps,
                "focus": key,
                "correct": correct,
                "hintsUsed": hints,
                "maxHintLevel": level,
                "wrongAttempts": wrong,
                "setting": "tutor-assisted-session",
                "basis": "validated-tutor-result",
            },
        )

    if outcome.evidence_eligible and outcome.solved:
        problem = Problem.model_validate(context.context("problem").value)
        kps = context.context("memory_kps").value or []
        writes.append(
            fact(
                "original",
                problem,
                True,
                outcome.hints_used,
                outcome.max_hint_level,
                outcome.wrong_attempts,
                kps,
            )
        )
    variant = outcome.variant_outcome
    if variant is not None and variant.evidence_eligible and variant.correct is not None:
        writes.append(
            fact(
                "variant",
                Problem.model_validate(checkpoint["script"]["variant"]["problem"]),
                variant.correct,
                variant.hints_used,
                variant.max_hint_level,
                variant.wrong_attempts,
                [],
            )
        )
    return tuple(writes)
