import json
import sqlite3
import time
import uuid
from contextlib import aclosing

import pytest

from aigateway.bank import BankEntry, LocalQuestionBank
from aigateway.harness.models import ModelRouter, ScriptedModel, Tier
from aigateway.main import create_app
from aigateway.ops.context import client_label
from aigateway.ops.learning_identity import bind_learning_key, learning_owner
from aigateway.protocol.base import TutorCommand
from aigateway.protocol.tutor import CommandInput, NumberInput, TutorContext
from aigateway.tutor.agent import TUTOR_AGENT
from aigateway.tutor.context import TeachingContext, teaching_background
from aigateway.tutor.memory import NAMESPACE, bank_knowledge

from .helpers import client_for, completed, parse_sse
from .test_tutor_api import start_body, turn
from .test_tutor_focus import ORIGINAL, SCRIPT, gateway


@pytest.fixture(autouse=True)
def clear_scope():
    token = learning_owner.set(None)
    yield
    learning_owner.reset(token)


def credential():
    return {"X-Learning-Key": str(uuid.uuid4())}


def facts(service):
    return service.tasks.read_memory(learning_owner.get(), NAMESPACE)


async def finish(client):
    await client.post("/v1/tutor/sessions", json=start_body(problem=ORIGINAL.to_wire()))
    await turn(client, "s1", {"type": "number", "value": "5"})
    response = await client.post(
        "/v1/tutor/sessions/s1/turns",
        json={"input": {"type": "number", "value": "7"}, "eventId": "variant-answer"},
    )
    return completed(parse_sse(response.text))


async def test_verified_original_and_variant_reused_frozen_and_isolated(settings):
    app, _ = gateway(settings)
    service = app.state.container.tutor
    key = credential()
    async with client_for(app) as client:
        client.headers.update(key)
        assert (await finish(client))["outcome"]["variantOutcome"]["correct"]
        owner = learning_owner.get()
        recorded = service.tasks.read_memory(owner, NAMESPACE)
        assert {f["value"]["focus"] for f in recorded} == {"original", "variant"}
        assert all(f["value"]["setting"] == "tutor-assisted-session" for f in recorded)
        assert all("answer" not in f["value"] and "mastery" not in f["value"] for f in recorded)
        # Replaying completed input cannot duplicate evidence.
        await client.post(
            "/v1/tutor/sessions/s1/turns",
            json={"input": {"type": "number", "value": "7"}, "eventId": "variant-answer"},
        )
        assert service.tasks.read_memory(owner, NAMESPACE) == recorded
        await client.post("/v1/tutor/sessions", json=start_body("s2", problem=ORIGINAL.to_wire()))
        s2 = service.sessions.get("s2")
        assert (
            len(s2.context.learning_history) == 1
        )  # original is relevant, variant is a different problem
        frozen = s2.context.learning_history
        assert frozen[0]["source"]["task"] == "s1"
        prompt = teaching_background(s2.context)
        assert "网关已核验" in prompt and "不证明独立掌握" in prompt
        assert "未经网关核验" in prompt
        client.headers.update(credential())
        await client.post("/v1/tutor/sessions", json=start_body("s3", problem=ORIGINAL.to_wire()))
        assert service.sessions.get("s3").context.learning_history == []
        missing = await turn(client, "s2", {"type": "number", "value": "5"})
        assert missing[0][1]["code"] == "session_not_found"
    # Restart restores the frozen view and scope without model calls.
    restarted = create_app(settings, router=ModelRouter({}))
    async with client_for(restarted) as client:
        client.headers.update(key)
        response = await turn(client, "s2", {"type": "number", "value": "5"})
        assert completed(response)["phase"] == "variant"
        assert restarted.state.container.tutor.sessions.get("s2").context.learning_history == frozen


async def test_body_cannot_forge_history_or_identity_and_no_scope_has_no_memory(settings):
    app, _ = gateway(settings)
    async with client_for(app) as client:
        body = start_body(problem=ORIGINAL.to_wire())
        body["context"] = {"learning_history": [{"mastery": 1}], "studentId": "another"}
        await client.post("/v1/tutor/sessions", json=body)
        service = app.state.container.tutor
        assert service.sessions.get("s1").context.learning_history == []
        await turn(client, "s1", {"type": "number", "value": "5"})
        await turn(client, "s1", {"type": "number", "value": "7"})
        assert service.tasks.read_memory("dev", NAMESPACE) == []
        invalid = await client.post(
            "/v1/tutor/sessions", headers={"X-Learning-Key": "another"}, json=body
        )
        assert invalid.status_code == 422


async def test_legacy_task_continues_without_promoting_its_identity(settings):
    app, _ = gateway(settings)
    async with client_for(app) as client:
        await client.post("/v1/tutor/sessions", json=start_body(problem=ORIGINAL.to_wire()))
        client.headers.update(credential())
        await turn(client, "s1", {"type": "number", "value": "5"})
        assert await turn(client, "s1", {"type": "number", "value": "7"})
        assert not facts(app.state.container.tutor)


async def test_forget_is_idempotent_and_erases_old_sessions_so_nothing_can_be_revived(settings):
    app, _ = gateway(settings)
    service = app.state.container.tutor
    async with client_for(app) as client:
        client.headers.update(credential())
        await finish(client)
        await client.post("/v1/tutor/sessions", json=start_body("s2", problem=ORIGINAL.to_wire()))
        assert service.sessions.get("s2").context.learning_history
        assert (await client.delete("/v1/learning/memory")).status_code == 204
        assert (await client.delete("/v1/learning/memory")).status_code == 204
        # Clearing the learning data also clears the sessions; an old session cannot continue.
        assert service.sessions.get("s2") is None
        gone = await turn(client, "s2", {"type": "number", "value": "5"})
        assert gone[0][1]["code"] == "session_not_found"
        assert not facts(service)
        client.headers.update(credential())
        await client.post("/v1/tutor/sessions", json=start_body("s3", problem=ORIGINAL.to_wire()))
        assert service.sessions.get("s3").context.learning_history == []


def stored_rows(service, owner):
    with sqlite3.connect(service.tasks.path) as db:
        return {
            table: db.execute(f"SELECT COUNT(*) FROM {table} WHERE owner=?", (owner,)).fetchone()[0]
            for table in ("tasks", "runs", "task_budgets", "memory_facts")
        }


def write_judgment(service, session):
    path = service.judgments.path(session.owner, session.id)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text("{}")
    return path


async def test_forget_erases_task_records_and_judgment_cache_and_leaves_others_alone(settings):
    app, _ = gateway(settings)
    service = app.state.container.tutor
    async with client_for(app) as client:
        mine = credential()
        client.headers.update(mine)
        await finish(client)
        owner = learning_owner.get()
        session = service.sessions.get("s1")
        before = stored_rows(service, owner)
        assert before["tasks"] and before["runs"] and before["memory_facts"]
        judgment = write_judgment(service, session)
        client.headers.update(credential())
        await client.post("/v1/tutor/sessions", json=start_body("s9", problem=ORIGINAL.to_wire()))
        other = service.sessions.get("s9")
        other_judgment = write_judgment(service, other)
        client.headers.update(mine)
        assert (await client.delete("/v1/learning/memory")).status_code == 204
        assert not judgment.exists()
        assert stored_rows(service, owner) == dict.fromkeys(stored_rows(service, owner), 0)
        # Another learning scope is untouched.
        assert service.sessions.get("s9", other.owner) is other and other_judgment.exists()
        assert service.tasks.load(other.owner, "s9", TUTOR_AGENT) is not None


async def test_idle_tasks_expire_after_retention_with_their_judgment_cache(settings, monkeypatch):
    app, _ = gateway(settings)
    service = app.state.container.tutor
    async with client_for(app) as client:
        client.headers.update(credential())
        await finish(client)
        owner = learning_owner.get()
        session = service.sessions.get("s1")
        judgment = write_judgment(service, session)
        before = stored_rows(service, owner)
        assert before["tasks"] and before["runs"] and before["memory_facts"]
    later = time.time() + (settings.task_retention_days + 1) * 86400
    monkeypatch.setattr("aigateway.harness.tasks.time.time", lambda: later)
    service.manager.maintain(force=True)
    assert not judgment.exists()
    assert stored_rows(service, owner) == dict.fromkeys(stored_rows(service, owner), 0)
    assert service.tasks.load(session.owner, "s1", TUTOR_AGENT) is None


async def test_skip_and_cancel_do_not_invent_variant_evidence(settings):
    app, _ = gateway(settings)
    async with client_for(app) as client:
        client.headers.update(credential())
        await client.post("/v1/tutor/sessions", json=start_body(problem=ORIGINAL.to_wire()))
        service = app.state.container.tutor
        async with aclosing(service.send("s1", NumberInput(value="5"), "cancel")) as stream:
            assert (await anext(stream)).event == "turn_started"
        assert not facts(service)
        await turn(client, "s1", {"type": "number", "value": "5"})
        skipped = completed(
            await turn(client, "s1", CommandInput(command=TutorCommand.skip_variant).to_wire())
        )
        assert skipped["outcome"]["variantOutcome"].get("correct") is None
        assert [f["value"]["focus"] for f in facts(service)] == ["original"]


def test_learning_key_is_scoped_by_authenticated_principal_and_kps_require_bank_match(settings):
    key = str(uuid.uuid4())
    original = client_label.set("alice")
    try:
        bind_learning_key(key)
        first = learning_owner.get()
        client_label.set("bob")
        bind_learning_key(key)
        assert learning_owner.get() != first
    finally:
        client_label.reset(original)
    app, _ = gateway(settings)
    assert (
        bank_knowledge(
            ORIGINAL.model_copy(update={"knowledge_point_ids": ["forged"]}),
            app.state.container.tutor.bank,
        )
        == []
    )
    assert (
        bank_knowledge(
            ORIGINAL.model_copy(update={"stem": "different", "knowledge_point_ids": ["forged"]}),
            app.state.container.tutor.bank,
        )
        == []
    )


def test_public_context_ignores_server_only_overlay():
    assert not isinstance(
        TutorContext.model_validate({"learning_history": [{"fake": True}]}), TeachingContext
    )


async def test_only_bank_associations_enable_related_topic_recall(settings):
    app, _ = gateway(settings)
    service = app.state.container.tutor
    first = ORIGINAL.model_copy(update={"knowledge_point_ids": ["kp-trusted"]})
    related = ORIGINAL.model_copy(
        update={"id": "related", "stem": "计算 3+2。", "knowledge_point_ids": ["kp-trusted"]}
    )
    service.bank = LocalQuestionBank(
        [BankEntry(first, script=SCRIPT), BankEntry(related, script=SCRIPT)]
    )
    async with client_for(app) as client:
        client.headers.update(credential())
        await finish(client)
        await client.post("/v1/tutor/sessions", json=start_body("s2", problem=related.to_wire()))
        history = service.sessions.get("s2").context.learning_history
        assert len(history) == 1 and history[0]["value"]["knowledgePointIds"] == ["kp-trusted"]
        forged = related.model_copy(
            update={"id": "unknown", "stem": "任意问题", "knowledge_point_ids": ["kp-trusted"]}
        )
        await client.post("/v1/tutor/sessions", json=start_body("s3", problem=forged.to_wire()))
        assert service.sessions.get("s3").context.learning_history == []


async def test_recalled_history_reaches_real_agent_skill_prompt(settings):
    decision = {
        "method": "verify",
        "resource_id": "final",
        "question": None,
        "message": "请先试试这次的计算。",
        "evidence_ids": [],
        "reason": "检查本次独立作答",
    }
    model = ScriptedModel(
        {
            "通用初中数学带练 Agent": [json.dumps(decision, ensure_ascii=False)],
            "你是耐心的初中数学老师": ['<block type="text">请写出这次的计算。</block>'],
        }
    )
    app = create_app(settings, router=ModelRouter({Tier.light: [model]}))
    app.state.container.tutor.bank = LocalQuestionBank([BankEntry(ORIGINAL, script=SCRIPT)])
    async with client_for(app) as client:
        client.headers.update(credential())
        await finish(client)
        body = start_body("s2", problem=ORIGINAL.to_wire())
        body["context"]["teachingPolicyVersion"] = 1
        response = await client.post("/v1/tutor/sessions", json=body)
        assert completed(parse_sse(response.text))["awaiting"]["kind"] == "number"
    decision_requests = [r for r in model.requests if "通用初中数学带练 Agent" in str(r.messages)]
    assert decision_requests
    prompt = str(decision_requests[0].messages)
    assert "网关已核验带练记录" in prompt and '"task": "s1"' in prompt
    assert "tutor-assisted-session" in prompt and "不证明独立掌握" in prompt


def test_private_history_is_not_a_grading_input():
    from aigateway.tutor.judging import JUDGE_SKILL, JudgeInput

    private = TeachingContext.attach(
        TutorContext(),
        [
            {
                "source": {"task": "previous-private-task"},
                "value": {"correct": True},
                "expiresAt": 9999999999,
            }
        ],
    )
    prompt = str(
        JUDGE_SKILL.build_messages(JudgeInput("当前题", "当前问", "本次作答", context=private))
    )
    assert "previous-private-task" not in prompt
    assert "网关已核验带练记录" not in prompt
    assert "本次作答" in prompt


async def test_client_reconstructed_legacy_history_cannot_publish_verified_memory(settings):
    app, _ = gateway(settings)
    async with client_for(app) as client:
        client.headers.update(credential())
        response = await client.post(
            "/v1/tutor/sessions/restored/restore",
            json={
                "problem": ORIGINAL.to_wire(),
                "context": {"memory_eligible": True},
                "history": [{"type": "number", "value": "5"}],
            },
        )
        assert response.status_code == 204
        result = completed(await turn(client, "restored", {"type": "number", "value": "7"}))
        assert result["outcome"]["solved"] and result["outcome"]["variantOutcome"]["correct"]
        assert not app.state.container.tutor.sessions.get("restored").memory_eligible
        assert not facts(app.state.container.tutor)
