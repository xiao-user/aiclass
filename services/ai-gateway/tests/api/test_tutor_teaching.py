"""通用决策必须用真实上下文，互动/真完成/恢复仍走同一套协议。"""

import asyncio
import copy
import json
from contextlib import aclosing

import pytest

from aigateway.harness.models import ModelRouter, ScriptedModel, Tier
from aigateway.main import create_app
from aigateway.ops.context import client_label
from aigateway.protocol.tutor import ChoiceInput, StartSessionRequest

from .helpers import blocks, client_for, completed, parse_sse
from .test_tutor_api import PLAN, SHIRT, start_body, turn


def proposal(resource="s2", *, method="diagnose", evidence=("practice-entry",), question=None):
    return {
        "method": method,
        "resource_id": None if question else resource,
        "question": question,
        "message": "先检查你刚才用到的关系。",
        "evidence_ids": list(evidence),
        "reason": "根据当前题与真实错答确认理解",
    }


def body(answer="64", *, sid="s1", problem=None):
    result = start_body(session_id=sid, **({"problem": problem} if problem else {}))
    result["context"].update(
        teachingPolicyVersion=1,
        initialAttempt={"kind": "number", "value": answer, "reportedCorrect": True, "hintsUsed": 0},
    )
    return result


def gateway(settings, decisions, *, reviews=(), generated=False, judgments=()):
    light = ScriptedModel(
        {
            "通用初中数学带练 Agent": [json.dumps(p, ensure_ascii=False) for p in decisions],
            "判断学生对当前问题": [json.dumps(p, ensure_ascii=False) for p in judgments],
            "你是耐心的初中数学老师": [
                '<block type="text">先检查这一步所用的关系。</block>' for _ in decisions
            ],
        }
    )
    verify = ScriptedModel(
        {
            "独立审核教学建议": [json.dumps(r) for r in reviews],
            "独立解出": [json.dumps({"final_answer": "160 元", "final_value": "160"})],
        }
    )
    routes = {Tier.light: [light], Tier.verify: [verify]}
    if generated:
        routes[Tier.reasoning] = [ScriptedModel([json.dumps(PLAN, ensure_ascii=False)])]
    return create_app(settings, router=ModelRouter(routes)), light, verify


def question(events):
    return next(b["markdown"] for b in reversed(blocks(events)) if b["type"] == "question")


async def test_initial_attempt_reaches_agent_and_is_independently_checked(settings):
    app, model, _ = gateway(settings, [proposal("s3"), proposal("s1")])
    async with client_for(app) as client:
        first = parse_sse((await client.post("/v1/tutor/sessions", json=body())).text)
        second = parse_sse(
            (await client.post("/v1/tutor/sessions", json=body("76.8", sid="s2"))).text
        )
    assert completed(first)["awaiting"]["kind"] == "choice"
    assert "八折" in question(first)
    assert "获利" in question(second)
    assert question(first) != question(second)
    prompt = str(model.requests[0].messages)
    assert '"value": "64"' in prompt and '"verdict": "incorrect"' in prompt
    assert "120" in prompt and "64" in prompt
    engine = app.state.container.tutor.sessions.get("s1").engine
    assert engine.teaching.evidence[0].verdict == "incorrect"  # 不信 reportedCorrect=true
    assert not engine.completed


async def test_cold_problem_has_topic_specific_first_question_not_generic_reading(settings):
    app, _, _ = gateway(settings, [proposal("p1")], generated=True)
    async with client_for(app) as client:
        opening = parse_sse(
            (await client.post("/v1/tutor/sessions", json=body("40", problem=SHIRT))).text
        )
    assert "打八折" in question(opening)
    assert "已知什么" not in question(opening)
    assert completed(opening)["awaiting"]["kind"] == "choice"
    assert completed(opening).get("outcome") is None


MICRO = {
    "phase": "strategy",
    "question": "八折出售时，付出的是标价的哪一部分？",
    "answer": {
        "kind": "choice",
        "value": "a",
        "choices": [{"key": "a", "text": "80%"}, {"key": "b", "text": "20%"}],
    },
    "hints": ["比较实付和优惠的含义。", "八折指支付原价的80%。"],
    "on_correct": "对，八折描述的是实付部分。",
}


async def test_reviewed_micro_question_then_new_decision_cannot_complete_original(settings):
    app, model, verify = gateway(
        settings,
        [
            proposal(question=MICRO),
            proposal("s4", method="verify", evidence=("answer:1",)),
        ],
        reviews=[{"approved": True, "reason": "独立核验通过"}],
    )
    async with client_for(app) as client:
        opening = parse_sse((await client.post("/v1/tutor/sessions", json=body())).text)
        assert question(opening) == MICRO["question"]
        assert completed(opening)["awaiting"]["choices"][0]["text"] == "80%"
        answer = {"input": {"type": "choice", "key": "a"}, "eventId": "micro"}
        following = parse_sse((await client.post("/v1/tutor/sessions/s1/turns", json=answer)).text)
        assert completed(following)["phase"] == "answer"
        assert completed(following).get("outcome") is None
        assert question(following) != MICRO["question"]
        replay = parse_sse((await client.post("/v1/tutor/sessions/s1/turns", json=answer)).text)
        assert blocks(replay) == blocks(following)
        assert len(model.requests) == 4 and len(verify.requests) == 1
        variant = await turn(client, "s1", {"type": "number", "value": "120"})
        assert completed(variant)["phase"] == "variant"
        done = completed(await turn(client, "s1", {"type": "command", "command": "skip_variant"}))
        assert done["outcome"]["solved"] and done["outcome"]["wrongAttempts"] == 1
        assert done["outcome"].get("suggestedErrorCause") is None


@pytest.mark.parametrize("review", [False, True])
async def test_unreviewed_or_answer_leaking_question_is_never_executed(settings, review):
    micro = copy.deepcopy(MICRO)
    if review:
        micro["question"] = "标价是120元，对吗？"  # 即使模型审核错放行，程序仍阻止泄漏
    app, _, _ = gateway(
        settings, [proposal(question=micro)], reviews=[{"approved": review, "reason": "测试审核"}]
    )
    async with client_for(app) as client:
        opened = parse_sse((await client.post("/v1/tutor/sessions", json=body())).text)
    assert question(opened) != micro["question"]
    state = app.state.container.tutor.sessions.get("s1").engine.teaching
    assert state.generated == 0 and state.decisions[-1]["source"] == "fallback"


async def test_restart_preserves_new_question_and_hint_budget_without_model(settings):
    app, model, _ = gateway(
        settings, [proposal(question=MICRO)], reviews=[{"approved": True, "reason": "正确"}]
    )
    async with client_for(app) as client:
        original = parse_sse((await client.post("/v1/tutor/sessions", json=body())).text)
        hinted = await turn(client, "s1", {"type": "hint_request", "level": 1})
        assert completed(hinted)["hint"]["usedLevel"] == 1
    restarted = create_app(settings, router=ModelRouter({}))
    async with client_for(restarted) as client:
        replay = parse_sse((await client.post("/v1/tutor/sessions", json=body())).text)
        assert blocks(replay) == blocks(original)
        locked = completed(await turn(client, "s1", {"type": "hint_request", "level": 2}))
        assert locked["hint"]["usedLevel"] == 1 and not locked["hint"]["available"]
    engine = restarted.state.container.tutor.sessions.get("s1").engine
    assert engine.step.id == "adaptive-1" and engine.teaching.generated == 1
    assert len(model.requests) == 2


async def test_interrupt_rolls_back_generated_question_evidence_and_decision(settings):
    app, _, _ = gateway(
        settings,
        [proposal("s3"), proposal(question=MICRO, evidence=("answer:1",))],
        reviews=[{"approved": True, "reason": "通过"}],
    )
    async with client_for(app) as client:
        await client.post("/v1/tutor/sessions", json=body())
        service = app.state.container.tutor
        token = client_label.set("dev")
        try:
            async with aclosing(service.send("s1", ChoiceInput(key="b"), "e1")) as stream:
                async for event in stream:
                    if event.event == "turn_started":
                        break
            engine = service.sessions.get("s1").engine
            assert engine.step.id == "s3"
            assert engine.teaching.generated == 0 and len(engine.teaching.decisions) == 1
            assert len(engine.teaching.evidence) == 1
            assert engine.export_state()["wrong_attempts"] == 1
        finally:
            client_label.reset(token)


async def test_invalid_evidence_reference_cannot_route_and_budget_is_bounded(settings, monkeypatch):
    app, model, _ = gateway(settings, [proposal("s4", evidence=("invented-evidence",))])
    async with client_for(app) as client:
        opening = parse_sse((await client.post("/v1/tutor/sessions", json=body())).text)
        assert completed(opening)["phase"] != "answer"
        # Limit policy, not an uncommitted mutation of the in-memory cache.
        monkeypatch.setattr("aigateway.tutor.service.MAX_DECISIONS", 1)
        await turn(client, "s1", {"type": "number", "value": "65"})
        assert len(model.requests) == 1


async def test_exhausted_task_budget_degrades_to_the_lesson_instead_of_failing_the_turn(
    settings, monkeypatch
):
    from dataclasses import replace

    from aigateway.harness.definition import BudgetLimits
    from aigateway.tutor.agent import TUTOR_AGENT, TutorAgent

    monkeypatch.setattr(
        TutorAgent, "definition", replace(TUTOR_AGENT, budget=BudgetLimits(model_calls=1))
    )
    app, model, _ = gateway(settings, [proposal("s2"), proposal("s3")])
    async with client_for(app) as client:
        opening = parse_sse((await client.post("/v1/tutor/sessions", json=body())).text)
        awaiting = completed(opening)["awaiting"]
        # The only model call is spent. Later turns keep going on the lesson's own questions
        # instead of failing with "please retry" forever.
        for _ in range(2):
            answer = (
                {"type": "choice", "key": awaiting["choices"][0]["key"]}
                if awaiting["kind"] == "choice"
                else {"type": "number", "value": "1"}
            )
            events = await turn(client, "s1", answer)
            assert not any(name == "error" for name, _ in events)
            awaiting = completed(events)["awaiting"]
        decisions = app.state.container.tutor.sessions.get("s1").engine.teaching.decisions
        assert decisions[-1]["source"] == "fallback" and "budget" in decisions[-1]["reason"]
    assert len(model.requests) == 1


async def test_old_session_keeps_original_path_and_policy_does_not_force_completion(settings):
    app, model, _ = gateway(settings, [])
    async with client_for(app) as client:
        opened = parse_sse((await client.post("/v1/tutor/sessions", json=start_body())).text)
        assert completed(opened)["phase"] == "understand"
        assert not model.requests
        missing = body()["context"]
        result = await client.post(
            "/v1/tutor/sessions/missing/restore",
            json={
                "problem": body()["problem"],
                "context": missing,
                "history": [{"type": "number", "value": "64"}],
            },
        )
        assert result.status_code == 409


async def test_adaptive_start_cancel_keeps_no_partial_task_decisions(settings):
    app, _, _ = gateway(settings, [proposal("s3")])
    service = app.state.container.tutor
    token = client_label.set("dev")
    try:
        async with aclosing(service.start(StartSessionRequest.model_validate(body()))) as stream:
            async for event in stream:
                if event.event == "turn_started":
                    break
        engine = service.sessions.get("s1").engine
        assert not engine.teaching.evidence and not engine.teaching.decisions
        assert engine.export_state()["wrong_attempts"] == 0
    finally:
        client_label.reset(token)


async def test_different_topic_uses_its_own_resource_not_discount_or_reading_template(settings):
    app, model, _ = gateway(settings, [proposal("s2", evidence=())])
    request = body()
    request["problem"] = {
        "id": "demo-right-triangle",
        "stem": "直角三角形的两直角边分别为6和8，求斜边上的高。",
    }
    request["context"].pop("initialAttempt")
    async with client_for(app) as client:
        opening = parse_sse((await client.post("/v1/tutor/sessions", json=request)).text)
    assert "三角形" in str(model.requests[0].messages)
    assert "已知什么" not in question(opening) and "八折" not in question(opening)
    assert completed(opening)["awaiting"]["kind"] != "none"


async def test_multiple_part_bank_problem_requires_whole_original_verification(settings):
    app, _, _ = gateway(settings, [proposal("s6")])
    request = body("3")
    request["problem"] = {"id": "demo-quadratic", "stem": "求二次函数的顶点与横轴交点。"}
    async with client_for(app) as client:
        await client.post("/v1/tutor/sessions", json=request)
        last_part = await turn(client, "s1", {"type": "number", "value": "3"})
    assert completed(last_part).get("outcome") is None
    engine = app.state.container.tutor.sessions.get("s1").engine
    assert engine.step.id == "verify-original"
    assert engine.step.awaiting.kind == "text" and not engine.completed


@pytest.mark.parametrize("has_draft", [False, True])
async def test_unsubmitted_draft_does_not_count_wrong_but_prior_help_is_preserved(
    settings, has_draft
):
    app, _, _ = gateway(
        settings,
        [proposal("s4", method="verify", evidence=("practice-entry",) if has_draft else ())],
    )
    request = body()
    request["context"]["practiceHintsUsed"] = 2
    if has_draft:
        request["context"]["initialAttempt"].pop("reportedCorrect")
    else:
        request["context"].pop("initialAttempt")
    async with client_for(app) as client:
        await client.post("/v1/tutor/sessions", json=request)
        final = await turn(client, "s1", {"type": "number", "value": "120"})
        assert completed(final)["phase"] == "variant"
        done = completed(await turn(client, "s1", {"type": "command", "command": "skip_variant"}))
        assert done["outcome"]["wrongAttempts"] == 0
        assert done["outcome"]["maxHintLevel"] == 2
        assert done["outcome"]["hintsUsed"] == 2


async def test_stop_during_cold_preparation_releases_turn_without_cancelling_shared_plan(
    settings, monkeypatch
):
    app, _, _ = gateway(settings, [], generated=True)
    service = app.state.container.tutor
    pending = asyncio.get_running_loop().create_future()
    monkeypatch.setattr(service.plans, "ensure", lambda *args: pending)
    token = client_label.set("dev")
    try:
        async with aclosing(
            service.start(StartSessionRequest.model_validate(body(problem=SHIRT)))
        ) as stream:
            assert (await anext(stream)).event == "status"

            async def remaining():
                return [event async for event in stream]

            rest = asyncio.create_task(remaining())
            await asyncio.sleep(0)
            await service.cancel("s1")
            assert not await asyncio.wait_for(rest, timeout=0.5)
        assert not pending.cancelled()
        assert service.sessions.get("s1").engine.teaching.calls == 0
        assert not service.sessions.get("s1").planned
    finally:
        pending.cancel()
        client_label.reset(token)


async def test_no_model_fallback_does_not_pretend_to_teach_a_generic_reading_method(settings):
    app = create_app(settings, router=ModelRouter({}))
    async with client_for(app) as client:
        opening = parse_sse(
            (await client.post("/v1/tutor/sessions", json=body(problem=SHIRT))).text
        )
        assert not any(b["type"] == "question" for b in blocks(opening))
        done = completed(await turn(client, "s1", {"type": "text", "text": "我卡在折扣的含义"}))
    assert not done["outcome"]["solved"] and not done["outcome"]["evidenceEligible"]
    assert done["outcome"]["methodPoints"] == []


async def test_adaptive_ready_blocks_have_no_artificial_typing_wait(settings):
    settings = settings.model_copy(update={"typing_tick_ms": 60_000, "typing_chars_per_tick": 1})
    app, _, _ = gateway(settings, [proposal("s2")])
    async with client_for(app) as client:
        response = await asyncio.wait_for(client.post("/v1/tutor/sessions", json=body()), timeout=2)
    events = parse_sse(response.text)
    for block in blocks(events):
        if "markdown" not in block:
            continue
        deltas = [
            e["delta"]
            for name, e in events
            if name == "block_delta" and e["blockId"] == block["id"]
        ]
        assert "".join(deltas) == block["markdown"]
    assert completed(events)["awaiting"]["kind"] != "none"
    assert not completed(events).get("outcome")


async def test_unavailable_adaptive_lesson_does_not_praise_unverified_answer(settings):
    app = create_app(settings, router=ModelRouter({}))
    request = body(problem={"id": "unavailable-self", "stem": "Solve 2x=6"})
    async with client_for(app) as client:
        await client.post("/v1/tutor/sessions", json=request)
        events = await turn(client, "s1", {"type": "text", "text": "x=100"})
    assert all(b.get("tone") != "positive" for b in blocks(events))
    outcome = completed(events)["outcome"]
    assert not outcome["solved"] and not outcome["evidenceEligible"]


async def test_real_model_delta_arrives_before_generation_finishes_and_question_stays_verified(
    settings, monkeypatch
):
    from aigateway.harness.models.base import Finished, TextDelta
    from aigateway.protocol.tutor import BlockDelta, TurnCompleted

    app, model, _ = gateway(settings, [proposal("s3")])
    original = model.stream
    release = asyncio.Event()

    async def stream(request):
        if not request.json_mode:
            model.requests.append(request)
            yield TextDelta('<block type="text">先检查实付与原价的关系。')
            await release.wait()
            yield TextDelta("再判断折扣表示哪一部分。</block>")
            yield Finished()
        else:
            async for chunk in original(request):
                yield chunk

    monkeypatch.setattr(model, "stream", stream)
    service = app.state.container.tutor
    token = client_label.set("dev")
    seen = []
    try:
        async with aclosing(service.start(StartSessionRequest.model_validate(body()))) as events:
            async with asyncio.timeout(2):
                async for event in events:
                    seen.append(event)
                    if isinstance(event, BlockDelta):
                        break
            assert not release.is_set()
            assert not any(isinstance(e, TurnCompleted) for e in seen)
            assert any(
                e.event == "status" and e.activity and e.activity.skill == "tutor.decide"
                for e in seen
            )
            assert any(
                e.event == "status" and e.activity and e.activity.skill == "tutor.explain"
                for e in seen
            )
            release.set()
            seen.extend([event async for event in events])
        end = next(e for e in seen if isinstance(e, TurnCompleted))
        assert end.awaiting.choices and end.outcome is None
        questions = [
            e.block.markdown
            for e in seen
            if e.event == "block_completed" and e.block.type == "question"
        ]
        assert len(questions) == 1 and "八折" in questions[0]
        narrative = "".join(
            e.block.markdown
            for e in seen
            if e.event == "block_completed" and e.block.type == "text"
        )
        assert "120" not in narrative and "你算出来了吗" not in narrative
        assert "先不说" not in narrative
        calls = len(model.requests)
        replay = [
            event async for event in service.start(StartSessionRequest.model_validate(body()))
        ]
        assert len(model.requests) == calls
        assert len([e for e in replay if e.event == "block_completed"]) == len(
            [e for e in seen if e.event == "block_completed"]
        )
    finally:
        release.set()
        client_label.reset(token)


async def test_stop_mid_model_stream_rolls_back_without_committing_student_progress(
    settings, monkeypatch
):
    from aigateway.harness.models.base import TextDelta
    from aigateway.protocol.tutor import BlockDelta

    app, model, _ = gateway(settings, [proposal("s3")])
    original = model.stream
    exited = asyncio.Event()

    async def stream(request):
        if not request.json_mode:
            try:
                yield TextDelta('<block type="text">先比较两个量的关系。')
                await asyncio.Event().wait()
            finally:
                exited.set()
        else:
            async for chunk in original(request):
                yield chunk

    monkeypatch.setattr(model, "stream", stream)
    service = app.state.container.tutor
    token = client_label.set("dev")
    try:
        async with aclosing(service.start(StartSessionRequest.model_validate(body()))) as events:
            async with asyncio.timeout(2):
                async for event in events:
                    if isinstance(event, BlockDelta):
                        break
            await service.cancel("s1")
            assert [e async for e in events] == []
        assert exited.is_set()
        session = service.sessions.get("s1")
        assert not session.engine.completed and not session.engine.teaching.decisions
        assert session.input_count == 0 and not session.conversation
    finally:
        client_label.reset(token)


@pytest.mark.parametrize(
    "summary,visible",
    [("先分清折扣表示实付还是优惠，再检查你的关系式。", True), ("最终答案是120元。", False)],
)
async def test_public_teaching_intent_is_dynamic_but_cannot_leak_answer(settings, summary, visible):
    decision = proposal("s3")
    decision["public_summary"] = summary
    app, _, _ = gateway(settings, [decision])
    async with client_for(app) as client:
        events = parse_sse((await client.post("/v1/tutor/sessions", json=body())).text)
    summaries = [
        event.get("activity", {}).get("summary") for _, event in events if event.get("activity")
    ]
    assert (summary in summaries) is visible
