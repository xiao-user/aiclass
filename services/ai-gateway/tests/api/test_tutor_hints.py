"""自适应提示：AI 现写 L1～L3 的文字，解锁、级别、记账仍是引擎的；任何一步不通过就给备课时写好的那一条。"""

import pytest

from aigateway.education.guards import AnswerLeakGuard, GuardContext, ProtectedAnswer, numbers_in
from aigateway.harness.models import ModelRouter, ScriptedReply
from aigateway.main import create_app
from aigateway.protocol.base import TutorPhase
from aigateway.protocol.problem import Problem
from aigateway.protocol.tutor import AwaitingInput
from aigateway.tutor.answers import NumberAnswer
from aigateway.tutor.hints import unknown_numbers, visible_text
from aigateway.tutor.script import ScriptStep

from .helpers import blocks, client_for, completed, parse_sse
from .test_tutor_api import start_body, turn
from .test_tutor_teaching import body, gateway, proposal

HINT = {"type": "hint_request", "level": 1}
# demo-discount 的 s2：学生入口作答 64 命中常见错误"把八折用在了进价上"；备课提示阶梯的第 1 级
WRITTEN_L1 = "售价 = 进价 + 利润。"
ADAPTED = (
    "你用 $80 \\times 0.8$ 是把八折算到进价上了；这一步先不管折扣，想想售价和进价、利润是什么关系。"
)


def hint_blocks(events):
    return [b for b in blocks(events) if b["type"] == "hint"]


def hint_requests(light):
    return [r for r in light.requests if "点了「给我提示」" in str(r.messages[0].content)]


async def open_and_hint(settings, *, hints, answer="64", payload=HINT, strictness="standard"):
    app, light, _ = gateway(settings, [proposal("s2")], hints=hints)
    start = body(answer)
    start["context"]["hintStrictness"] = strictness
    async with client_for(app) as client:
        await client.post("/v1/tutor/sessions", json=start)
        events = await turn(client, "s1", payload)
    return app, light, events


def records(app):
    return app.state.container.tutor.sessions.get("s1").engine.teaching.hints


async def test_hint_is_written_for_the_students_attempt(settings):
    app, light, events = await open_and_hint(settings, hints=[ADAPTED])
    (shown,) = hint_blocks(events)
    assert shown["level"] == 1 and shown["markdown"] == ADAPTED
    prompt = str(hint_requests(light)[0].messages[-1].content)
    assert (
        "整道题的作答）64" in prompt and "命中的常见错误" in prompt
    )  # 学生的作答和它命中的常见错误
    assert WRITTEN_L1 in prompt  # 备课的提示阶梯是正确思路的依据
    # 解锁与记账仍是引擎的：用了一级提示，下一级要先尝试
    assert completed(events)["hint"]["usedLevel"] == 1
    engine = app.state.container.tutor.sessions.get("s1").engine
    assert engine.export_state()["hints_used"] == 1 and engine.export_state()["max_hint_level"] == 1
    assert [(r["level"], r["source"], r["text"]) for r in records(app)] == [(1, "model", ADAPTED)]
    assert records(app)[0]["written"] == WRITTEN_L1  # 并排复核用：备课原本写的那一条


async def test_the_students_own_answer_on_this_step_replaces_the_entry_attempt(settings):
    own = "16 元只是利润，还不是售价；想想售价和进价、利润之间的关系。"
    app, light, _ = gateway(settings, [proposal("s2")], hints=[own], judgments=[])
    start = body("76.8")  # 入口作答 76.8
    async with client_for(app) as client:
        await client.post("/v1/tutor/sessions", json=start)
        await turn(client, "s1", {"type": "number", "value": "16"})  # 在 s2 上答 16：利润，不是售价
        events = await turn(client, "s1", HINT)
    assert hint_blocks(events)[0]["markdown"] == own
    prompt = str(hint_requests(light)[0].messages[-1].content)
    assert "输入：16；判定：incorrect；命中的常见错误：16 元是利润" in prompt
    assert "76.8" not in prompt  # 这一步已经有自己的作答，入口那次整题作答不再混进来


@pytest.mark.parametrize(
    ("text", "reason"),
    [
        ("先算 $80 \\times 1.2$，所以这一步的售价是 96 元。", "leak_or_blocked"),  # 这一步的答案
        ("别忘了最后标价是 120 元。", "leak_or_blocked"),  # 原题最终答案
        (
            "先算 $80 \\times 1.5$ 看看，再想想售价和进价的关系。",
            "new_numbers",
        ),  # 备课资料里没有的数
        pytest.param("你好" * 200, "error: SkillError", id="too-long"),  # 超过长度上限：输出不合格
    ],
)
async def test_hint_that_fails_a_check_falls_back_to_the_written_one(settings, text, reason):
    app, _, events = await open_and_hint(settings, hints=[text])
    (shown,) = hint_blocks(events)
    assert shown["markdown"] == WRITTEN_L1
    assert completed(events)["hint"]["usedLevel"] == 1  # 照常记一次帮助
    assert [(r["source"], r["reason"]) for r in records(app)] == [("fallback", reason)]
    # 没通过检查的现写文字只留在记录里供复核，学生看到的和记录的"text"都是写好的那条
    assert records(app)[0]["text"] == WRITTEN_L1
    assert records(app)[0].get("rejected") == (None if reason.startswith("error") else text)


async def test_model_failure_is_invisible_to_the_student(settings):
    app, _, events = await open_and_hint(settings, hints=[ScriptedReply(fail=RuntimeError("boom"))])
    assert [name for name, _ in events if name == "error"] == []
    assert hint_blocks(events)[0]["markdown"] == WRITTEN_L1
    assert records(app)[0]["source"] == "fallback"


async def test_answer_request_gets_the_adapted_hint_too(settings):
    text = {"type": "text", "text": "直接告诉我答案吧"}
    _, _, events = await open_and_hint(settings, hints=[ADAPTED], payload=text)
    assert "不会直接告诉你答案" in str(blocks(events)[0])
    assert hint_blocks(events)[0]["markdown"] == ADAPTED


async def test_no_attempt_yet_means_no_model_call(settings):
    # 没有练习入口的作答，也还没作答：没有什么可贴合的，备课的提示立刻就能给
    app, light, _ = gateway(settings, [proposal("s2", evidence=())], hints=[ADAPTED])
    start = start_body()
    start["context"]["teachingPolicyVersion"] = 1
    async with client_for(app) as client:
        await client.post("/v1/tutor/sessions", json=start)
        events = await turn(client, "s1", HINT)
    assert hint_blocks(events)[0]["markdown"] == WRITTEN_L1
    assert not hint_requests(light)
    assert [(r["source"], r["reason"]) for r in records(app)] == [("written", "no_attempts")]


async def test_entry_attempt_is_not_used_for_a_question_generated_around_something_else(settings):
    from .test_tutor_teaching import MICRO

    app, light, _ = gateway(
        settings,
        [proposal(question=MICRO)],
        reviews=[{"approved": True, "reason": "正确"}],
        hints=[ADAPTED],
    )
    async with client_for(app) as client:
        await client.post("/v1/tutor/sessions", json=body())
        events = await turn(client, "s1", HINT)
    assert hint_blocks(events)[0]["markdown"] == MICRO["hints"][0]  # 备课（决策）时写好的
    assert not hint_requests(light)
    assert [(r["source"], r["reason"]) for r in records(app)] == [("written", "no_attempts")]


async def test_locked_hint_and_fourth_level_never_call_the_model(settings):
    app, light, events = await open_and_hint(
        settings, hints=[ADAPTED, "第二级", "第三级"], strictness="lenient"
    )
    async with client_for(app) as client:
        for _ in range(3):
            events = await turn(client, "s1", HINT)
    shown = hint_blocks(events)[0]
    assert shown["level"] == 4 and shown["markdown"].startswith("售价 $= 80 \\times (1 + 20\\%)")
    assert len(hint_requests(light)) == 3  # L1～L3 各一次，L4 是备课写好的那一条
    assert [r["source"] for r in records(app)] == ["model", "model", "model", "written"]
    assert records(app)[-1]["reason"] == "level"
    # 到顶之后不再给提示，也不调用模型
    async with client_for(app) as client:
        locked = await turn(client, "s1", HINT)
    assert not hint_blocks(locked) and len(hint_requests(light)) == 3


async def test_hint_locked_by_the_ladder_rules_never_calls_the_model(settings):
    app, light, _ = await open_and_hint(settings, hints=[ADAPTED])
    async with client_for(app) as client:
        locked = await turn(client, "s1", HINT)  # 标准严格度：看完 L1 要先尝试一次
    assert not hint_blocks(locked) and not completed(locked)["hint"]["available"]
    assert len(hint_requests(light)) == 1


async def test_replayed_event_returns_the_saved_hint_without_calling_again(settings):
    second = "第二级：先求出利润，再把它加到进价上。"
    app, light, _ = await open_and_hint(settings, hints=[ADAPTED, second], strictness="lenient")
    async with client_for(app) as client:
        payload = {"input": HINT, "eventId": "again"}
        one = parse_sse((await client.post("/v1/tutor/sessions/s1/turns", json=payload)).text)
        two = parse_sse((await client.post("/v1/tutor/sessions/s1/turns", json=payload)).text)
    assert hint_blocks(one)[0]["markdown"] == second
    assert blocks(one) == blocks(two)
    assert len(hint_requests(light)) == 2  # L1 和 L2 各一次；同一个 eventId 的重放不再调用


async def test_hint_text_survives_a_restart_without_a_model(settings):
    app, _, _ = await open_and_hint(settings, hints=[ADAPTED])
    restarted = create_app(settings, router=ModelRouter({}))
    async with client_for(restarted) as client:
        again = await turn(client, "s1", {"type": "hint_request", "level": 2})
    assert not hint_blocks(again) and not completed(again)["hint"]["available"]
    assert records(restarted) == records(app)  # 给过的提示随检查点保存下来


async def test_scripted_policy_keeps_the_written_hints(settings):
    app, light, _ = gateway(settings, [], hints=[ADAPTED])
    async with client_for(app) as client:
        await client.post("/v1/tutor/sessions", json=start_body())  # 没有 teachingPolicyVersion
        events = await turn(client, "s1", HINT)
    assert hint_blocks(events)[0]["level"] == 1
    assert not hint_requests(light)


def test_numbers_are_compared_in_a_normalised_form():
    assert numbers_in("$80 \\times 0.8$ 是 64.0，−3 和 １２") == {"80", "0.8", "64", "-3", "12"}


def test_a_subtraction_sign_is_not_a_negative_sign():
    allowed = {"2", "3", "4"}  # 题面 $y = x^2 - 4x + 3$
    assert not unknown_numbers("想想怎么把 $x^2-4x+3$ 配成 $(x-2)^2$", allowed)  # 运算符的减号
    # 真正的负数是新数：提示不能自己算出带符号的结果
    assert unknown_numbers("-4 的一半是 -2，所以 $(x-2)^2-4$", allowed) == {"-4", "-2"}
    assert unknown_numbers("先算 $x^2-4x+3$ 的一半是 $-1.5$", allowed) == {"-1.5"}
    assert unknown_numbers("得到 $5-3$", allowed) == {"5"}


def test_numbers_the_student_can_already_see_are_not_leaks():
    problem = Problem(id="p", stem="计算 1/3 + 1/6。")
    step = ScriptStep(
        id="p2",
        phase=TutorPhase.solve,
        ask=[
            {"type": "question", "markdown": "把 $\\frac{1}{3}$ 化成分母为 12 的分数，分子是多少？"}
        ],
        awaiting=AwaitingInput(kind="number"),
        accept=NumberAnswer(4),
    )
    protected = [ProtectedAnswer("step:p2", ("4",)), ProtectedAnswer("step:p3", ("6", "12"))]
    check = AnswerLeakGuard().check

    def guard(text, public):
        return check(text, GuardContext(protected=protected, public_text=public)).action

    sentence = "找一个能被 3 和 6 整除的数，再看看 12 行不行？"
    assert guard(sentence, problem.stem) == "rewrite"  # 只看题干：分数 1/6 里的 6 被当成答案
    assert (
        guard(sentence, visible_text(problem, step)) == "allow"
    )  # 提问里的 12 和分数里的 3、6 都是看得见的
    assert guard("所以这一步是 4。", visible_text(problem, step)) == "rewrite"  # 真正的答案照样拦
