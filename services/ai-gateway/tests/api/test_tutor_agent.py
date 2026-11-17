"""带练 Agent 的一回合（tutor.decide）：诊断、读学生的话、选下一问、讲解；程序守底线，失败走降级路线。"""

import asyncio
import json
from contextlib import aclosing

from aigateway.harness.models import ModelRouter, ScriptedModel, ScriptedReply, Tier
from aigateway.main import create_app
from aigateway.ops.context import client_label
from aigateway.protocol.tutor import ChoiceInput
from aigateway.tutor import stuck

from ..tutor_kit import (
    ABS,
    ABS_PLAN,
    CHECK_KEY,
    DECIDE_KEY,
    PLAN_KEY,
    SHIRT,
    SHIRT_PLAN,
    SOLVE_KEY,
    WRAPUP_KEY,
    body,
    decision,
    gateway,
    plan,
)
from .helpers import blocks, client_for, completed, parse_sse

ENTRY_A = {"kind": "choice", "value": "a", "reportedCorrect": False}


async def start(client, payload):
    return parse_sse((await client.post("/v1/tutor/sessions", json=payload)).text)


async def send(client, payload, session_id="s1", event_id=None):
    response = await client.post(
        f"/v1/tutor/sessions/{session_id}/turns", json={"input": payload, "eventId": event_id}
    )
    return parse_sse(response.text)


def agent_of(app, session_id="s1"):
    token = client_label.set("dev")
    try:
        return app.state.container.tutor.session(session_id)
    finally:
        client_label.reset(token)


def prompt(model, index=0) -> str:
    return str(model.requests[index].messages[1].content)


def decide_requests(model):
    return [r for r in model.requests if DECIDE_KEY in r.messages[0].content]


# ---------------------------------------------------------------- 诊断从错答开始


async def test_the_entry_answer_reaches_the_agent_with_the_misconception_it_reveals(settings):
    app, model, _ = gateway(
        settings,
        plans=[ABS_PLAN],
        solve="b",
        decide=[
            decision(
                "p2",
                message="你选了 -5。先看看 -5 离原点有多远。",
                diagnosis={
                    "misconception": "m1",
                    "status": "suspected",
                    "support_ids": ["practice-entry"],
                },
            )
        ],
    )
    async with client_for(app) as client:
        events = await start(client, body(problem=ABS, attempt=ENTRY_A))
    text = prompt(model)
    # 练习里的作答由程序拿最终核对判定，命中的误解一起交给 Agent（不会因为最后一步的形式而“无法确认”）
    assert "程序判定：incorrect" in text and "命中误解 m1" in text
    assert "把“绝对值最小”当成“数最小”" in text
    assert "- p2 [solve，number] 问：$|-5|$ 等于多少？｜答案：5" in text  # 内部资料：检查点和答案
    assert blocks(events)[0]["markdown"] == "你选了 -5。先看看 -5 离原点有多远。"
    assert blocks(events)[1]["markdown"] == "$|-5|$ 等于多少？"
    assert completed(events)["awaiting"]["kind"] == "number"
    agent = agent_of(app)
    entry = agent.evidence[0]
    assert (entry.id, entry.verdict, entry.misconception) == ("practice-entry", "incorrect", "m1")
    assert agent.ledger.wrong_attempts == 1
    assert agent.diagnosis[-1]["misconception"] == "m1"


async def test_the_learning_snapshot_reaches_every_decision_not_the_preparation(settings):
    """学情只进带练 Agent 的每一轮决策；备课给所有学生共用。"""
    app, model, reasoning = gateway(
        settings, plans=[ABS_PLAN], solve="b", decide=[decision("p1", move="diagnose")]
    )
    snapshot = {
        "knowledgeStates": [
            {"knowledgePointId": "m7a-rational", "mastery": 0.16, "evidenceCount": 12}
        ],
        "weakKnowledgePointIds": ["m7a-rational"],
    }
    async with client_for(app) as client:
        await start(client, body(problem=ABS, attempt=ENTRY_A, **snapshot))
    decided = str(decide_requests(model)[0].messages[1].content)
    assert "m7a-rational: 掌握 16%" in decided
    planned = [str(r.messages[1].content) for r in reasoning.requests]
    assert planned and not any("掌握" in text for text in planned)


async def test_the_plan_and_every_decision_ask_why_not_only_how(settings):
    """知其然，也知其所以然（2026-11-15）：备课有问“凭什么”的检查点，每一轮决策确认他知道依据。"""
    app, model, reasoning = gateway(
        settings, plans=[ABS_PLAN], solve="b", decide=[decision("p1", move="diagnose")]
    )
    async with client_for(app) as client:
        await start(client, body(problem=ABS, attempt=ENTRY_A))
    planned = next(
        str(r.messages[0].content)
        for r in reasoning.requests
        if PLAN_KEY in str(r.messages[0].content)
    )
    assert "知其然，也知其所以然" in planned and "问它凭什么" in planned
    decided = str(decide_requests(model)[0].messages[0].content)
    assert "知其然，也知其所以然" in decided and "确认他知道凭什么" in decided


async def test_the_steps_of_one_skill_share_one_row_on_the_process_page(settings):
    """过程页的一行是一件事：备课的占位等待、模型调用、输出校验都用同一个 activity.id。

    客户端按 id 更新那一行；id 不统一时，讲解前的全屏过程页会把"准备这道题的讲解"
    排成两三行一模一样的话（学生看到的"两条提示"）。"""
    app, _, _ = gateway(settings, plans=[ABS_PLAN], solve="b")
    async with client_for(app) as client:
        events = await start(client, body(problem=ABS))
    steps = [data["activity"] for name, data in events if name == "status" and data.get("activity")]
    plan = [item for item in steps if item["skill"] == "tutor.plan"]
    assert {item["id"] for item in plan} == {"activity:tutor.plan"}
    assert {item["summary"] for item in plan} == {"准备这道题的讲解"}
    # 占位、模型调用和校验都发过：合并靠的是同一个 id，不是少发了活动
    assert {"prepare", "model", "validation"} <= {item["operation"] for item in plan}


def _verified_lesson():
    lesson = plan(ABS_PLAN)
    lesson["steps"][1].update(question="计算 2+3 的值。", on_correct="对，2+3=5。")
    return lesson


async def test_a_verified_answer_is_marked_then_the_agent_responds_in_its_own_words(settings):
    """2026-11-05：对话里只有老师一个声音。对错标在作答上（verdict 块），回应作答的是 Agent 的 ack，
    不再有程序写的反馈卡片；备课写好的反馈只是给 Agent 的素材。"""
    app, model, _ = gateway(
        settings,
        plans=[_verified_lesson()],
        solve="b",
        decide=[
            decision("p2"),
            # ack 里不带数字：这道题的答案是 $\frac{1}{2}$，原题答案的保护目前按 1、2 两个数拦
            # （分数答案的守卫问题，另行处理），带 2 的句子会被去掉、换成备课那句
            decision(
                "final",
                move="verify",
                ack="没错，加法就是把两部分合起来。",
                message="现在回到原题。",
            ),
        ],
    )
    async with client_for(app) as client:
        await start(client, body(problem=ABS, attempt=ENTRY_A))
        events = await send(client, {"type": "number", "value": "5"})
    shown = blocks(events)
    assert [b["type"] for b in shown] == ["verdict", "text", "text", "question"]
    assert shown[0]["verdict"] == "correct"
    assert shown[1]["markdown"] == "没错，加法就是把两部分合起来。"  # Agent 自己的话，不是备课那句
    assert shown[3]["markdown"] == "回到原题：选出正确的选项。"
    assert completed(events)["awaiting"]["choices"][0] == {"key": "a", "text": "-5"}
    # Agent 知道判定能断言，也拿到备课写好的反馈当素材
    text = prompt(model, 1)
    assert "答题模块判定：correct" in text and "判定能断言：是" in text
    assert "备课写好的反馈（参考）：对，2+3=5。" in text
    # 答对后的回应只是点出对在哪，不算帮助（不影响之后的独立完成）
    assert shown[1]["id"] not in agent_of(app).help_history.blocks


async def test_an_ack_is_guarded_sentence_by_sentence_like_the_explanation(settings):
    """ack 和讲解一样逐句过守卫：这一问没答对，它的答案仍受保护，说出答案的那句整句去掉，
    其余照常说；整段都去掉了，就改补备课写好的那句。"""
    app, _, _ = gateway(
        settings,
        plans=[_verified_lesson()],
        solve="b",
        decide=[
            decision("p2"),
            decision("p2", ack="先想想加法的意思。答案是 5。", message="再算一遍。"),
        ],
    )
    async with client_for(app) as client:
        await start(client, body(problem=ABS, attempt=ENTRY_A))
        events = await send(client, {"type": "number", "value": "6"})
    shown = blocks(events)
    assert shown[1]["markdown"] == "先想想加法的意思。"
    assert all("答案是 5" not in b.get("markdown", "") for b in shown)


async def test_an_ack_that_gives_away_the_answer_is_dropped_and_the_plans_words_said_instead(
    settings,
):
    """整段 ack 都在说答案：全部去掉，改补备课写好的那句。"""
    lesson = _verified_lesson()
    lesson["steps"][1]["mistakes"] = [
        {"answer": "6", "feedback": "加法是把两部分合在一起。", "misconception": "m1"}
    ]
    app, _, _ = gateway(
        settings,
        plans=[lesson],
        solve="b",
        decide=[
            decision("p2"),
            decision("p2", ack="不对，答案是 5。", message="再算一遍。"),
        ],
    )
    async with client_for(app) as client:
        await start(client, body(problem=ABS, attempt=ENTRY_A))
        events = await send(client, {"type": "number", "value": "6"})
    shown = blocks(events)
    assert shown[1]["markdown"] == "加法是把两部分合在一起。"
    assert all("答案是 5" not in b.get("markdown", "") for b in shown)


async def test_a_forced_check_in_still_says_the_plans_words_for_a_verified_wrong_answer(
    settings,
):
    """连续答错到上限，程序不调模型直接停下来问：这次作答没有 Agent 来回应，
    判定能断言就先补上备课写好的纠错，再说停下来的那句（和以前的纠错反馈一样）。"""
    lesson = _verified_lesson()
    lesson["steps"][1]["mistakes"] = [
        {"answer": "6", "feedback": "加法是把两部分合在一起。", "misconception": "m1"}
    ]
    app, model, _ = gateway(settings, plans=[lesson], solve="b", decide=[decision("p2")] * 5)
    async with client_for(app) as client:
        # 不带练习入口的作答：入口那次错答也算连续答错，会提前一次停下来问
        await start(client, body(problem=ABS))
        for _ in range(4):
            await send(client, {"type": "number", "value": "6"})
        fifth = await send(client, {"type": "number", "value": "6"})
    assert len(decide_requests(model)) == 5  # 开场 + 前 4 次；第 5 次答错不调模型
    shown = blocks(fifth)
    assert [b["type"] for b in shown] == ["verdict", "text", "text", "question"]
    assert shown[1]["markdown"] == "加法是把两部分合在一起。"
    assert shown[2]["markdown"] == stuck.BACKSTOP_MESSAGE


async def test_a_said_ack_is_not_repeated_when_the_decision_is_retried(settings):
    """ack 写完就发给学生（不等下一问定下来）：之后的决定没过底线，照样重新决定，
    重新决定时告诉 Agent 已经说过什么，不再说一遍，也不再补备课那句。"""
    app, model, _ = gateway(
        settings,
        plans=[_verified_lesson()],
        solve="b",
        decide=[
            decision("p2"),
            decision("nope", move="socratic", ack="没错，就是合起来。", message="不该出现"),
            decision("final", move="verify", ack="再说一遍也不该出现", message="现在回到原题。"),
        ],
    )
    async with client_for(app) as client:
        await start(client, body(problem=ABS, attempt=ENTRY_A))
        events = await send(client, {"type": "number", "value": "5"})
    shown = blocks(events)
    assert [b["type"] for b in shown] == ["verdict", "text", "text", "question"]
    assert [b["markdown"] for b in shown if b["type"] == "text"] == [
        "没错，就是合起来。",
        "现在回到原题。",
    ]
    retried = str(decide_requests(model)[-1].messages[1].content)
    assert "你刚才的决定没被采用" in retried
    assert "已经回应过作答：没错，就是合起来。（ack 写空字符串）" in retried
    assert agent_of(app).decisions[-2]["source"] == "rejected"


async def test_without_an_ack_the_plans_feedback_is_said_in_the_teachers_voice(settings):
    app, _, _ = gateway(
        settings,
        plans=[_verified_lesson()],
        solve="b",
        decide=[
            decision("p2"),
            decision("final", move="verify", message="现在回到原题。"),
        ],
    )
    async with client_for(app) as client:
        await start(client, body(problem=ABS, attempt=ENTRY_A))
        events = await send(client, {"type": "number", "value": "5"})
    shown = blocks(events)
    assert [b["type"] for b in shown] == ["verdict", "text", "text", "question"]
    assert shown[1]["markdown"] == "对，2+3=5。"  # 模型没写回应：补上备课写好的
    assert all(b["type"] != "feedback" for b in shown)


async def test_a_missing_ack_field_is_filled_in_before_the_next_question_is_set(settings):
    """模型整个漏写了 ack 字段（不是写空）：程序照样在摆出下一问之前补上备课写好的那句。
    纠错的话按帮助记账，要记在答错的这一问上——记到下一问头上，下一问答对也会被当成有帮助。"""
    lesson = _verified_lesson()
    lesson["steps"][1]["mistakes"] = [
        {"answer": "6", "feedback": "加法是把两部分合在一起。", "misconception": "m1"}
    ]
    no_ack = json.dumps(
        {
            "read": None,
            "diagnosis": None,
            "move": "verify",
            "resource_id": "final",
            "question": None,
            "message": "现在回到原题。",
            "reason": "依据作答",
        },
        ensure_ascii=False,
    )
    app, _, _ = gateway(settings, plans=[lesson], solve="b", decide=[decision("p2"), no_ack])
    async with client_for(app) as client:
        await start(client, body(problem=ABS, attempt=ENTRY_A))
        events = await send(client, {"type": "number", "value": "6"})
    shown = blocks(events)
    assert [b["type"] for b in shown] == ["verdict", "text", "text", "question"]
    assert shown[0]["verdict"] == "incorrect"
    assert shown[1]["markdown"] == "加法是把两部分合在一起。"
    assert agent_of(app).help_history.blocks[shown[1]["id"]].step_id == "p2"


async def test_an_unverified_answer_gives_the_agent_no_plan_feedback_to_assert_with(settings):
    """没核验的答案键可能是错的（11-05 抽检 115 个里 3 个错）：它的反馈不给 Agent，也不补发，
    免得 Agent 照着它断言对错；Agent 只知道判定不能断言。"""
    app, model, _ = gateway(
        settings, plans=[plan()], solve="160", decide=[decision("p1"), decision("p2")]
    )
    async with client_for(app) as client:
        await start(client, body(problem=SHIRT))
        events = await send(client, {"type": "choice", "key": "b"})  # 命中误解 m2 的错答
    decided = str(decide_requests(model)[-1].messages[1].content)
    assert "判定能断言：否" in decided and "备课写好的反馈" not in decided
    assert all(b["type"] not in ("verdict", "feedback") for b in blocks(events))
    assert all("便宜了 20%" not in b.get("markdown", "") for b in blocks(events))


async def test_only_the_answer_module_can_solve_the_original(settings):
    app, model, _ = gateway(
        settings,
        plans=[ABS_PLAN],
        solve="b",
        decide=[
            decision("final", move="verify"),
            # 学生在最终核对时打了一段话，没写出答案：核对模型说“对”、Agent 读成“对”，都不算解出
            decision(
                "final",
                move="verify",
                read={"kind": "answer", "verdict": "correct", "feedback": "对"},
                message="到下面的选项里点一下。",
            ),
        ],
        checks=[{"verdict": "correct", "confidence": 0.95, "feedback": "对"}],
        wrapups=[{"message": "", "variant": "offer"}],
    )
    async with client_for(app) as client:
        await start(client, body(problem=ABS))
        said = await send(client, {"type": "text", "text": "我知道是哪个了，绝对值最小的那个"})
        assert completed(said)["phase"] == "answer" and "outcome" not in completed(said)
        assert [b["type"] for b in blocks(said)] == ["text", "question"]  # 没有判定：不标对错
        decided = str(decide_requests(model)[-1].messages[1].content)
        assert "答题模块没能从这段话里确认他的答案" in decided
        assert "需要你读学生的话：否" in decided
        solved = await send(client, {"type": "choice", "key": "b"})
        assert completed(solved)["phase"] == "variant"
    agent = agent_of(app)
    final_evidence = [e for e in agent.evidence if e.resource_id == "final"]
    assert [e.verdict for e in final_evidence] == ["unsure", "correct"]
    assert agent.ledger.solved


async def test_a_typed_final_answer_is_checked_on_the_spot(settings):
    """最近一次真实会话：学生打了“1/2 的绝对值最小”，又被要求去答题区交一遍，就在这里放弃了。"""
    app, model, _ = gateway(
        settings,
        plans=[ABS_PLAN],
        solve="b",
        decide=[decision("final", move="verify")],
        checks=[{"verdict": "correct", "confidence": 0.9, "feedback": "说对了。"}],
        wrapups=[{"message": "", "variant": "offer"}],
    )
    async with client_for(app) as client:
        await start(client, body(problem=ABS))
        done = await send(client, {"type": "text", "text": "1/2 的绝对值最小"})
    assert completed(done)["phase"] == "variant"
    first = blocks(done)[0]
    assert first["type"] == "verdict" and first["verdict"] == "correct"
    assert len(decide_requests(model)) == 1  # 解出就收尾，这一轮不再问 Agent
    last = agent_of(app).evidence[-1]
    assert (last.resource_id, last.verdict, last.source) == ("final", "correct", "check")


async def test_a_typed_wrong_final_answer_is_marked_wrong_with_the_checkers_words(settings):
    app, model, _ = gateway(
        settings,
        plans=[ABS_PLAN],
        solve="b",
        decide=[decision("final", move="verify"), decision("p1", move="diagnose")],
        checks=[{"verdict": "incorrect", "confidence": 0.9, "feedback": "比的是绝对值的大小。"}],
    )
    async with client_for(app) as client:
        await start(client, body(problem=ABS))
        wrong = await send(client, {"type": "text", "text": "是 -5 吧，它最小"})
    shown = blocks(wrong)
    assert shown[0]["type"] == "verdict" and shown[0]["verdict"] == "incorrect"
    # Agent 没写回应：核对的那句话作为老师的话补上
    assert shown[1] == {"type": "text", "id": shown[1]["id"], "markdown": "比的是绝对值的大小。"}
    decided = str(decide_requests(model)[-1].messages[1].content)
    assert (
        "答题模块判定：incorrect" in decided
        and "备课写好的反馈（参考）：比的是绝对值的大小。" in decided
    )
    agent = agent_of(app)
    assert agent.ledger.wrong_attempts == 1 and not agent.ledger.solved


async def test_a_check_cannot_pass_a_part_whose_value_is_not_in_the_text(settings):
    """核对模型说“对”，但话里没有这一问的核验值：程序不认（模型不能替学生写出答案）。"""
    problem = {**SHIRT, "stem": "（1）这件衬衫的标价是多少元？（2）打折后便宜了多少元？"}
    app, _, _ = _two_part_gateway(
        settings,
        decide=[decision("final-1", move="verify"), decision("final-1", move="verify")],
        checks=[{"verdict": "correct", "confidence": 0.95, "feedback": "对"}],
    )
    async with client_for(app) as client:
        await start(client, body(problem=problem))
        said = await send(client, {"type": "text", "text": "标价我算出来了，和原价一样"})
    assert "outcome" not in completed(said)
    assert not agent_of(app).ledger.passed("final-1")


async def test_a_value_mentioned_in_passing_is_never_marked_wrong(settings):
    """在别的检查点上打的话里顺带提到原题的数：核对只认“对”，不给原题记一次错。"""
    app, model, _ = gateway(
        settings,
        plans=[plan()],
        solve="160",
        decide=[
            decision("p1"),
            decision(
                "p1",
                read={"kind": "question", "feedback": ""},
                message="先别急着算标价，我们先把八折弄清楚。",
            ),
        ],
        checks=[{"verdict": "incorrect", "confidence": 0.9, "feedback": "不对"}],
    )
    async with client_for(app) as client:
        await start(client, body(problem=SHIRT))
        said = await send(client, {"type": "text", "text": "标价是 160 元吗？我还不确定"})
    assert [b["type"] for b in blocks(said)] == ["text", "question"]
    agent = agent_of(app)
    assert agent.ledger.wrong_attempts == 0
    assert all(e.resource_id != "final" for e in agent.evidence)
    assert "需要你读学生的话：是" in str(decide_requests(model)[-1].messages[1].content)


def _two_part_gateway(settings, **kwargs):
    two = plan(
        answers=[{"kind": "number", "value": "160"}, {"kind": "number", "value": "32"}],
        final_answer="（1）160 元；（2）32 元",
        variant=None,
    )
    app, model, reasoning = gateway(
        settings, wrapups=[{"message": "", "variant": "offer"}], plans=[two], **kwargs
    )
    reasoning._queues[SOLVE_KEY] = [
        ScriptedReply(json.dumps({"final_answer": "x", "final_values": ["160", "32"]}))
    ]
    return app, model, reasoning


async def test_the_agent_reads_free_text_on_a_teaching_checkpoint(settings):
    app, model, _ = gateway(
        settings,
        plans=[plan()],
        solve="160",
        decide=[
            decision("p1"),
            decision(
                "p1",
                move="diagnose",
                read={"kind": "answer", "verdict": "incorrect", "misconception": "m2"},
                ack="八折不是便宜 80%。",
                # 可保留不同的解释假设，但模型阅读不能自行确认根因。
                diagnosis={
                    "misconception": "m1",
                    "status": "suspected",
                    "support_ids": ["answer:1"],
                },
                message="打八折是按标价的十分之八来卖。",
            ),
            decision(
                "p2",
                move="socratic",
                read={"kind": "question", "verdict": None, "feedback": ""},
                message="系数就是 $x$ 前面乘的那个数。",
            ),
        ],
    )
    async with client_for(app) as client:
        await start(client, body(problem=SHIRT))
        wrong = await send(client, {"type": "text", "text": "便宜了 80% 吧"})
        # Agent 读出的判定只记账、不标对错；回应是它的 ack
        assert [b["type"] for b in blocks(wrong)] == ["text", "text", "question"]
        assert blocks(wrong)[0]["markdown"] == "八折不是便宜 80%。"
        assert "需要你读学生的话：是" in prompt(model, 1)
        asked = await send(client, {"type": "text", "text": "系数是什么意思？"})
        assert [b["type"] for b in blocks(asked)] == ["text", "question"]  # 提问不算作答
    agent = agent_of(app)
    assert [(e.verdict, e.source, e.misconception) for e in agent.evidence] == [
        ("incorrect", "agent", "m2")
    ]
    assert agent.ledger.record("p1").attempts == 1 and agent.ledger.wrong_attempts == 1
    assert agent.diagnosis_text() is None
    assert agent.current_diagnosis()[0]["status"] == "suspected"
    assert "answer:1" in str(decide_requests(model)[1].messages[1].content)
    assert agent.error_cause() == "method"


async def test_correct_final_does_not_confirm_an_unreviewed_diagnosis(settings):
    app, _, _ = gateway(
        settings,
        plans=[ABS_PLAN],
        solve="b",
        decide=[
            decision(
                "p2",
                diagnosis={
                    "misconception": "m1",
                    "status": "suspected",
                    "support_ids": ["practice-entry"],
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
        ],
        wrapups=[{"message": "你把绝对值最小当成了数最小。", "variant": "offer"}],
    )
    async with client_for(app) as client:
        await start(client, body(problem=ABS, attempt=ENTRY_A))
        await send(client, {"type": "number", "value": "5"})
        solved = await send(client, {"type": "choice", "key": "b"})
        done = await send(client, {"type": "command", "command": "skip_variant"})
    shown = [b["type"] for b in blocks(solved)]
    assert shown[:2] == ["verdict", "text"] and "summary" in shown and "variant" in shown
    outcome = completed(done)["outcome"]
    # 确认没被接纳（内部仍是怀疑）；结果按练习入口选 a 的客观错答归因到 m1（2026-11-05）
    assert outcome["diagnosis"] == "把“绝对值最小”当成“数最小”"
    assert agent_of(app).diagnosis_admissions[-1]["reason"] == "reviewed_probe_required"
    assert all(n["status"] == "suspected" for n in agent_of(app).current_diagnosis())
    assert outcome["suggestedErrorCause"] == "concept"


# ---------------------------------------------------------------- 新问题与底线


MICRO = {
    "phase": "strategy",
    "question": "$1+2$ 等于多少？",
    "answer": {"kind": "number", "value": "3"},
    "hints": ["从 0 数到 3", "数单位长度"],
    "on_correct": "对，距离是 3。",
}


async def test_a_new_question_is_asked_before_the_final_check_and_counted(settings):
    app, _, _ = gateway(
        settings,
        plans=[ABS_PLAN],
        solve="b",
        decide=[decision(question=MICRO, move="prerequisite", message="先用一个正数试试距离。")],
    )
    async with client_for(app) as client:
        events = await start(client, body(problem=ABS, attempt=ENTRY_A))
    assert blocks(events)[-1]["markdown"] == MICRO["question"]
    agent = agent_of(app)
    assert [s.id for s in agent.script.steps] == ["p1", "p2", "adaptive-1", "final"]
    assert agent.generated == 1 and agent.ledger.current == "adaptive-1"
    assert completed(events)["progress"]["total"] == 3  # 现出的小问题不算进度
    assert agent.ledger.hints_used == 1  # 换到更小的问题：记一次 L1 帮助


async def test_new_questions_that_break_a_floor_fall_back(settings):
    gives_answer = {**MICRO, "answer": {"kind": "number", "value": "160"}}
    leaks_answer = {
        **MICRO,
        "question": "标价 160 元打八折是多少钱？",
        "answer": {"kind": "number", "value": "128"},
    }
    broken = {**MICRO, "answer": {"kind": "number", "value": "三"}}
    app, _, _ = gateway(
        settings,
        plans=[plan()],
        solve="160",
        # 每种都连着两次：第一次被拒后 Agent 重新决定一次，还是不行才走降级路线
        decide=[
            decision(question=gives_answer, message="不该出现"),
            decision(question=gives_answer, message="不该出现"),
            decision(question=leaks_answer, message="不该出现"),
            decision(question=leaks_answer, message="不该出现"),
            decision(question=broken, message="不该出现"),
            decision(question=broken, message="不该出现"),
        ],
    )
    async with client_for(app) as client:
        opening = await start(client, body(problem=SHIRT))
        first = await send(client, {"type": "command", "command": "rephrase"})
        second = await send(client, {"type": "command", "command": "dont_understand"})
    for events in (opening, first, second):
        assert not any("不该出现" in (b.get("markdown") or "") for b in blocks(events))
    agent = agent_of(app)
    assert [d["source"] for d in agent.decisions] == ["rejected", "fallback"] * 3
    reasons = [d["reason"] for d in agent.decisions]
    assert all("original final answer" in r for r in reasons[0:2])
    assert all("output guards" in r for r in reasons[2:4])
    assert all("invalid question" in r for r in reasons[4:6])
    assert agent.generated == 0 and [s.id for s in agent.script.steps] == ["p1", "p2", "final"]


DISGUISED = {
    # 真实模型现出过：“先算一算四个数的绝对值，最小的是哪个？”——答案就是原题答案，学生会把同一件事答两遍
    "phase": "solve",
    "question": "先算一算四个数的绝对值，最小的是哪个？",
    "answer": {
        "kind": "choice",
        "value": "b",
        "choices": [{"key": "a", "text": "5"}, {"key": "b", "text": "$\\frac{1}{2}$"}],
    },
    "hints": ["算绝对值", "比大小"],
    "on_correct": "对",
}


async def test_a_rejected_proposal_is_decided_again_with_the_reason(settings):
    """提议没过底线、学生还什么都没看到：告诉 Agent 哪里不行，让它重新决定一次，而不是换成固定路线
    （2026-10-17 真实评测里剩下的降级全是这种：想单独练卡住的那一步，却用了原题的数）。"""
    app, model, _ = gateway(
        settings,
        plans=[ABS_PLAN],
        solve="b",
        decide=[decision(question=DISGUISED, message="来"), decision("p1", message="先看绝对值。")],
    )
    async with client_for(app) as client:
        events = await start(client, body(problem=ABS, attempt=ENTRY_A))
    assert [b["markdown"] for b in blocks(events)] == [
        "先看绝对值。",
        ABS_PLAN["steps"][0]["question"],
    ]
    agent = agent_of(app)
    assert [d["source"] for d in agent.decisions] == ["rejected", "model"]
    assert agent.generated == 0
    again = str(decide_requests(model)[1].messages[1].content)
    assert "你刚才的决定没被采用：新问题的答案就是原题的最终答案" in again


async def test_a_proposal_rejected_twice_takes_the_fallback_route(settings):
    app, _, _ = gateway(
        settings,
        plans=[ABS_PLAN],
        solve="b",
        decide=[decision(question=DISGUISED, message="来")] * 2,
    )
    async with client_for(app) as client:
        events = await start(client, body(problem=ABS, attempt=ENTRY_A))
    assert all(b["markdown"] != DISGUISED["question"] for b in blocks(events))
    agent = agent_of(app)
    assert [d["source"] for d in agent.decisions] == ["rejected", "fallback"]
    assert agent.generated == 0 and "original final answer" in agent.decisions[-1]["reason"]


async def test_a_slow_rejected_proposal_is_not_decided_again(settings, monkeypatch):
    # 第一次决定已经花了很久（超过 RETRY_WITHIN_S）：不再让学生多等一次，直接走降级路线
    from aigateway.tutor import agent as tutor_agent

    monkeypatch.setattr(tutor_agent, "RETRY_WITHIN_S", -1.0)
    app, _, _ = gateway(
        settings,
        plans=[ABS_PLAN],
        solve="b",
        decide=[decision(question=DISGUISED), decision("p1")],
    )
    async with client_for(app) as client:
        await start(client, body(problem=ABS, attempt=ENTRY_A))
    assert [d["source"] for d in agent_of(app).decisions] == ["fallback"]


async def test_deciding_again_does_not_read_the_students_words_twice(settings):
    disguised = {
        "phase": "solve",
        "question": "那么标价是多少元？",
        "answer": {"kind": "number", "value": "160"},
        "hints": ["设标价为 x", "列方程"],
        "on_correct": "对",
    }
    read = {"kind": "answer", "verdict": "partial"}
    app, model, _ = gateway(
        settings,
        plans=[plan()],
        solve="160",
        decide=[
            decision("p1"),
            decision(question=disguised, read=read, ack="方向对了，还差一点。"),
            decision(
                "p2", read=read, ack="方向对了，还差一点。", message="先看 128 是谁打完折的价格。"
            ),
        ],
    )
    async with client_for(app) as client:
        await start(client, body(problem=SHIRT))
        said = await send(client, {"type": "text", "text": "打八折大概就是便宜一点吧"})
    shown = [b["markdown"] for b in blocks(said)]
    assert shown.count("方向对了，还差一点。") == 1 and "先看 128 是谁打完折的价格。" in shown
    agent = agent_of(app)
    assert [e.source for e in agent.evidence].count("agent") == 1
    assert agent.ledger.record("p1").attempts == 1
    again = str(decide_requests(model)[-1].messages[1].content)
    assert "需要你读学生的话：否" in again and "已经回应过作答：方向对了，还差一点。" in again


async def test_a_fallback_after_a_reading_follows_that_verdict(settings):
    """2026-10-17 真实评测：Agent 读出了“部分正确”，接着出的新问题没过底线；
    降级路线却说“还不能确认这一步”，和读出的判定自相矛盾。现在按读出的判定走：
    Agent 没写回应（ack），降级时补读出判定的那一句（重新决定那次也没写的话，带过去的还是它）。"""
    disguised = {
        "phase": "solve",
        "question": "那么标价是多少元？",
        "answer": {"kind": "number", "value": "160"},
        "hints": ["设标价为 x", "列方程"],
        "on_correct": "对",
    }
    app, _, _ = gateway(
        settings,
        plans=[plan()],
        solve="160",
        decide=[
            decision("p1"),
            decision(question=disguised, read={"kind": "answer", "verdict": "partial"}),
        ],
    )
    async with client_for(app) as client:
        await start(client, body(problem=SHIRT))
        said = await send(client, {"type": "text", "text": "打八折大概就是便宜一点吧"})
    shown = [b["markdown"] for b in blocks(said)]
    assert shown[0] == "还差一点，再补充完整。"
    assert all(b["type"] != "verdict" for b in blocks(said))  # Agent 读出的判定不标对错
    assert not any("还不能确认" in m for m in shown)
    agent = agent_of(app)
    assert agent.decisions[-1]["source"] == "fallback"
    assert agent.ledger.current == "p1" and agent.ledger.record("p1").attempts == 1
    assert agent.evidence[-1].source == "agent" and agent.evidence[-1].verdict == "partial"


async def test_the_explanation_drops_questions_and_unanswered_answers_sentence_by_sentence(
    settings,
):
    app, _, _ = gateway(
        settings,
        plans=[plan()],
        solve="160",
        decide=[
            decision(
                "p2",
                move="explain",
                message="打折是按标价打的。所以标价是 160 元。你觉得呢？售价比标价少。",
            )
        ],
    )
    async with client_for(app) as client:
        events = await start(client, body(problem=SHIRT))
    text = blocks(events)[0]
    assert text["type"] == "text" and text["markdown"] == "打折是按标价打的。售价比标价少。"
    deltas = "".join(
        d["delta"] for n, d in events if n == "block_delta" and d["blockId"] == text["id"]
    )
    assert "160" not in deltas and "？" not in deltas  # 流式下发的也一样
    assert agent_of(app).ledger.hints_used == 1  # explain 的讲解送达了：记一次帮助


async def test_choosing_both_or_neither_or_an_unknown_checkpoint_falls_back(settings):
    both = json.dumps(
        {"move": "diagnose", "resource_id": "p1", "question": MICRO, "message": "x", "reason": "r"},
        ensure_ascii=False,
    )
    app, _, _ = gateway(
        settings,
        plans=[plan()],
        solve="160",
        decide=[
            both,
            both,
            decision(None, message="什么也没选"),
            decision(None, message="什么也没选"),
            decision("p9"),
            decision("p9"),
            "这不是 JSON",  # 输出里根本没有决定：也让它重新写一次
            "这不是 JSON",
            decision("p1", move="lecture"),
            decision("p1", move="lecture"),
        ],
    )
    async with client_for(app) as client:
        await start(client, body(problem=SHIRT))
        for _ in range(4):
            events = await send(client, {"type": "command", "command": "rephrase"})
            assert completed(events)["awaiting"]["kind"] in ("choice", "number")
    agent = agent_of(app)
    assert [d["source"] for d in agent.decisions] == ["rejected", "fallback"] * 5


async def test_without_a_light_model_the_fallback_route_still_teaches(settings):
    app, _, _ = gateway(settings, plans=[plan()], solve="160", light=False)
    async with client_for(app) as client:
        opening = await start(client, body(problem=SHIRT))
        assert blocks(opening)[-1]["markdown"] == "打八折是按标价的多少来卖？"
        right = await send(client, {"type": "choice", "key": "a"})
        # 答案键没核验：不标对错，也没有固定的“和预想的答案一致”；直接问下一个没做过的检查点
        assert [b["type"] for b in blocks(right)] == ["question"]
        assert "系数" in blocks(right)[-1]["markdown"]
        said = await send(client, {"type": "text", "text": "我觉得是零点八"})
        assert "用选项、数字来回答" in blocks(said)[0]["markdown"]
        first = await send(client, {"type": "number", "value": "8"})
        assert [b["markdown"] for b in blocks(first)] == ["我们再一起看看这一步。"]
        wrong = await send(client, {"type": "number", "value": "0.2"})
        assert any("给我提示" in b["markdown"] for b in blocks(wrong) if b["type"] == "text")
        assert all(b["type"] not in ("verdict", "feedback") for b in blocks(wrong))
    assert agent_of(app).ledger.wrong_attempts == 2


async def test_decision_budget_caps_the_model_calls(settings, monkeypatch):
    from aigateway.tutor import agent as agent_module

    monkeypatch.setattr(agent_module, "MAX_DECISIONS", 1)
    app, model, _ = gateway(
        settings, plans=[plan()], solve="160", decide=[decision("p1"), decision("p2")]
    )
    async with client_for(app) as client:
        await start(client, body(problem=SHIRT))
        await send(client, {"type": "command", "command": "rephrase"})
    assert len(decide_requests(model)) == 1
    assert agent_of(app).decisions[-1]["source"] == "fallback"


async def test_commands_go_to_the_agent_but_the_variant_stays_independent(settings):
    app, model, _ = gateway(
        settings,
        plans=[plan()],
        solve="160",
        decide=[
            decision("final", move="verify"),
            decision("p1", move="explain", message="换个说法。"),
        ],
        wrapups=[{"message": "", "variant": "offer"}],
    )
    async with client_for(app) as client:
        await start(client, body(problem=SHIRT))
        explained = await send(client, {"type": "command", "command": "dont_understand"})
        assert (
            "我不懂这一步" in prompt(model, 1) and blocks(explained)[0]["markdown"] == "换个说法。"
        )
        await send(client, {"type": "command", "command": "i_solved_it"})
        await send(client, {"type": "number", "value": "160"})
        in_variant = await send(client, {"type": "command", "command": "rephrase"})
        assert "独立完成" in blocks(in_variant)[0]["markdown"]
    assert len(decide_requests(model)) == 2


async def test_a_generated_choice_variant_reaches_the_client_with_its_options_once(settings):
    # 同类题的选项只有 options 这一个来源：题目卡的选项列表和答题模块的选项是同一份，题干里不带选项
    # （真机上出现过题干内嵌一遍、列表又一遍：docs/tech/agent-harness.md「选项只写一次」）
    variant = {
        "answer": {"kind": "choice", "value": "b"},
        "options": ["$120$ 元", "$135$ 元"],
        "stem": "一双鞋原价 150 元，打九折后的售价是（　　）",
        "question": "选出这双鞋的售价",
        "solution_steps": ["九折就是乘以 0.9", "$150 \\times 0.9 = 135$"],
    }
    shown = [("a", "$120$ 元"), ("b", "$135$ 元")]
    app, _, _ = gateway(
        settings,
        plans=[plan(variant=variant)],
        solve="160",
        decide=[decision("final", move="verify")],
        wrapups=[{"message": "", "variant": "offer"}],
    )
    async with client_for(app) as client:
        await start(client, body(problem=SHIRT))
        solved = await send(client, {"type": "number", "value": "160"})
        card = next(b for b in blocks(solved) if b["type"] == "variant")
        assert "A." not in card["problem"]["stem"] and "120" not in card["problem"]["stem"]
        assert [(o["key"], o["text"]) for o in card["problem"]["options"]] == shown
        awaiting = completed(solved)["awaiting"]
        assert awaiting["kind"] == "choice"
        assert [(c["key"], c["text"]) for c in awaiting["choices"]] == shown
        done = await send(client, {"type": "choice", "key": "b"})
    variant_outcome = completed(done)["outcome"]["variantOutcome"]
    assert "correct" not in variant_outcome and not variant_outcome["evidenceEligible"]


async def test_multi_part_finals_must_all_be_answered(settings):
    problem = {**SHIRT, "stem": "（1）这件衬衫的标价是多少元？（2）打折后便宜了多少元？"}
    app, _, _ = _two_part_gateway(
        settings,
        decide=[decision("final-2", move="verify"), decision("final-1", move="verify")],
    )
    async with client_for(app) as client:
        opening = await start(client, body(problem=problem))
        assert "第（2）问" in blocks(opening)[-1]["markdown"]
        part = await send(client, {"type": "number", "value": "32"})
        assert "outcome" not in completed(part)
        assert "第（1）问" in blocks(part)[-1]["markdown"]
        done = await send(client, {"type": "number", "value": "160"})
    assert completed(done)["outcome"]["solved"] is True


async def test_one_typed_message_can_answer_every_part(settings):
    """评测里学生把两问写在一句话里，以前被要求逐问再去答题区交：现在一句话核对完所有小问。"""
    problem = {**SHIRT, "stem": "（1）这件衬衫的标价是多少元？（2）打折后便宜了多少元？"}
    right = {"verdict": "correct", "confidence": 0.9, "feedback": "对"}
    app, model, _ = _two_part_gateway(
        settings, decide=[decision("final-1", move="verify")], checks=[right, right]
    )
    async with client_for(app) as client:
        await start(client, body(problem=problem))
        done = await send(client, {"type": "text", "text": "（1）标价是160元；（2）便宜了32元。"})
    assert completed(done)["outcome"]["solved"] is True
    assert len(decide_requests(model)) == 1
    checked = {e.resource_id: (e.verdict, e.source) for e in agent_of(app).evidence}
    assert checked == {"final-1": ("correct", "check"), "final-2": ("correct", "check")}


async def test_a_typed_answer_to_one_part_moves_on_to_the_other(settings):
    problem = {**SHIRT, "stem": "（1）这件衬衫的标价是多少元？（2）打折后便宜了多少元？"}
    right = {"verdict": "correct", "confidence": 0.9, "feedback": "对"}
    app, model, _ = _two_part_gateway(
        settings,
        decide=[decision("final-1", move="verify"), decision("final-2", move="verify")],
        checks=[right, right],
    )
    async with client_for(app) as client:
        await start(client, body(problem=problem))
        part = await send(client, {"type": "text", "text": "（1）标价是160元。"})
        assert "outcome" not in completed(part)
        assert "第（2）问" in blocks(part)[-1]["markdown"]
        # 第二问没出现在第一句话里：只核对了一问（一次核对调用）
        assert len([r for r in model.requests if CHECK_KEY in str(r.messages[0].content)]) == 1
        done = await send(client, {"type": "text", "text": "便宜了 32 元"})
    assert completed(done)["outcome"]["solved"] is True


# ---------------------------------------------------------------- 流式与中断


class Gate:
    """在模型写完 message 之后停住，直到放行：看学生是不是在模型写完之前就看到了话和这一问。"""

    def __init__(self, reply: str, split: str):
        self.name = "test:light"
        head, tail = reply.split(split, 1)
        self.parts = [head + split, tail]
        self.release = asyncio.Event()
        self.requests = []

    async def stream(self, request):
        from aigateway.harness.models import TextDelta, Usage

        self.requests.append(request)
        yield TextDelta(self.parts[0])
        await self.release.wait()
        yield TextDelta(self.parts[1])
        yield Usage(prompt_tokens=1, completion_tokens=1)


async def test_the_student_sees_the_words_and_the_question_before_the_model_finishes(settings):
    reply = decision("p1", message="先想想八折的意思。", reason="依据入口作答，先确认折扣概念")
    gate = Gate(reply, '"reason"')
    reasoning = ScriptedModel(
        {
            PLAN_KEY: [json.dumps(SHIRT_PLAN, ensure_ascii=False)],
            SOLVE_KEY: [json.dumps({"final_answer": "x", "final_value": "160"})],
        }
    )
    app = create_app(
        settings, router=ModelRouter({Tier.light: [gate], Tier.reasoning: [reasoning]})
    )
    service = app.state.container.tutor
    from aigateway.protocol.tutor import StartSessionRequest

    token = client_label.set("dev")
    try:
        seen = []
        async with aclosing(
            service.start(StartSessionRequest.model_validate(body(problem=SHIRT)))
        ) as stream:
            async for event in stream:
                seen.append(event.event)
                if event.event == "block_completed" and event.block.type == "question":
                    assert not gate.release.is_set()  # 模型还没写完 reason，这一问已经摆出来了
                    gate.release.set()
        assert seen[-1] == "turn_completed"
        assert service.session("s1").decisions[-1]["reason"] == "依据入口作答，先确认折扣概念"
    finally:
        client_label.reset(token)


async def test_a_decision_that_never_becomes_ready_times_out_into_the_fallback(
    settings, monkeypatch
):
    from aigateway.tutor import turn as turn_module

    monkeypatch.setattr(turn_module, "DECISION_TIMEOUT_S", 0.05)
    gate = Gate(decision("p1"), '"move"')
    reasoning = ScriptedModel(
        {
            PLAN_KEY: [json.dumps(SHIRT_PLAN, ensure_ascii=False)],
            SOLVE_KEY: [json.dumps({"final_answer": "x", "final_value": "160"})],
        }
    )
    app = create_app(
        settings, router=ModelRouter({Tier.light: [gate], Tier.reasoning: [reasoning]})
    )
    async with client_for(app) as client:
        events = await start(client, body(problem=SHIRT))
    assert completed(events)["awaiting"]["kind"] == "choice"
    assert agent_of(app).decisions[-1]["source"] == "fallback"
    assert "timed out" in agent_of(app).decisions[-1]["reason"]


async def test_stopping_mid_reply_rolls_the_turn_back(settings):
    app, _, _ = gateway(
        settings,
        plans=[ABS_PLAN],
        solve="b",
        decide=[decision("p2"), decision("final", move="verify")],
    )
    async with client_for(app) as client:
        await start(client, body(problem=ABS))
    service = app.state.container.tutor
    token = client_label.set("dev")
    try:
        before = service.session("s1").snapshot()
        async with aclosing(service.send("s1", ChoiceInput(key="a"), "x")) as stream:
            async for event in stream:
                if event.event == "block_completed":
                    await service.cancel("s1")
        after = service.session("s1").snapshot()
        assert (
            after["evidence"] == before["evidence"]
            and after["ledger"]["steps"] == before["ledger"]["steps"]
        )
    finally:
        client_label.reset(token)


async def test_wrapup_failure_still_closes_the_lesson_with_the_prepared_card(settings):
    app, model, _ = gateway(
        settings, plans=[plan()], solve="160", decide=[decision("final", move="verify")]
    )
    async with client_for(app) as client:
        await start(client, body(problem=SHIRT))
        solved = await send(client, {"type": "number", "value": "160"})
    # 对勾 + 收尾的话写不出来时用备课那句（老师的话）+ 方法卡 + 变式
    assert [b["type"] for b in blocks(solved)] == [
        "verdict",
        "text",
        "summary",
        "variant",
        "question",
    ]
    assert agent_of(app).wrapup["source"] == "fallback"
    assert any(WRAPUP_KEY in r.messages[0].content for r in model.requests)


async def test_circle_focus_is_a_question_in_the_same_session_not_an_answer(settings):
    app, model, _ = gateway(
        settings,
        plans=[ABS_PLAN],
        solve="b",
        decide=[
            decision("p2", message="先看距离。"),
            decision(
                "p2",
                message="绝对值表示到原点的距离。",
                read={"kind": "answer", "verdict": "correct"},
            ),
        ],
    )
    async with client_for(app) as client:
        await start(client, body(problem=ABS))
        agent = agent_of(app)
        before = (len(agent.evidence), agent.ledger.wrong_attempts, agent.ledger.solved)
        events = await send(
            client,
            {"type": "command", "command": "dont_understand", "focusText": "|-5| 这一步"},
        )
    assert "|-5| 这一步" in str(decide_requests(model)[-1].messages)
    assert "不是作答" in str(decide_requests(model)[-1].messages)
    assert (len(agent.evidence), agent.ledger.wrong_attempts, agent.ledger.solved) == before
    assert "outcome" not in completed(events)
    assert all(b["type"] not in ("verdict", "feedback") for b in blocks(events))  # 提问不判对错
    assert "|-5| 这一步" in agent.conversation[-2].content


async def test_circle_request_does_not_grade_but_delivered_teaching_counts_as_help(settings):
    app, _, _ = gateway(
        settings,
        plans=[ABS_PLAN],
        solve="b",
        decide=[
            decision("p2", move="verify"),
            decision("p2", move="explain", message="绝对值表示到原点的距离。"),
        ],
    )
    async with client_for(app) as client:
        await start(client, body(problem=ABS))
        agent = agent_of(app)
        before = (len(agent.evidence), agent.ledger.wrong_attempts, agent.ledger.solved)
        events = await send(
            client,
            {
                "type": "command",
                "command": "dont_understand",
                "focusText": "|-5| 这一步",
            },
        )
    assert (len(agent.evidence), agent.ledger.wrong_attempts, agent.ledger.solved) == before
    assert "outcome" not in completed(events)
    assert agent.ledger.hints_used == 1
    assert agent.ledger.max_hint_level == 1
    assert any("到原点的距离" in b.get("markdown", "") for b in blocks(events))
