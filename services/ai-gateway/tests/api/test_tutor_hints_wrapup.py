"""现写提示（tutor.hint）与自适应收尾（tutor.wrapup）：规则归账本，模型只写文字和建议，没过检查就用备课写好的。"""

from dataclasses import replace

from aigateway.harness.models import ScriptedReply
from aigateway.ops.context import client_label
from aigateway.tutor.wrapup import SKIP_NOTICE

from ..tutor_kit import ABS, ABS_PLAN, HINT_KEY, SHIRT, WRAPUP_KEY, body, decision, gateway, plan
from .helpers import blocks, client_for, completed, parse_sse


async def start(client, payload):
    return parse_sse((await client.post("/v1/tutor/sessions", json=payload)).text)


async def send(client, payload):
    return parse_sse(
        (await client.post("/v1/tutor/sessions/s1/turns", json={"input": payload})).text
    )


def agent_of(app):
    token = client_label.set("dev")
    try:
        return app.state.container.tutor.session("s1")
    finally:
        client_label.reset(token)


def hint_calls(model):
    return [r for r in model.requests if HINT_KEY in r.messages[0].content]


# ---------------------------------------------------------------- 提示


async def test_first_hint_without_any_attempt_is_the_prepared_one_and_costs_no_wait(settings):
    app, model, _ = gateway(settings, plans=[plan()], solve="160", decide=[decision("p1")])
    async with client_for(app) as client:
        await start(client, body(problem=SHIRT))
        hint = await send(client, {"type": "hint_request", "level": 1})
    assert blocks(hint)[0] == {**blocks(hint)[0], "type": "hint", "level": 1}
    assert blocks(hint)[0]["markdown"] == "想想“八折”的意思"
    assert not hint_calls(model)
    assert agent_of(app).hints[-1] == {
        "resource_id": "p1",
        "level": 1,
        "source": "written",
        "reason": "no_attempts",
        "text": "想想“八折”的意思",
    }


async def test_after_an_attempt_the_hint_is_written_for_this_student(settings):
    app, model, _ = gateway(
        settings,
        plans=[plan()],
        solve="160",
        decide=[decision("p1"), decision("p1")],
        hints=["你选的是便宜的那部分，想想卖出去的是标价的哪一部分。"],
    )
    async with client_for(app) as client:
        await start(client, body(problem=SHIRT))
        await send(client, {"type": "choice", "key": "b"})
        hint = await send(client, {"type": "hint_request", "level": 1})
    assert "卖出去的是标价的哪一部分" in blocks(hint)[0]["markdown"]
    sent = str(hint_calls(model)[0].messages[1].content)
    assert "输入：b" in sent and "命中的常见错误：便宜了 20%" in sent
    record = agent_of(app).hints[-1]
    assert record["source"] == "model" and record["written"] == "想想“八折”的意思"


async def test_written_hints_that_leak_or_invent_numbers_fall_back(settings):
    app, _, _ = gateway(
        settings,
        plans=[plan()],
        solve="160",
        decide=[decision("final", move="verify"), decision("final"), decision("final")],
        hints=["标价其实是 160 元。", "先算 128 除以 4 等于 32。"],
    )
    async with client_for(app) as client:
        await start(client, body(problem=SHIRT, strictness="lenient"))
        await send(client, {"type": "number", "value": "102.4"})
        first = await send(client, {"type": "hint_request", "level": 1})
        second = await send(client, {"type": "hint_request", "level": 2})
    assert "160" not in blocks(first)[0]["markdown"]
    assert blocks(first)[0]["markdown"] == "售价和标价是什么关系？"
    assert blocks(second)[0]["markdown"] == "列出方程 $0.8x=128$"
    reasons = [(r["source"], r["reason"]) for r in agent_of(app).hints]
    assert reasons == [("fallback", "leak_or_blocked"), ("fallback", "new_numbers")]
    assert agent_of(app).hints[0]["rejected"] == "标价其实是 160 元。"


async def test_l4_and_model_failures_use_the_prepared_hint(settings):
    app, _, _ = gateway(
        settings,
        plans=[plan()],
        solve="160",
        decide=[decision("final", move="verify"), decision("final"), decision("final")],
        hints=[ScriptedReply(fail=RuntimeError("boom"))],
    )
    async with client_for(app) as client:
        await start(client, body(problem=SHIRT, strictness="lenient"))
        await send(client, {"type": "number", "value": "102.4"})
        await send(client, {"type": "hint_request", "level": 1})
        for _ in range(3):
            last = await send(client, {"type": "hint_request", "level": 4})
    assert blocks(last)[0]["level"] == 4 and blocks(last)[0]["markdown"] == "标价是 160 元"
    sources = [(r["level"], r["source"], r["reason"]) for r in agent_of(app).hints]
    assert sources[0][1] == "fallback" and sources[0][2].startswith("error")
    assert sources[-1] == (4, "written", "level")


# ---------------------------------------------------------------- 收尾


async def finish_first(
    settings, *, wrong: int = 0, wrapup: dict, data=None, problem=SHIRT, diagnosis=None
):
    app, model, _ = gateway(
        settings,
        plans=[data or plan()],
        solve="160" if problem is SHIRT else "b",
        decide=[decision("final", move="verify")]
        + [decision("final", diagnosis=diagnosis)] * wrong,
        wrapups=[wrapup],
    )
    async with client_for(app) as client:
        await start(client, body(problem=problem))
        for _ in range(wrong):
            await send(client, {"type": "number", "value": "102.4"})
        solved = await send(client, {"type": "number", "value": "160"})
    return app, model, solved


async def test_the_closing_words_come_before_the_method_card_and_say_no_more(settings):
    app, _, solved = await finish_first(
        settings,
        wrong=1,
        wrapup={
            "message": "你一开始把八折用在了售价上，后来想清楚了 128 是谁的八折。下次先问自己：这个价是谁打的折？你已掌握了这类题。",
            "variant": "offer",
            "error_cause": "method",
            "reason": "答错一次",
        },
    )
    shown = blocks(solved)
    assert [b["type"] for b in shown] == ["verdict", "text", "summary", "variant", "question"]
    assert shown[1]["markdown"] == "你一开始把八折用在了售价上，后来想清楚了 128 是谁的八折。"
    record = agent_of(app).wrapup
    assert record["source"] == "model" and record["error_cause"] == "method"
    assert record["rejected_message"].endswith("你已掌握了这类题。")


async def test_skipping_the_variant_needs_real_struggle(settings):
    app, _, offered = await finish_first(
        settings.model_copy(update={"data_dir": settings.data_dir / "first"}),
        wrong=1,
        wrapup={"message": "", "variant": "skip", "error_cause": "method"},
    )
    assert completed(offered)["phase"] == "variant"
    assert agent_of(app).wrapup["proposed_variant"] == "skip"
    app, _, skipped = await finish_first(
        settings, wrong=3, wrapup={"message": "", "variant": "skip", "error_cause": "method"}
    )
    assert completed(skipped)["phase"] == "completed"
    assert "今天先到这里" in blocks(skipped)[-1]["markdown"]
    outcome = completed(skipped)["outcome"]
    assert outcome.get("variantCorrect") is None and outcome["variantOutcome"]["problem"]
    assert outcome["suggestedErrorCause"] == "method"


async def test_no_error_cause_when_the_student_never_struggled(settings):
    app, _, solved = await finish_first(
        settings, wrapup={"message": "思路很清楚。", "variant": "offer", "error_cause": "careless"}
    )
    assert agent_of(app).wrapup["error_cause"] is None
    assert completed(solved)["phase"] == "variant"


async def test_the_closing_words_the_student_saw_go_into_the_outcome(settings):
    """收尾的话随结果下发（recap），进错题本：就是检查过后学生在方法卡前面看到的那一句。"""
    _, _, solved = await finish_first(
        settings,
        wrong=3,
        wrapup={
            "message": "你一开始把八折用在了售价上，后来想清楚了 128 是谁的八折。下次先问自己：这个价是谁打的折？",
            "variant": "skip",
            "error_cause": "method",
        },
    )
    shown = blocks(solved)
    outcome = completed(solved)["outcome"]
    assert outcome["recap"] == "你一开始把八折用在了售价上，后来想清楚了 128 是谁的八折。"
    # 方法卡前面第一段老师的话就是它；后面那句"今天先到这里"是程序写的固定话（2026-11-05 起也是
    # 老师的话、不是卡片），不进结果
    texts = [b["markdown"] for b in shown if b["type"] == "text"]
    assert texts == [outcome["recap"], SKIP_NOTICE]
    assert "recap" not in outcome["variantOutcome"]  # 这段话说的是原题


async def test_no_recap_when_the_closing_falls_back(settings):
    """收尾降级时方法卡是备课写好的，没有这段话，结果里也不带。"""
    app, _, solved = await finish_first(
        settings,
        data=plan(variant=None),
        wrapup=ScriptedReply(fail=RuntimeError("boom")),
    )
    assert agent_of(app).wrapup["source"] == "fallback"
    outcome = completed(solved)["outcome"]
    assert outcome["solved"] is True and "recap" not in outcome


async def test_no_recap_when_nothing_is_left_after_the_check(settings):
    """收尾的话整句被检查拿掉（只剩提问）时，结果里不带空串。对话里对勾标在作答上，补的是备课写好的那句
    （老师的话，2026-11-05 起不再是反馈卡片）——它不是收尾的话，也不进结果。"""
    _, _, solved = await finish_first(
        settings,
        data=plan(variant=None),
        wrapup={"message": "下次先问自己：这个价是谁打的折？", "variant": "offer"},
    )
    shown = blocks(solved)
    assert [b["type"] for b in shown] == ["verdict", "text", "summary"]
    assert "下次先问自己" not in shown[1]["markdown"]
    assert "recap" not in completed(solved)["outcome"]


async def test_the_confirmed_misconception_lands_on_one_rule_of_this_chapter(settings, monkeypatch):
    from dataclasses import replace

    from aigateway.tutor import agent as agent_module

    original = agent_module.plan_to_script

    def reviewed(plan, problem, **options):
        script = original(plan, problem, **options)
        # 测试专用审定目标；只验证确认之后的细则选择，不证明该数值错答的语义唯一性。
        return replace(
            script,
            steps=[replace(s, diagnosis_targets=("m1",)) if s.final else s for s in script.steps],
        )

    monkeypatch.setattr(agent_module, "plan_to_script", reviewed)
    app, model, solved = await finish_first(
        settings,
        wrong=3,
        diagnosis={"misconception": "m1", "status": "confirmed", "support_ids": ["answer:1"]},
        wrapup={
            "message": "你后来想清楚了 128 是谁的八折。",
            "variant": "skip",
            "error_cause": "method",
            "focus_skill": "m7a-linear-eq-app.sales-profit",
        },
    )
    outcome = completed(solved)["outcome"]
    assert outcome["focusSkill"] == "m7a-linear-eq-app.sales-profit"
    assert agent_of(app).wrapup["focus_skill"] == "m7a-linear-eq-app.sales-profit"
    # 候选只有本题知识点下的细则，且都带常见错误
    calls = [r for r in model.requests if WRAPUP_KEY in r.messages[0].content]
    sent = str(calls[0].messages[1].content)
    assert "m7a-linear-eq-app.sales-profit" in sent
    assert "利润率与折扣混淆" in sent
    assert "m8b-pythagorean" not in sent


async def test_a_rule_outside_the_candidates_is_dropped(settings):
    app, _, solved = await finish_first(
        settings,
        wrong=3,
        wrapup={
            "message": "",
            "variant": "skip",
            "error_cause": "method",
            "focus_skill": "m8b-pythagorean.pythagorean-app",
        },
    )
    assert completed(solved)["outcome"].get("focusSkill") is None
    record = agent_of(app).wrapup
    assert record["focus_skill"] is None
    assert record["proposed_focus"] == "m8b-pythagorean.pythagorean-app"


async def test_no_focus_rule_when_the_student_never_struggled(settings):
    app, _, _ = await finish_first(
        settings,
        wrapup={
            "message": "思路很清楚。",
            "variant": "offer",
            "focus_skill": "m7a-linear-eq-app.sales-profit",
        },
    )
    assert agent_of(app).wrapup["focus_skill"] is None


async def test_an_uncertain_lesson_cannot_solve_or_wrap_up(settings):
    # 题库里没有的题（题库题以标准答案为准，不会因为独立求解对不上就“没把握”）
    own = {**ABS, "id": "prb_own", "stem": "（自编练习）四个数里，哪个数离原点最近？（　　）"}
    app, model, _ = gateway(
        settings, plans=[ABS_PLAN], solve="a", decide=[decision("final", move="verify")]
    )
    async with client_for(app) as client:
        opening = await start(client, body(problem=own))
        assert any(
            "答案还不能确认" in b["markdown"] for b in blocks(opening) if b["type"] == "text"
        )
        solved = await send(client, {"type": "choice", "key": "b"})
    assert not any(WRAPUP_KEY in r.messages[0].content for r in model.requests)
    # 原题答案不可信：不标对错，如实说一句（老师的话）
    assert all(b["type"] not in ("verdict", "feedback") for b in blocks(solved))
    assert "答案还不能确认" in blocks(solved)[0]["markdown"]
    assert "outcome" not in completed(solved)
    assert not agent_of(app).ledger.solved
    agent = agent_of(app)
    assert agent.script.uncertain and agent.outcome().evidence_eligible is False
    assert replace(agent.script, uncertain=False).uncertain is False
