"""诊断准入的正反例：数学 oracle 与诊断目标的审定是两个独立条件。"""

from dataclasses import replace
from fractions import Fraction

import pytest

from aigateway.protocol.problem import Problem
from aigateway.protocol.tutor import TutorContext
from aigateway.tutor.agent import Evidence
from aigateway.tutor.assessment import AnswerAssessment
from aigateway.tutor.authoring import LessonPlan, plan_to_script
from aigateway.tutor.diagnosis import DiagnosisUpdate, admit, current, description, migrate
from aigateway.tutor.ledger import Ledger
from aigateway.tutor.script import ScriptStep
from aigateway.tutor.turn import Observation, TurnInput, _evidence_line, _messages

from ..tutor_kit import SHIRT, plan


def addition_plan():
    lesson = plan(variant=None)
    lesson["misconceptions"][0].update(description="把加法当成减法", signals=["-1"])
    for i, (a, b) in enumerate(((2, 3), (4, 3))):
        lesson["steps"][i].update(
            question=f"计算 {a}+{b} 的值。",
            answer={"kind": "number", "value": str(Fraction(a) + Fraction(b))},
            hints=["想想合在一起的意思", "分别数出两部分"],
            mistakes=[
                {"answer": str(a - b), "feedback": "加法表示合在一起。", "misconception": "m1"}
            ],
            on_correct="这道计算题做对了。",
        )
    return lesson


def reviewed_script():
    script = plan_to_script(
        LessonPlan.model_validate(addition_plan()), Problem.model_validate(SHIRT)
    )
    # 测试专用审定材料：原题与探针分别核对；不是模型自己声明目标。
    return replace(
        script,
        steps=[replace(s, diagnosis_targets=("m1",)) if not s.final else s for s in script.steps],
    )


def evidence(eid="e1", **changes):
    return Evidence.model_validate(
        {
            "id": eid,
            "resource_id": "p1",
            "question": "计算 2+3 的值。",
            "input": {"type": "number", "value": "-1"},
            "verdict": "incorrect",
            "source": "program",
            "objective": True,
            "turn": 1,
            "misconception": "m1",
            "reference_assessment": {"status": "verified", "source": "literal_arithmetic"},
            **changes,
        }
    )


def update(status="confirmed", **changes):
    return DiagnosisUpdate.model_validate(
        {"misconception": "m1", "status": status, "support_ids": ["e1"], **changes}
    )


@pytest.mark.parametrize(
    ("change", "reason"),
    [
        ({"support_ids": []}, "explicit_support_required"),
        ({"contradict_ids": ["e1"]}, "overlapping_evidence"),
        ({"support_ids": ["missing"]}, "evidence_unavailable_or_unsubmitted"),
        ({"misconception": "missing"}, "unknown_misconception"),
        ({"hypothesis_id": "invented"}, "unknown_or_mismatched_hypothesis"),
    ],
)
def test_structural_rejections_have_specific_reason(change, reason):
    note, actual = admit(
        update(**change), evidence=[evidence()], script=reviewed_script(), history=[], turn=1
    )
    assert note is None and actual == reason


@pytest.mark.parametrize(
    ("changes", "reason"),
    [
        ({"submitted": False}, "evidence_unavailable_or_unsubmitted"),
        ({"verdict": "correct", "misconception": None}, "matching_error_signal_required"),
        ({"misconception": "m2"}, "matching_error_signal_required"),
        ({"objective": False}, "verified_judgment_required"),
        ({"source": "agent"}, "verified_judgment_required"),
        ({"reference_assessment": {}}, "verified_judgment_required"),
        ({"resource_id": "original"}, "reviewed_probe_required"),
    ],
)
def test_grade_and_relevance_are_separate_requirements(changes, reason):
    note, actual = admit(
        update(), evidence=[evidence(**changes)], script=reviewed_script(), history=[], turn=1
    )
    assert note is None and actual == reason


def test_reviewed_probe_accepts_confirmation_repair_and_exclusion():
    script, wrong = reviewed_script(), evidence()
    confirmed, reason = admit(update(), evidence=[wrong], script=script, history=[], turn=1)
    assert reason == "accepted" and confirmed["status"] == "confirmed"
    correct = evidence("e2", resource_id="p2", verdict="correct", misconception=None, turn=2)
    repaired, reason = admit(
        update("repaired", support_ids=["e2"]),
        evidence=[wrong, correct],
        script=script,
        history=[confirmed],
        turn=2,
    )
    assert reason == "accepted" and repaired["hypothesis_id"] == confirmed["hypothesis_id"]
    assert current([confirmed, repaired], [wrong, correct])[0]["status"] == "repaired"
    assert description(script, [confirmed, repaired], [wrong, correct]) == "把加法当成减法"
    excluded, reason = admit(
        update("ruled_out", support_ids=["e2"]),
        evidence=[wrong, correct],
        script=script,
        history=[confirmed],
        turn=2,
    )
    assert reason == "accepted"
    assert description(script, [confirmed, excluded], [wrong, correct]) is None


@pytest.mark.parametrize("changes", [{"assisted": True}, {"turn": 1}, {"verdict": "unsure"}])
def test_repair_requires_later_independent_correct_probe(changes):
    script, wrong = reviewed_script(), evidence()
    confirmed, _ = admit(update(), evidence=[wrong], script=script, history=[], turn=1)
    correct = evidence(
        "e2", resource_id="p2", verdict="correct", misconception=None, turn=2
    ).model_copy(update=changes)
    note, reason = admit(
        update("repaired", support_ids=["e2"]),
        evidence=[wrong, correct],
        script=script,
        history=[confirmed],
        turn=2,
    )
    assert note is None and reason == "later_independent_probe_required"


def test_arithmetic_verification_alone_cannot_repair_a_concept():
    script, wrong = reviewed_script(), evidence()
    confirmed, _ = admit(update(), evidence=[wrong], script=script, history=[], turn=1)
    script = replace(
        script,
        steps=[replace(s, diagnosis_targets=()) if s.id == "p2" else s for s in script.steps],
    )
    correct = evidence("e2", resource_id="p2", verdict="correct", misconception=None, turn=2)
    note, reason = admit(
        update("repaired", support_ids=["e2"]),
        evidence=[wrong, correct],
        script=script,
        history=[confirmed],
        turn=2,
    )
    assert note is None and reason == "reviewed_probe_required"


def test_new_hypotheses_have_distinct_stable_identities_and_legacy_is_conservative():
    script, item = reviewed_script(), evidence()
    first, _ = admit(
        update("suspected", misconception="new", note="假设一"),
        evidence=[item],
        script=script,
        history=[],
        turn=1,
    )
    second, _ = admit(
        update("suspected", misconception="new", note="假设二"),
        evidence=[item],
        script=script,
        history=[first],
        turn=1,
    )
    assert first["hypothesis_id"] != second["hypothesis_id"]
    revised, _ = admit(
        update(
            "suspected",
            misconception="new",
            note="假设一的新说明",
            hypothesis_id=first["hypothesis_id"],
        ),
        evidence=[item],
        script=script,
        history=[first, second],
        turn=2,
    )
    assert len(current([first, second, revised], [item])) == 2
    old = migrate(
        [
            {"misconception": "new", "status": "confirmed"},
            {"misconception": "new", "status": "repaired"},
        ]
    )
    assert len({n["hypothesis_id"] for n in old}) == 2
    assert [n["status"] for n in old] == ["suspected", "suspected"]
    assert old[0]["legacy_status"] == "confirmed"


def test_lost_reference_cannot_remain_a_strong_diagnosis():
    script, item = reviewed_script(), evidence()
    confirmed, _ = admit(update(), evidence=[item], script=script, history=[], turn=1)
    projected = current([confirmed], [])
    assert projected[0]["status"] == "suspected" and projected[0]["unavailable_ids"] == ["e1"]
    assert description(script, [confirmed], []) is None


def test_context_retains_cited_old_evidence_and_exposes_provenance():
    script = reviewed_script()
    items = [evidence(f"e{i}", question=f"原始问题{i}") for i in range(13)]
    note = {
        "misconception": "m1",
        "status": "suspected",
        "support_ids": ["e0"],
        "contradict_ids": ["evicted"],
        "note": "尚待验证",
    }
    data = TurnInput(
        Problem.model_validate(SHIRT),
        script,
        Ledger(),
        tuple(items),
        (note,),
        TutorContext(grade="grade7"),
        (),
        8,
        Observation(kind="start", text="开始"),
    )
    text = _messages(data)[0].content
    assert "原始问题0" in text and "原始问题12" in text
    assert "诊断引用但已不可用的证据：['evicted']" in text
    assert "判断来源：program" in text and "参考：verified/literal_arithmetic" in text
    assert _evidence_line(items[0], data.problem, script) != _evidence_line(
        items[0].model_copy(update={"source": "agent"}), data.problem, script
    )


def test_old_script_rechecks_literal_conflict_without_inventing_trust():
    step = reviewed_script().teaching[0].to_json()
    step.pop("answerAssessment")
    step["accept"] = {"number": 6}
    restored = ScriptStep.from_json(step)
    assert restored.assessment.status == "conflict"
    assert ScriptStep.from_json(restored.to_json()).assessment.status == "conflict"


def test_model_cannot_grant_its_own_probe_review():
    raw = addition_plan()
    raw["steps"][0]["diagnosisTargets"] = ["m1"]
    script = plan_to_script(LessonPlan.model_validate(raw), Problem.model_validate(SHIRT))
    assert not script.teaching[0].diagnosis_targets
    assert script.teaching[0].assessment.eligible


def test_repair_keeps_confirmation_lineage_and_loses_certainty_if_it_is_evicted():
    script, wrong = reviewed_script(), evidence()
    confirmed, _ = admit(update(), evidence=[wrong], script=script, history=[], turn=1)
    correct = evidence("e2", resource_id="p2", verdict="correct", misconception=None, turn=2)
    repaired, _ = admit(
        update("repaired", support_ids=["e2"]),
        evidence=[wrong, correct],
        script=script,
        history=[confirmed],
        turn=2,
    )
    assert repaired["confirmation_ids"] == ["e1"]
    # 即使历史 note 被有界裁剪，也不能只凭后来的正确答案声称曾确认过错误。
    assert current([repaired], [correct])[0]["status"] == "suspected"
    assert description(script, [repaired], [correct]) is None


def test_only_verified_mistakes_reach_objective_results_even_after_solving():
    script = replace(
        reviewed_script(), assessment=AnswerAssessment(status="verified", source="test_fixture")
    )
    problem, ledger = Problem.model_validate(SHIRT), Ledger()
    ledger.answered(script.teaching[0], "incorrect", objective=False)
    before = ledger.outcome(script, problem, error_cause="method", diagnosis="模型猜测")
    assert ledger.wrong_attempts == 1 and before.wrong_attempts == 0
    assert not before.evidence_eligible and before.diagnosis is None
    ledger.solve()
    after = ledger.outcome(script, problem, error_cause="method", diagnosis="模型猜测")
    assert after.evidence_eligible and after.wrong_attempts == 0 and after.diagnosis is None
    ledger.answered(script.finals[0], "incorrect", objective=True)
    verified = ledger.outcome(script, problem)
    assert verified.wrong_attempts == 1
    old = ledger.model_dump(exclude={"verified_wrong_attempts"})
    assert Ledger.model_validate(old).verified_wrong_attempts == 0


def independent_correct(eid="e2", *, turn=2):
    return evidence(
        eid,
        resource_id="p2",
        question="计算 4+3 的值。",
        input={"type": "number", "value": "7"},
        verdict="correct",
        misconception=None,
        turn=turn,
    )


@pytest.mark.parametrize("initial_status", ["suspected", "repaired", "ruled_out"])
@pytest.mark.parametrize("via_suspected", [False, True])
def test_historical_counterevidence_survives_omission_and_history_clipping(
    initial_status, via_suspected
):
    script, wrong = reviewed_script(), evidence()
    correct = independent_correct()
    items = [wrong, correct]
    confirmed, _ = admit(update(), evidence=[wrong], script=script, history=[], turn=1)
    change = (
        update("suspected", contradict_ids=["e2"])
        if initial_status == "suspected"
        else update(initial_status, support_ids=["e2"])
    )
    resolved, reason = admit(change, evidence=items, script=script, history=[confirmed], turn=3)
    assert reason == "accepted"
    history = [resolved]  # 原确认已裁剪；最新记录仍须保留时序依据。
    if via_suspected:
        suspect, reason = admit(
            update("suspected"), evidence=items, script=script, history=history, turn=4
        )
        assert reason == "accepted" and suspect["counterevidence_ids"] == ["e2"]
        history = [suspect]
    rejected, reason = admit(update(), evidence=items, script=script, history=history, turn=5)
    assert rejected is None and reason == "newer_error_signal_required"
    # 新的同目标客观错误是复发；保留历史纠正依据，不能一刀切禁止重新确认。
    fresh = evidence("e3", turn=5)
    accepted, reason = admit(
        update(support_ids=["e3"]),
        evidence=[*items, fresh],
        script=script,
        history=history,
        turn=5,
    )
    assert reason == "accepted" and accepted["status"] == "confirmed"
    assert accepted["support_ids"] == ["e3"] and accepted["counterevidence_ids"] == ["e2"]
    assert current([accepted], [*items, fresh])[0]["status"] == "confirmed"


def test_reconfirmation_requires_evidence_after_the_resolution_turn_not_just_its_probe():
    script, wrong = reviewed_script(), evidence()
    correct = independent_correct()
    confirmed, _ = admit(update(), evidence=[wrong], script=script, history=[], turn=1)
    repaired, _ = admit(
        update("repaired", support_ids=["e2"]),
        evidence=[wrong, correct],
        script=script,
        history=[confirmed],
        turn=4,
    )
    between = evidence("e3", turn=3)
    note, reason = admit(
        update(support_ids=["e3"]),
        evidence=[wrong, correct, between],
        script=script,
        history=[repaired],
        turn=5,
    )
    assert note is None and reason == "newer_error_signal_required"


def test_missing_historical_counter_cannot_be_silently_forgotten():
    script, wrong = reviewed_script(), evidence()
    correct = independent_correct()
    suspect, _ = admit(
        update("suspected", contradict_ids=["e2"]),
        evidence=[wrong, correct],
        script=script,
        history=[],
        turn=2,
    )
    fresh = evidence("e3", turn=3)
    accepted, reason = admit(
        update(support_ids=["e3"]),
        evidence=[wrong, fresh],
        script=script,
        history=[suspect],
        turn=3,
    )
    assert accepted is None and reason == "historical_evidence_unavailable"
    # 即便已确认后才丢失历史反证，投影也必须降级；不修改已保存的记录。
    accepted, _ = admit(
        update(support_ids=["e3"]),
        evidence=[wrong, correct, fresh],
        script=script,
        history=[suspect],
        turn=3,
    )
    projected = current([accepted], [wrong, fresh])[0]
    assert projected["status"] == "suspected" and projected["unavailable_ids"] == ["e2"]
    assert accepted["status"] == "confirmed"


def test_policy_upgrade_preserves_legacy_resolution_boundary():
    script, wrong = reviewed_script(), evidence()
    correct = independent_correct()
    legacy = {
        "misconception": "m1",
        "status": "repaired",
        "support_ids": ["e2"],
        "confirmation_ids": ["e1"],
        "turn": 3,
        "policy_version": "2",
    }
    migrated = migrate([legacy])[0]
    assert migrated["status"] == "suspected" and migrated["legacy_status"] == "repaired"
    assert migrated["counterevidence_ids"] == ["e2"]
    assert migrated["reconsider_after_turn"] == 3
    assert migrate([migrated]) == [migrated]
    accepted, reason = admit(
        update(), evidence=[wrong, correct], script=script, history=[migrated], turn=4
    )
    assert accepted is None and reason == "newer_error_signal_required"
    fresh = evidence("e3", turn=4)
    accepted, reason = admit(
        update(support_ids=["e3"]),
        evidence=[wrong, correct, fresh],
        script=script,
        history=[migrated],
        turn=4,
    )
    assert reason == "accepted" and accepted["policy_version"] == "3"


def test_first_reviewed_confirmation_can_use_turn_zero_evidence():
    accepted, reason = admit(
        update(), evidence=[evidence(turn=0)], script=reviewed_script(), history=[], turn=1
    )
    assert reason == "accepted" and accepted["status"] == "confirmed"


def test_result_attribution_uses_objective_wrong_answers_when_nothing_is_confirmed():
    """2026-11-05：没有审定确认时，结果归到原题客观错答命中最多的误解；模型读出的判定、未核验小问上的
    错答、练习草稿都不参与；一样多取先出现的。内部诊断状态不受影响。"""
    script = plan_to_script(
        LessonPlan.model_validate(addition_plan()), Problem.model_validate(SHIRT)
    )
    model_read = evidence("r1", source="agent", objective=False)
    unverified = evidence(
        "u1", objective=False, reference_assessment={"status": "unverified", "source": "x"}
    )
    draft = evidence("d1", submitted=False)
    assert description(script, [], [model_read, unverified, draft]) is None
    first_m2 = evidence("e1", misconception="m2")
    then_m1 = evidence("e2", misconception="m1")
    # 一样多取先出现的
    assert description(script, [], [first_m2, then_m1]) == "以为八折是便宜了 80%"
    again_m1 = evidence("e3", misconception="m1")
    assert description(script, [], [first_m2, then_m1, again_m1]) == "把加法当成减法"
    suspected, reason = admit(
        update("suspected", misconception="m2", support_ids=["e1"]),
        evidence=[first_m2],
        script=script,
        history=[],
        turn=1,
    )
    assert reason == "accepted"
    # 模型怀疑别的误解不改变结果归因；归因也不会把内部状态变成确认
    assert description(script, [suspected], [then_m1, again_m1]) == "把加法当成减法"
    assert current([suspected], [first_m2])[0]["status"] == "suspected"
