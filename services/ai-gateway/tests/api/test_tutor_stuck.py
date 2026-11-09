"""卡住了怎么办（docs/product/features/tutor.md「卡住了怎么办」）：连续答错时停下来问他，不再一路退到更简单的题。

存档里的真实情形：一个学生 13 次提交答错 11 次、连续答错 9 次，Agent 做了 16 次决策，从头到尾没有出口。"""

from aigateway.harness.models import ModelRouter
from aigateway.main import create_app
from aigateway.tutor import stuck

from ..tutor_kit import ABS, ABS_PLAN, body, decision, gateway
from .helpers import blocks, client_for, completed
from .test_tutor_agent import agent_of, decide_requests, send, start

WRONG = {"type": "number", "value": "7"}  # ABS_PLAN 的 p2 答案是 5


async def stuck_student(client, wrong: int) -> list:
    """开讲，然后在 p2 上连续答错 wrong 次；返回最后一轮的事件。"""
    await start(client, body(problem=ABS))
    events: list = []
    for _ in range(wrong):
        events = await send(client, WRONG)
    return events


def gateway_for(settings, decisions):
    return gateway(settings, plans=[ABS_PLAN], solve="b", decide=decisions)


# ---------------------------------------------------------------- 程序兜底：Agent 不判断也一定触发


async def test_five_wrong_answers_in_a_row_stop_the_lesson_to_ask_without_the_model(settings):
    # 开场 + 前 4 次答错各问一次 Agent；第 5 次答错，程序直接停下来问，不再调模型
    app, model, _ = gateway_for(settings, [decision("p2")] * 5)
    async with client_for(app) as client:
        events = await stuck_student(client, 5)
    assert len(decide_requests(model)) == 5
    shown = blocks(events)
    # p2 的答案键没核验：不标对错；程序兜底的询问只有固定的一句话和三选一
    assert [b["type"] for b in shown] == ["text", "question"]
    assert shown[0]["markdown"] == stuck.BACKSTOP_MESSAGE
    done = completed(events)
    assert done["awaiting"]["kind"] == "choice"
    assert [c["key"] for c in done["awaiting"]["choices"]] == ["retry", "explain", "stop"]
    ledger = agent_of(app).ledger
    assert (ledger.checkin, ledger.check_ins, ledger.wrong_at_check_in) == (True, 1, 5)
    assert agent_of(app).decisions[-1]["source"] == "program"


async def test_a_correct_answer_clears_the_streak_so_scattered_mistakes_never_trigger_it(settings):
    app, model, _ = gateway_for(settings, [decision("p2")] * 5 + [decision("p1")] * 5)
    async with client_for(app) as client:
        await stuck_student(client, 4)
        await send(client, {"type": "number", "value": "5"})
        for _ in range(4):
            events = await send(client, {"type": "choice", "key": "b"})  # p1 的答案是 a
    ledger = agent_of(app).ledger
    assert (ledger.wrong_attempts, ledger.consecutive_wrong) == (8, 4)
    assert not ledger.checkin and ledger.check_ins == 0
    assert completed(events)["awaiting"]["choices"][0]["key"] != "retry"
    assert len(decide_requests(model)) == 10


async def test_after_retry_the_next_check_in_needs_five_more_wrong_answers(settings):
    app, _, _ = gateway_for(
        settings,
        [decision("p2")] * 5 + [decision("p2", move="explain", message="先看一个小例子。")] * 5,
    )
    async with client_for(app) as client:
        await stuck_student(client, 5)
        await send(client, {"type": "choice", "key": "retry"})
        for _ in range(4):
            await send(client, WRONG)
        assert not agent_of(app).ledger.checkin  # 距上次询问只答错了 4 次
        again = await send(client, WRONG)
    assert [c["key"] for c in completed(again)["awaiting"]["choices"]] == [
        "retry",
        "explain",
        "stop",
    ]
    assert agent_of(app).ledger.check_ins == 2


# ---------------------------------------------------------------- Agent 自己选的询问


async def test_the_agent_can_stop_and_ask_after_two_wrong_answers_in_a_row(settings):
    app, _, _ = gateway_for(
        settings,
        [
            decision("p2"),
            decision("p2"),
            decision(move="check_in", message="这一步确实绕。你可以再试试，也可以先看讲解。"),
        ],
    )
    async with client_for(app) as client:
        events = await stuck_student(client, 2)
    shown = blocks(events)
    assert [b["type"] for b in shown] == ["text", "question"]
    assert shown[0]["markdown"] == "这一步确实绕。你可以再试试，也可以先看讲解。"
    assert completed(events)["awaiting"]["kind"] == "choice"
    ledger = agent_of(app).ledger
    assert (ledger.checkin, ledger.wrong_at_check_in) == (True, 2)
    assert ledger.current == "p2"  # 现在这一问没换，询问不是检查点


async def test_a_check_in_without_wrong_answers_is_sent_back_with_the_reason(settings):
    app, model, _ = gateway_for(settings, [decision(move="check_in"), decision("p2")])
    async with client_for(app) as client:
        events = await start(client, body(problem=ABS))
    assert len(decide_requests(model)) == 2
    assert stuck.TOO_SOON in str(decide_requests(model)[1].messages[1].content)
    assert [b["type"] for b in blocks(events)] == ["question"]  # 学生没看到被拒的提议
    assert not agent_of(app).ledger.checkin


async def test_a_check_in_with_no_message_still_says_a_kind_word(settings):
    app, _, _ = gateway_for(
        settings, [decision("p2"), decision("p2"), decision(move="check_in", message="")]
    )
    async with client_for(app) as client:
        events = await stuck_student(client, 2)
    assert blocks(events)[0]["markdown"] == stuck.BACKSTOP_MESSAGE  # 没核验的一问：前面没有对错标记


async def test_the_agent_sees_how_stuck_the_student_is(settings):
    app, model, _ = gateway_for(settings, [decision("p2")] * 4)
    async with client_for(app) as client:
        await stuck_student(client, 3)
    text = str(decide_requests(model)[-1].messages[1].content)
    assert (
        "帮助与卡点：连续答错 3 次；这道题累计答错 3 次，用过 0 次帮助；已经停下来问过他 0 次"
        in text
    )


async def test_after_a_check_in_the_agent_sees_wrong_answers_since_then(settings):
    """再次询问要“距上次询问又答错 ≥ 2”：这个数要写给 Agent，否则它照“连续答错 3 次起”去选、再被拒
    （2026-11-05 存档里 3 次 check-in without grounds）。"""
    app, model, _ = gateway_for(
        settings,
        [decision("p2")] * 5
        + [decision("p2", move="explain", message="先看一个别的例子：$|-3|=3$。"), decision("p2")],
    )
    async with client_for(app) as client:
        await stuck_student(client, 5)
        await send(client, {"type": "choice", "key": "retry"})
        await send(client, WRONG)
    request = decide_requests(model)[-1]
    assert "已经停下来问过他 1 次，距上次询问又答错 1 次" in str(request.messages[1].content)
    assert "距上次询问又答错”到 2 次及以上才能再选 check_in" in str(request.messages[0].content)


# ---------------------------------------------------------------- 三个选项各去哪


async def test_retry_goes_back_to_the_agent_who_must_help_instead_of_retreating(settings):
    app, model, _ = gateway_for(
        settings,
        [decision("p2")] * 5
        + [decision("p2", move="explain", message="先看一个别的例子：$|-3|=3$。")],
    )
    async with client_for(app) as client:
        await stuck_student(client, 5)
        events = await send(client, {"type": "choice", "key": "retry"})
    text = str(decide_requests(model)[-1].messages[1].content)
    assert "选了「我再试试」" in text and "别再退一步问更简单的题" in text
    assert [b["type"] for b in blocks(events)] == ["text", "question"]
    agent = agent_of(app)
    assert not agent.ledger.checkin and agent.conversation[-2].content == "我再试试"


async def test_explain_gives_the_full_solution_then_waits_for_his_own_answer(settings):
    app, model, _ = gateway_for(settings, [decision("p2")] * 5)
    async with client_for(app) as client:
        await stuck_student(client, 5)
        events = await send(client, {"type": "choice", "key": "explain"})
        solved = await send(client, {"type": "choice", "key": "b"})
    assert len(decide_requests(model)) == 5  # 看讲解不调模型
    shown = blocks(events)
    assert [b["type"] for b in shown] == ["text", "hint", "question"]
    assert shown[1]["level"] == 4 and shown[1]["markdown"] == ABS_PLAN["final_hints"][-1]
    done = completed(events)
    assert done["awaiting"]["kind"] == "choice" and done["hint"]["usedLevel"] == 4
    assert [c["key"] for c in done["awaiting"]["choices"]] == ["a", "b", "c", "d"]  # 回到原题的选项
    agent = agent_of(app)
    assert agent.ledger.solved  # 他自己选对了才算解出
    # 未核验参考的中性反馈没有提供解题帮助；完整讲解单独记一次。
    assert (agent.ledger.hints_used, agent.ledger.max_hint_level) == (1, 4)
    exposures = list(agent.help_history.blocks.values())
    assert len(exposures) == 1
    assert sum(e.hint_request for e in exposures) == 1
    # 一般反馈不会消耗显式提示阶梯；原题最终核对只被完整讲解解锁到 L4。
    assert agent.ledger.record("p2").hint_level == 0
    assert agent.ledger.record(agent.script.finals[0].id).hint_level == 4
    assert completed(solved)["phase"] in ("variant", "completed")


async def test_stop_after_unverified_attempts_records_activity_without_objective_evidence(settings):
    app, model, _ = gateway_for(settings, [decision("p2")] * 5)
    async with client_for(app) as client:
        await stuck_student(client, 5)
        events = await send(client, {"type": "choice", "key": "stop"})
    assert len(decide_requests(model)) == 5
    shown = blocks(events)
    assert [b["type"] for b in shown] == ["text", "text", "summary"]
    assert shown[0]["markdown"] == stuck.STOP_NOTE
    assert ABS_PLAN["final_answer"] in shown[1]["markdown"]  # 这时才下发答案
    done = completed(events)
    assert done["phase"] == "completed" and done["awaiting"]["kind"] == "none"
    outcome = done["outcome"]
    assert outcome["solved"] is False and outcome["evidenceEligible"] is False
    assert outcome["wrongAttempts"] == 0 and outcome["finalAnswer"] == ABS_PLAN["final_answer"]
    assert "variantOutcome" not in outcome
    assert "recap" not in outcome  # 没解出就没有收尾的话（这时的文字块是答案，不是点评）
    assert agent_of(app).ledger.completed
    assert agent_of(app).ledger.wrong_attempts == 5


# ---------------------------------------------------------------- 不选询问，直接做别的


async def test_typing_instead_of_choosing_counts_as_retry_and_is_handled_normally(settings):
    app, _, _ = gateway_for(settings, [decision("p2")] * 5 + [decision("p2")])
    async with client_for(app) as client:
        await stuck_student(client, 5)
        await send(client, {"type": "number", "value": "5"})
    ledger = agent_of(app).ledger
    assert not ledger.checkin and ledger.passed("p2")


async def test_asking_for_a_hint_at_the_check_in_gives_the_hint_for_the_real_step(settings):
    app, _, _ = gateway_for(settings, [decision("p2")] * 5)
    async with client_for(app) as client:
        await stuck_student(client, 5)
        events = await send(client, {"type": "hint_request", "level": 0})
    assert [b["type"] for b in blocks(events)] == ["hint"]
    ledger = agent_of(app).ledger
    assert not ledger.checkin and ledger.record("p2").hint_level == 1


async def test_the_check_in_survives_a_restart_of_the_gateway(settings):
    first, _, _ = gateway_for(settings, [decision("p2")] * 5)
    async with client_for(first) as client:
        await stuck_student(client, 5)
    restarted = create_app(settings, router=ModelRouter({}))
    async with client_for(restarted) as client:
        restored = await client.post("/v1/tutor/sessions/s1/restore", json={"problem": ABS})
        assert restored.status_code == 204
        events = await send(client, {"type": "choice", "key": "stop"})
    assert completed(events)["outcome"]["solved"] is False
