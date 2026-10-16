"""自适应收尾：原题讲完之后，AI 写收尾的话、判断还要不要做变式、给错因建议；
是否真的跳过、错因能不能给、话能不能下发，都由程序规则决定，失败就用备课备好的收尾。"""

import copy
from types import SimpleNamespace

import pytest

from aigateway.harness.models import ModelRouter, ScriptedReply
from aigateway.main import create_app
from aigateway.tutor.wrapup import SKIP_NOTICE, _skip_reason

from .helpers import blocks, client_for, completed, parse_sse
from .test_tutor_api import PLAN, SHIRT, turn
from .test_tutor_teaching import body, gateway, proposal

FINAL = {"type": "number", "value": "120"}
WRONG = {"type": "number", "value": "100"}
CLOSING = "你一开始把八折算到了进价上，后来改成先求售价再倒推标价，思路就顺了。下次遇到打折，先问折扣是对谁打的。"


def wrap(**overrides):
    return {
        "message": CLOSING,
        "variant": "offer",
        "error_cause": "method",
        "reason": "入口答案 64 是把八折用在进价上",
        **overrides,
    }


def wrap_requests(light):
    return [r for r in light.requests if "为这次讲题收尾" in str(r.messages[0].content)]


async def start(settings, wrapups, *, wrong_answers=0, entry=True):
    """打开会话直接问原题最终答案（入口作答 64 已算一次答错；entry=False 没有入口作答，一路做对），
    再按需要先答错几次。"""
    app, light, _ = gateway(
        settings,
        [proposal("s4", method="verify", evidence=("practice-entry",) if entry else ())],
        wrapups=wrapups,
    )
    client_cm = client_for(app)
    client = await client_cm.__aenter__()
    start_body = body()
    if not entry:
        start_body["context"].pop("initialAttempt")
    await client.post("/v1/tutor/sessions", json=start_body)
    for _ in range(wrong_answers):
        await turn(client, "s1", WRONG)
    return app, light, client, client_cm


def engine_of(app):
    return app.state.container.tutor.sessions.get("s1").engine


def types(events):
    return [b["type"] for b in blocks(events)]


def position(events, *, text=None, kind=None):
    """第一个（文字等于 text 的）/（类型是 kind 的）块在这一轮里的位置。"""
    return next(
        i
        for i, b in enumerate(blocks(events))
        if (text is None or b.get("markdown") == text) and (kind is None or b["type"] == kind)
    )


async def test_closing_note_comes_before_the_method_card_and_the_variant_goes_on(settings):
    app, light, client, cm = await start(settings, [wrap()])
    try:
        events = await turn(client, "s1", FINAL)
    finally:
        await cm.__aexit__(None, None, None)
    kinds = types(events)
    note = next(b for b in blocks(events) if b.get("markdown") == CLOSING)
    assert note["type"] == "text"
    # 备课原有的卡片里也有文字块：按收尾那句话本身定位
    assert position(events, text=CLOSING) < position(events, kind="summary")
    assert kinds.index("summary") < kinds.index("variant")
    assert completed(events)["phase"] == "variant" and completed(events).get("outcome") is None
    prompt = str(wrap_requests(light)[0].messages[-1].content)
    assert "答错 1 次" in prompt and "标价是 120 元" in prompt  # 真实的作答记录和最终答案
    assert "把八折用在了进价上" in prompt  # 入口答案 64 命中的常见错误
    record = engine_of(app).teaching.wrapup
    assert record["source"] == "model" and record["variant"] == "offer"


async def test_error_cause_is_kept_until_the_session_really_ends(settings):
    _, _, client, cm = await start(settings, [wrap(error_cause="concept")])
    try:
        await turn(client, "s1", FINAL)
        done = completed(await turn(client, "s1", {"type": "command", "command": "skip_variant"}))
    finally:
        await cm.__aexit__(None, None, None)
    assert done["outcome"]["solved"] and done["outcome"]["suggestedErrorCause"] == "concept"


async def test_a_clean_run_gets_no_error_cause_even_if_the_model_gives_one(settings):
    app, _, client, cm = await start(settings, [wrap(error_cause="careless")], entry=False)
    try:
        await turn(client, "s1", FINAL)
        done = completed(await turn(client, "s1", {"type": "command", "command": "skip_variant"}))
    finally:
        await cm.__aexit__(None, None, None)
    assert done["outcome"]["wrongAttempts"] == 0
    assert done["outcome"].get("suggestedErrorCause") is None
    assert engine_of(app).teaching.wrapup["error_cause"] is None


async def test_skip_is_ignored_unless_the_student_really_struggled(settings):
    app, _, client, cm = await start(settings, [wrap(variant="skip")], wrong_answers=1)
    try:
        events = await turn(client, "s1", FINAL)
    finally:
        await cm.__aexit__(None, None, None)
    assert "variant" in types(events) and completed(events)["phase"] == "variant"
    assert completed(events).get("outcome") is None
    record = engine_of(app).teaching.wrapup
    assert record["variant"] == "offer" and record["proposed_variant"] == "skip"


async def test_heavy_struggle_lets_the_agent_end_for_today_like_the_skip_button(settings):
    app, _, client, cm = await start(settings, [wrap(variant="skip")], wrong_answers=2)
    try:
        events = await turn(client, "s1", FINAL)
    finally:
        await cm.__aexit__(None, None, None)
    kinds = types(events)
    assert "variant" not in kinds and "summary" in kinds
    assert position(events, text=CLOSING) < position(events, kind="summary")  # 在方法卡之前
    assert position(events, kind="summary") < position(events, text=SKIP_NOTICE)
    assert any(b.get("markdown") == SKIP_NOTICE for b in blocks(events))
    done = completed(events)
    assert done["phase"] == "completed" and done["outcome"]["solved"]
    # 和学生点「跳过」一样：变式随结果交给客户端存进错题本，不记客观证据
    assert done["outcome"]["variantOutcome"]["problem"]["id"] == "demo-discount-variant"
    assert done["outcome"]["variantOutcome"].get("correct") is None
    assert done["outcome"]["suggestedErrorCause"] == "method"
    assert engine_of(app).completed


async def test_without_a_variant_the_error_cause_goes_into_the_outcome(settings):
    plan = copy.deepcopy(PLAN)
    plan.pop("variant")
    app, _, _ = gateway(
        settings,
        [proposal("p1"), proposal("p2", method="verify", evidence=("answer:1",))],
        generated=True,
        wrapups=[wrap(error_cause="calculation")],
        plan=plan,
    )
    async with client_for(app) as client:
        await client.post("/v1/tutor/sessions", json=body("40", problem=SHIRT))
        await turn(client, "s1", {"type": "choice", "key": "a"})
        events = await turn(client, "s1", {"type": "number", "value": "160"})
    done = completed(events)
    assert done["phase"] == "completed" and done["outcome"]["suggestedErrorCause"] == "calculation"
    assert CLOSING in [b.get("markdown") for b in blocks(events)]


@pytest.mark.parametrize(
    "message",
    [
        "你已经掌握了折扣问题。下次先找基准。",  # 替学习记录宣布掌握
        "这道题我已经帮你记进错题本了。下次先找基准。",  # 替错题本宣布
        "下次先找基准，你觉得是进价还是标价呢？",  # 提问
        "同类题的标价是 200 元。下次先找基准。",  # 透露后面变式的答案
    ],
)
async def test_closing_note_drops_questions_claims_and_the_variants_answer(settings, message):
    app, _, client, cm = await start(settings, [wrap(message=message)])
    try:
        events = await turn(client, "s1", FINAL)
    finally:
        await cm.__aexit__(None, None, None)
    texts = [b["markdown"] for b in blocks(events) if b["type"] == "text"]
    shown = "".join(texts)
    for forbidden in ("掌握", "错题本", "呢？", "200"):
        assert forbidden not in shown
    assert engine_of(app).teaching.wrapup["rejected_message"] == message


async def test_a_question_takes_the_sentences_that_depend_on_it_with_it(settings):
    """“先问自己一句：……吗？不同就先通分。”只删问句，后半句就悬空了：从第一个提问起都不要。"""
    message = "你一开始把八折算到了进价上，后来改过来了。下次先问自己一句：折扣是对谁打的？对标价打的，就用标价乘。"
    app, _, client, cm = await start(settings, [wrap(message=message)])
    try:
        events = await turn(client, "s1", FINAL)
    finally:
        await cm.__aexit__(None, None, None)
    texts = [b["markdown"] for b in blocks(events) if b["type"] == "text"]
    assert "你一开始把八折算到了进价上，后来改过来了。" in texts
    assert not any("对标价打的" in text or "先问自己" in text for text in texts)
    assert engine_of(app).teaching.wrapup["message"] == "你一开始把八折算到了进价上，后来改过来了。"


@pytest.mark.parametrize(
    "reply",
    [
        ScriptedReply(fail=RuntimeError("boom")),
        "not json",
        '{"message": 3}',
    ],
)
async def test_any_failure_keeps_the_prepared_tail(settings, reply):
    app, _, client, cm = await start(settings, [reply])
    try:
        events = await turn(client, "s1", FINAL)
    finally:
        await cm.__aexit__(None, None, None)
    assert [name for name, _ in events if name == "error"] == []
    kinds = types(events)
    assert "summary" in kinds and "variant" in kinds
    assert CLOSING not in [b.get("markdown") for b in blocks(events)]
    assert completed(events)["phase"] == "variant"
    assert engine_of(app).teaching.wrapup["source"] == "fallback"
    assert engine_of(app).teaching.error_cause is None


def test_no_wrapup_for_an_unverified_lesson_or_a_second_time():
    def agent(*, uncertain=False, can_solve=True, wrapup=None, model=True):
        script = SimpleNamespace(uncertain=uncertain, can_solve=can_solve)
        engine = SimpleNamespace(script=script, teaching=SimpleNamespace(wrapup=wrapup))
        harness = SimpleNamespace(available=lambda tier: model)
        return SimpleNamespace(engine=engine, deps=SimpleNamespace(harness=harness))

    assert _skip_reason(agent()) is None
    assert _skip_reason(agent(uncertain=True)) == "lesson_unverified"
    assert _skip_reason(agent(can_solve=False)) == "lesson_unverified"
    assert _skip_reason(agent(wrapup={"source": "model"})) == "already_done"
    assert _skip_reason(agent(model=False)) == "model_unavailable"


async def test_scripted_policy_keeps_the_prepared_tail(settings):
    from .test_tutor_api import start_body

    app, light, _ = gateway(settings, [], wrapups=[wrap()])
    async with client_for(app) as client:
        await client.post("/v1/tutor/sessions", json=start_body())  # 没有 teachingPolicyVersion
        for payload in (
            {"type": "choice", "key": "b"},
            {"type": "number", "value": "96"},
            {"type": "choice", "key": "a"},
            FINAL,
        ):
            events = await turn(client, "s1", payload)
    assert not wrap_requests(light)
    assert "summary" in types(events) and CLOSING not in [b.get("markdown") for b in blocks(events)]


async def test_replay_does_not_call_the_model_again_and_a_restart_keeps_the_decision(settings):
    _, light, client, cm = await start(settings, [wrap(error_cause="concept")])
    try:
        payload = {"input": FINAL, "eventId": "final"}
        one = await client.post("/v1/tutor/sessions/s1/turns", json=payload)
        two = await client.post("/v1/tutor/sessions/s1/turns", json=payload)
    finally:
        await cm.__aexit__(None, None, None)
    assert blocks(parse_sse(one.text)) == blocks(parse_sse(two.text))
    assert len(wrap_requests(light)) == 1
    # 网关重启后没有模型也能把会话结束：错因建议随检查点保存下来
    restarted = create_app(settings, router=ModelRouter({}))
    async with client_for(restarted) as client:
        done = completed(await turn(client, "s1", {"type": "command", "command": "skip_variant"}))
    assert done["outcome"]["suggestedErrorCause"] == "concept"
    assert (
        restarted.state.container.tutor.sessions.get("s1").engine.teaching.wrapup["message"]
        == CLOSING
    )
