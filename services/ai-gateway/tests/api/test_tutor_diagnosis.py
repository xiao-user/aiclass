"""带练准入在真实 Runner / SSE / 隔离 SQLite 中的验收，不调用真实模型。"""

import json
import os
import sqlite3
from dataclasses import replace
from pathlib import Path

from aigateway.tutor import agent as agent_module

from ..tutor.test_diagnosis import addition_plan
from ..tutor_kit import SHIRT, body, decision, gateway, plan
from .helpers import blocks, client_for, completed
from .test_tutor_agent import agent_of, decide_requests, send, start

PROBLEM = {
    **SHIRT,
    "id": "diagnosis-implementation-synthetic",
    "stem": SHIRT["stem"] + "（用元作答）",
}


def capture(name, app, model, turns, outputs):
    """显式要求时导出合成轨迹；正常测试不写仓库。"""
    target = os.environ.get("TUTOR_DIAGNOSIS_EVIDENCE_DIR")
    if target:
        directory = Path(target)
        directory.mkdir(parents=True, exist_ok=True)
        data = {
            "synthetic_only": True,
            "problem": PROBLEM,
            "scripted_decisions": outputs,
            "requests": [
                [{"role": m.role, "content": m.content} for m in r.messages]
                for r in decide_requests(model)
            ],
            "sse": turns,
            "checkpoint": agent_of(app).snapshot(),
        }
        (directory / f"{name}.json").write_text(
            json.dumps(data, ensure_ascii=False, indent=2) + "\n"
        )


async def test_conflicting_planned_checkpoint_is_never_shown_or_graded(settings):
    raw = addition_plan()
    raw["steps"][0]["answer"]["value"] = "6"  # 独立 oracle：2+3=5，原题 final=160 不能证明 6 对。
    outputs = [decision("p1"), decision("final", move="verify")]
    app, model, _ = gateway(settings, plans=[raw], solve="160", decide=outputs)
    async with client_for(app) as client:
        turns = [await start(client, body(problem=PROBLEM))]
        assert all("2+3" not in b.get("markdown", "") for b in blocks(turns[0]))
        assert agent_of(app).current_step.question == "计算 4+3 的值。"
        turns.append(await send(client, {"type": "number", "value": "7"}))
    agent = agent_of(app)
    assert agent.evidence[-1].verdict == "correct" and agent.evidence[-1].objective
    assert agent.ledger.wrong_attempts == agent.ledger.verified_wrong_attempts == 0
    capture("01-conflicting-reference", app, model, turns, outputs)


async def test_unverified_checkpoint_is_teaching_reference_not_objective_outcome(settings):
    outputs = [decision("p1"), decision("p1"), decision(move="check_in")]
    app, model, _ = gateway(settings, plans=[plan(variant=None)], solve="160", decide=outputs)
    async with client_for(app) as client:
        turns = [await start(client, body(problem=PROBLEM))]
        turns.append(await send(client, {"type": "choice", "key": "b"}))
        turns.append(await send(client, {"type": "choice", "key": "b"}))
        turns.append(await send(client, {"type": "choice", "key": "stop"}))
    item = agent_of(app).evidence[-1]
    assert item.reference_assessment.status == "unverified" and not item.objective
    # 答案键没核验：不标对错、不补固定的话（Agent 这里什么也没说，只重问这一问）
    assert [b["type"] for b in blocks(turns[1])] == ["question"]
    result = completed(turns[-1])["outcome"]
    assert result["wrongAttempts"] == 0 and not result["evidenceEligible"]
    assert agent_of(app).ledger.wrong_attempts == 2
    capture("02-provisional-reference", app, model, turns, outputs)


async def test_overlapping_diagnosis_evidence_is_rejected_and_persisted(settings):
    outputs = [
        decision("p1"),
        decision(
            "final",
            move="verify",
            diagnosis={
                "misconception": "m2",
                "status": "confirmed",
                "support_ids": ["answer:1"],
                "contradict_ids": ["answer:1"],
                "note": "把正确作答同时当支持和反证",
            },
        ),
    ]
    app, model, _ = gateway(settings, plans=[plan(variant=None)], solve="160", decide=outputs)
    async with client_for(app) as client:
        turns = [await start(client, body(problem=PROBLEM))]
        turns.append(await send(client, {"type": "choice", "key": "a"}))
    before = agent_of(app).snapshot()
    assert before["diagnosis"] == []
    assert before["diagnosis_admissions"][-1]["reason"] == "overlapping_evidence"
    # 使用同一个 tmp_path SQLite 的新服务恢复，不把 Python 对象留存误当持久化。
    recovered, _, _ = gateway(settings)
    async with client_for(recovered) as client:
        turns.append(await send(client, {"type": "number", "value": "160"}))
    assert agent_of(recovered).diagnosis_admissions == before["diagnosis_admissions"]
    assert "diagnosis" not in completed(turns[-1])["outcome"]
    capture("03-rejected-diagnosis-recovery", recovered, model, turns, outputs)


async def test_reviewed_probe_has_a_complete_positive_path_and_final_does_not_change_repair(
    settings, monkeypatch
):
    original = agent_module.plan_to_script

    def reviewed(plan, problem, **options):
        script = original(plan, problem, **options)
        return replace(
            script,
            steps=[
                replace(s, diagnosis_targets=("m1",)) if not s.final else s for s in script.steps
            ],
        )

    monkeypatch.setattr(agent_module, "plan_to_script", reviewed)
    outputs = [
        decision("p1"),
        decision(
            "p2",
            move="socratic",
            diagnosis={
                "misconception": "m1",
                "status": "confirmed",
                "support_ids": ["answer:1"],
            },
        ),
        decision(
            "final",
            move="verify",
            diagnosis={
                "misconception": "m1",
                "status": "repaired",
                "support_ids": ["answer:2"],
            },
        ),
    ]
    app, model, _ = gateway(settings, plans=[addition_plan()], solve="160", decide=outputs)
    async with client_for(app) as client:
        turns = [await start(client, body(problem=PROBLEM))]
        turns.append(await send(client, {"type": "number", "value": "-1"}))
        assert agent_of(app).current_diagnosis()[0]["status"] == "confirmed"
        turns.append(await send(client, {"type": "number", "value": "7"}))
        assert agent_of(app).current_diagnosis()[0]["status"] == "repaired"
        turns.append(await send(client, {"type": "number", "value": "160"}))
    agent = agent_of(app)
    outcome = completed(turns[-1])["outcome"]
    assert outcome["solved"] and outcome["diagnosis"] == "把加法当成减法"
    assert [d["status"] for d in agent.diagnosis] == ["confirmed", "repaired"]
    assert all(d["accepted"] for d in agent.diagnosis_admissions)
    assert agent.verify(completed(turns[-1]), agent.snapshot(), True)
    tampered = dict(completed(turns[-1]))
    tampered["outcome"] = {**tampered["outcome"], "diagnosis": "未经准入的诊断"}
    assert not agent.verify(tampered, agent.snapshot(), True)
    capture("04-reviewed-probe-positive", app, model, turns, outputs)


async def test_legacy_conflict_already_on_screen_is_uncertain_even_for_text(settings):
    app, model, _ = gateway(
        settings,
        plans=[addition_plan()],
        solve="160",
        decide=[decision("p1"), decision("final", move="verify")],
    )
    async with client_for(app) as client:
        await start(client, body(problem=PROBLEM))
    agent = agent_of(app)
    # 模拟升级前已展示的冲突小问；仅修改隔离测试任务中的持久检查点。
    state = agent.snapshot()
    step = state["script"]["steps"][0]
    step["accept"] = {"number": 6}
    step.pop("answerAssessment")
    store = app.state.container.tasks.tasks
    assert store.path.is_relative_to(settings.data_dir)
    with sqlite3.connect(store.path) as db:
        changed = db.execute(
            "UPDATE tasks SET checkpoint=? WHERE owner=? AND task_id=?",
            (json.dumps(state), agent.owner, agent.id),
        ).rowcount
    assert changed == 1
    async with client_for(app) as client:
        events = await send(client, {"type": "text", "text": "我算出五"})
    agent = agent_of(app)
    assert agent.evidence[-1].verdict == "unsure" and agent.ledger.wrong_attempts == 0
    # 不判对错：不标记，也不把“参考有冲突”说给学生；告诉 Agent，由它接住学生的话
    assert all(b["type"] not in ("verdict", "feedback") for b in blocks(events))
    assert "这一问的参考答案有冲突，不判对错。" in str(model.requests[-1].messages[1].content)


async def test_malformed_diagnosis_is_audited_without_breaking_the_teaching_turn(settings):
    app, _, _ = gateway(
        settings,
        plans=[plan(variant=None)],
        solve="160",
        decide=[decision("p1", diagnosis={"status": "invented", "misconception": "m1"})],
    )
    async with client_for(app) as client:
        result = await start(client, body(problem=PROBLEM))
    agent = agent_of(app)
    assert completed(result)["awaiting"]["kind"] == "choice" and not agent.diagnosis
    assert agent.diagnosis_admissions[-1]["reason"] == "invalid_schema"
    assert agent.diagnosis_admissions[-1]["proposal"]["status"] == "invented"


async def test_runner_rejection_rolls_back_an_admitted_diagnosis_and_its_grade(
    settings, monkeypatch
):
    app, _, _ = gateway(
        settings,
        plans=[addition_plan()],
        solve="160",
        decide=[
            decision("p1"),
            decision(
                "p2",
                diagnosis={
                    "misconception": "m1",
                    "status": "suspected",
                    "support_ids": ["answer:1"],
                },
            ),
        ],
    )
    async with client_for(app) as client:
        await start(client, body(problem=PROBLEM))
    agent = agent_of(app)
    observed = []

    def reject(result, checkpoint, completed):
        observed.append(checkpoint)
        return False

    monkeypatch.setattr(agent, "verify", reject)
    async with client_for(app) as client:
        events = await send(client, {"type": "number", "value": "-1"})
    assert observed[0]["diagnosis_admissions"][-1]["accepted"] is True
    assert all(name != "turn_completed" for name, _ in events)
    saved = app.state.container.tasks.tasks.load(agent.owner, agent.id, agent.definition)
    assert saved["diagnosis"] == saved["diagnosis_admissions"] == saved["evidence"] == []
    assert agent.diagnosis == agent.diagnosis_admissions == agent.evidence == []
    assert agent.ledger.wrong_attempts == agent.ledger.verified_wrong_attempts == 0


async def test_old_wrong_answer_cannot_reconfirm_after_reviewed_repair(settings, monkeypatch):
    original = agent_module.plan_to_script

    def reviewed(plan, problem, **options):
        script = original(plan, problem, **options)
        return replace(
            script,
            steps=[
                replace(s, diagnosis_targets=("m1",)) if not s.final else s for s in script.steps
            ],
        )

    monkeypatch.setattr(agent_module, "plan_to_script", reviewed)
    outputs = [
        decision("p1"),
        decision(
            "p2",
            diagnosis={
                "misconception": "m1",
                "status": "confirmed",
                "support_ids": ["answer:1"],
            },
        ),
        decision(
            "final",
            move="verify",
            diagnosis={
                "misconception": "m1",
                "status": "repaired",
                "support_ids": ["answer:2"],
            },
        ),
        decision(
            "final",
            move="verify",
            diagnosis={
                "misconception": "m1",
                "status": "confirmed",
                "support_ids": ["answer:1"],
            },
        ),
    ]
    app, model, _ = gateway(settings, plans=[addition_plan()], solve="160", decide=outputs)
    async with client_for(app) as client:
        turns = [await start(client, body(problem=PROBLEM))]
        for value in ["-1", "7", "100"]:
            turns.append(await send(client, {"type": "number", "value": value}))
    agent = agent_of(app)
    admission = agent.diagnosis_admissions[-1]
    assert not admission["accepted"] and admission["reason"] == "newer_error_signal_required"
    saved = app.state.container.tasks.tasks.load(agent.owner, agent.id, agent.definition)
    restored = agent_module.TutorAgent.from_checkpoint(agent.deps, agent.owner, agent.id, saved)
    assert restored.current_diagnosis()[0]["status"] == "repaired"
    assert restored.current_diagnosis()[0]["counterevidence_ids"] == ["answer:2"]
    assert len(restored.evidence) == 3  # 只拒诊断升级，正常作答与下一问仍应提交。
    capture("05-stale-reconfirmation-rejected", app, model, turns, outputs)
