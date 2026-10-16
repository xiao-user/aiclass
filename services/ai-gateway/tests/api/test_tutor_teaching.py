"""通用决策必须用真实上下文，互动/真完成/恢复仍走同一套协议。"""

import asyncio
import copy
import json
from contextlib import aclosing

import pytest

from aigateway.harness.models import ModelRouter, ScriptedModel, ScriptedReply, Tier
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


def gateway(
    settings,
    decisions,
    *,
    reviews=(),
    generated=False,
    judgments=(),
    hints=(),
    wrapups=(),
    plan=PLAN,
):
    light = ScriptedModel(
        {
            "通用初中数学带练 Agent": [json.dumps(p, ensure_ascii=False) for p in decisions],
            "判断学生对当前问题": [json.dumps(p, ensure_ascii=False) for p in judgments],
            "点了「给我提示」": [
                h if isinstance(h, ScriptedReply) else json.dumps({"hint": h}, ensure_ascii=False)
                for h in hints
            ],
            "为这次讲题收尾": [
                w if isinstance(w, ScriptedReply) else json.dumps(w, ensure_ascii=False)
                for w in wrapups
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
        routes[Tier.reasoning] = [ScriptedModel([json.dumps(plan, ensure_ascii=False)])]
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
        assert len(model.requests) == 2 and len(verify.requests) == 1  # 每轮一次决策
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
    app, _, verify = gateway(
        settings, [proposal(question=micro)], reviews=[{"approved": review, "reason": "测试审核"}]
    )
    async with client_for(app) as client:
        opened = parse_sse((await client.post("/v1/tutor/sessions", json=body())).text)
    assert question(opened) != micro["question"]
    state = app.state.container.tutor.sessions.get("s1").engine.teaching
    assert state.generated == 0 and state.decisions[-1]["source"] == "fallback"
    # 提问里写了答案的，程序先拦下，不再白等十来秒的独立审核；没写答案的才送去审核（这里被拒绝）
    assert len(verify.requests) == (0 if review else 1)


def review_requests(verify):
    """独立审核的请求（备课时的独立解题也走验证档，要分开）。"""
    return [r for r in verify.requests if "独立审核教学建议" in str(r.messages[0].content)]


FORMULA = {
    "phase": "strategy",
    "question": "先算个小的：$20 \\times 0.8$ 等于多少元？",
    "answer": {"kind": "number", "value": "16", "unit": "元"},
    "hints": ["用乘法。", "20 乘 0.8。"],
    "on_correct": "对，乘以 0.8 就是打八折。",
}


async def test_review_of_a_question_with_formulas_gets_the_program_results_and_no_tools(settings):
    app, _, verify = gateway(
        settings,
        [proposal(question=FORMULA)],
        reviews=[{"approved": True, "reason": "程序验算一致"}],
    )
    async with client_for(app) as client:
        opened = parse_sse((await client.post("/v1/tutor/sessions", json=body())).text)
    assert question(opened) == FORMULA["question"]
    (review,) = review_requests(verify)
    assert not review.tools  # 式子程序已经算了，审核不用再调计算工具（少一次模型往返）
    prompt = str(review.messages[-1].content)
    assert "程序验算" in prompt and "= 16" in prompt


async def test_review_of_a_question_the_program_cannot_compute_keeps_the_tools(settings):
    app, _, verify = gateway(
        settings,
        [proposal(question=MICRO)],  # 提问里没有式子：程序算不了，审核照旧自己调工具
        reviews=[{"approved": True, "reason": "正确"}],
    )
    async with client_for(app) as client:
        await client.post("/v1/tutor/sessions", json=body())
    (review,) = review_requests(verify)
    assert {tool["function"]["name"] for tool in review.tools} == {"calc", "solve"}
    assert "程序验算" not in str(review.messages[-1].content)


async def test_new_question_that_asks_the_original_final_answer_is_not_reviewed(settings):
    # 原题最终答案是 160：小问题的答案也是 160，学生答对它就拿到了原题的答案
    same = copy.deepcopy(FORMULA)
    same["question"] = "先算个小的：$16 \\times 10$ 等于多少元？"
    same["answer"]["value"] = "160"
    app, _, verify = gateway(
        settings,
        [proposal(question=same)],
        reviews=[{"approved": True, "reason": "不该走到这里"}],
        generated=True,
    )
    async with client_for(app) as client:
        opened = parse_sse(
            (await client.post("/v1/tutor/sessions", json=body("40", problem=SHIRT))).text
        )
    assert question(opened) != same["question"]
    state = app.state.container.tutor.sessions.get("s1").engine.teaching
    assert state.generated == 0 and state.decisions[-1]["source"] == "fallback"
    assert "original final answer" in state.decisions[-1]["reason"]
    assert not review_requests(verify)


async def test_restart_preserves_new_question_and_hint_budget_without_model(settings):
    app, model, _ = gateway(
        settings,
        [proposal(question=MICRO)],
        reviews=[{"approved": True, "reason": "正确"}],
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
    assert len(model.requests) == 1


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
        monkeypatch.setattr("aigateway.tutor.decide.MAX_DECISIONS", 1)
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


async def test_decision_message_is_delivered_once_then_the_verified_question(settings):
    from aigateway.protocol.tutor import TurnCompleted

    app, model, _ = gateway(settings, [proposal("s3")])
    service = app.state.container.tutor
    token = client_label.set("dev")
    try:
        async with aclosing(service.start(StartSessionRequest.model_validate(body()))) as events:
            seen = [event async for event in events]
        assert len(model.requests) == 1  # one decision; the message is not generated a second time
        skills = {e.activity.skill for e in seen if e.event == "status" and e.activity}
        assert "tutor.decide" in skills and "tutor.explain" not in skills
        end = next(e for e in seen if isinstance(e, TurnCompleted))
        assert end.awaiting.choices and end.outcome is None
        shown = [e.block for e in seen if e.event == "block_completed"]
        assert [b.markdown for b in shown if b.type == "text"] == ["先检查你刚才用到的关系。"]
        questions = [b.markdown for b in shown if b.type == "question"]
        assert len(questions) == 1 and "八折" in questions[0]
        assert [b.type for b in shown].index("text") < [b.type for b in shown].index("question")
        calls = len(model.requests)
        replay = [
            event async for event in service.start(StartSessionRequest.model_validate(body()))
        ]
        assert len(model.requests) == calls
        assert len([e for e in replay if e.event == "block_completed"]) == len(shown)
    finally:
        client_label.reset(token)


async def test_stop_while_the_decision_runs_rolls_back_without_committing_student_progress(
    settings, monkeypatch
):
    app, model, _ = gateway(settings, [proposal("s3")])
    began, exited = asyncio.Event(), asyncio.Event()

    async def stream(request):
        began.set()
        try:
            await asyncio.Event().wait()
            yield  # never produces anything
        finally:
            exited.set()

    async def collect(events):
        return [event async for event in events]

    monkeypatch.setattr(model, "stream", stream)
    service = app.state.container.tutor
    token = client_label.set("dev")
    try:
        async with aclosing(service.start(StartSessionRequest.model_validate(body()))) as events:
            running = asyncio.create_task(collect(events))
            await asyncio.wait_for(began.wait(), 2)
            await service.cancel("s1")
            seen = await asyncio.wait_for(running, 2)
        assert exited.is_set()
        assert not any(e.event in ("turn_completed", "block_completed") for e in seen)
        session = service.sessions.get("s1")
        assert not session.engine.completed and not session.engine.teaching.decisions
        assert session.input_count == 0 and not session.conversation
    finally:
        client_label.reset(token)


@pytest.mark.parametrize(
    "method,message,resource,helped",
    [
        ("explain", "先检查你刚才用到的关系。", "s3", 1),  # 说明句真的送达
        ("explain", "最终答案是120元。", "s3", 0),  # 唯一的句子因泄漏答案被删，没有说明送达
        ("diagnose", "先检查你刚才用到的关系。", "s3", 0),  # 只有 explain 才可能计帮助
        ("prerequisite", "", "s3", 0),  # 没有换到别的问题
        ("prerequisite", "", "s1", 1),  # 确实换到了前置问题
    ],
)
async def test_help_is_counted_from_what_was_delivered_not_from_the_method_label(
    settings, method, message, resource, helped
):
    second = proposal(resource, method=method, evidence=("answer:1",))
    second["message"] = message
    app, _, _ = gateway(settings, [proposal("s3"), second])  # 先落到 s3，才分得出"换没换问题"
    async with client_for(app) as client:
        await client.post("/v1/tutor/sessions", json=body())
        await turn(client, "s1", {"type": "choice", "key": "b"})
    engine = app.state.container.tutor.sessions.get("s1").engine
    assert engine.step.id == resource and engine.export_state()["hints_used"] == helped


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


async def test_input_after_the_session_ended_gets_a_closing_reply_not_an_error(settings):
    # 没有备课模型：学生回一句就收尾（不记为答对）；之后再发来的输入不能让这一轮报错，也不能把会话改回未完成
    app, _, _ = gateway(settings, [])
    async with client_for(app) as client:
        await client.post("/v1/tutor/sessions", json=body("40", problem=SHIRT))
        first = await turn(client, "s1", {"type": "text", "text": "好的"})
        late = await turn(client, "s1", {"type": "text", "text": "还有吗"})
    assert completed(first)["phase"] == "completed"
    assert completed(first)["outcome"]["solved"] is False
    ended = completed(late)
    assert ended["phase"] == "completed" and ended.get("outcome") is None
    assert "讲完" in blocks(late)[0]["markdown"]
    assert not any(name == "error" for name, _ in late)


# ---- 守卫只拦原题的最终答案；学生说出结论由 Agent 判断、答题模块核对（2026-10-16）

ZERO = {
    "phase": "strategy",
    "question": "先试一个特殊的数：当 $x=0$ 时，$|x|$ 等于多少？",
    "answer": {"kind": "number", "value": "0"},
    "hints": ["0 到原点的距离是多少？", "距离是 0。"],
    "on_correct": "对，0 的绝对值是 0。",
}


async def test_a_new_question_may_state_its_own_answer_as_a_given(settings):
    # 真实会话里，“当 a=0 时，|a|=？”被当成泄漏答案（0 出现在问题里）拦下，Agent 的这一步退回了固定回复
    app, _, verify = gateway(
        settings, [proposal(question=ZERO)], reviews=[{"approved": True, "reason": "正确"}]
    )
    async with client_for(app) as client:
        opened = parse_sse((await client.post("/v1/tutor/sessions", json=body())).text)
    assert question(opened) == ZERO["question"]
    state = app.state.container.tutor.sessions.get("s1").engine.teaching
    assert state.generated == 1 and state.decisions[-1]["source"] == "model"
    assert len(review_requests(verify)) == 1  # 有没有替学生答出本问，由独立审核判


async def test_a_new_question_may_use_another_steps_answer_but_never_the_final_answer(settings):
    # 别的步骤的答案（s2 的 96）是 Agent 自己的教学安排；原题最终答案（120）仍然拦
    uses_96 = copy.deepcopy(MICRO)
    uses_96["question"] = "进价 80 元，加价 $20\\%$ 是 96 元，这个 96 元是售价吗？"
    app, _, _ = gateway(
        settings, [proposal(question=uses_96)], reviews=[{"approved": True, "reason": "正确"}]
    )
    async with client_for(app) as client:
        opened = parse_sse((await client.post("/v1/tutor/sessions", json=body())).text)
    assert question(opened) == uses_96["question"]


def claim_gateway(settings, *, message="把你的结论到答题区提交，由系统核对。"):
    verify = proposal("s4", method="verify", evidence=("answer:1",))
    verify["message"] = message
    # 学生在 s2（求 96）上没算，直接说“标价是 120”：判题只能说“这句话没回答当前这一问”
    judged = {"verdict": "off_topic", "confidence": 0.9, "feedback": "这句话还没回答当前这一问。"}
    return gateway(settings, [proposal("s2"), verify], judgments=[judged])


CLAIM = {"type": "text", "text": "所以最后的标价是 120 元"}


async def test_a_student_stating_the_final_answer_is_sent_to_the_answer_module(settings):
    app, model, _ = claim_gateway(settings)
    async with client_for(app) as client:
        await client.post("/v1/tutor/sessions", json=body())
        claimed = await turn(client, "s1", CLAIM)
        engine = app.state.container.tutor.sessions.get("s1").engine
        # 说出结论不等于完成：Agent 把原题最终答案那一问摆出来，由程序核对
        done = completed(claimed)
        assert done["phase"] == "answer" and done["awaiting"]["kind"] == "number"
        assert done.get("outcome") is None and not engine.completed
        shown = " ".join(b.get("markdown", "") for b in blocks(claimed))
        assert "答题区提交" in shown
        assert "还没回答当前这一问" not in shown  # 判题技能的话不再顶替 Agent 的安排
        trigger = str(model.requests[1].messages)
        assert "所以最后的标价是 120 元" in trigger and "off_topic" in trigger
        # 学生在答题模块里交出去，才由程序核对、完成
        submitted = await turn(client, "s1", {"type": "number", "value": "120"})
    assert completed(submitted)["phase"] == "variant"
    assert engine.export_state()["main_solved"]


async def test_a_wrong_claim_goes_through_the_same_module_and_does_not_complete(settings):
    app, _, _ = claim_gateway(settings)
    async with client_for(app) as client:
        await client.post("/v1/tutor/sessions", json=body())
        await turn(client, "s1", {"type": "text", "text": "所以最后的标价是 100 元"})
        wrong = completed(await turn(client, "s1", {"type": "number", "value": "100"}))
    assert wrong["phase"] == "answer" and wrong.get("outcome") is None
    engine = app.state.container.tutor.sessions.get("s1").engine
    assert not engine.completed and engine.export_state()["wrong_attempts"] == 2  # 入口一次 + 这次
