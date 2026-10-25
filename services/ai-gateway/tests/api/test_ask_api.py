"""答疑接口与答疑 Agent（docs/tech/ask-agent.md）：程序守的底线、追问 / 小题 / 转讲题、上限、降级、运行时接法。

脚本假模型按系统指令里的关键词分流：答疑的回合 ASK_KEY。
"""

import json
import sqlite3
import time
import uuid
from typing import Any

import pytest

from aigateway.ask.agent import MAX_TURNS
from aigateway.harness.models import ModelRouter, ScriptedModel, Tier
from aigateway.main import create_app
from aigateway.ops.learning_identity import learning_owner

from ..tutor_kit import body as tutor_body
from .helpers import blocks, client_for, completed, parse_sse

ASK_KEY = "学生主动来问一个问题"


def decision(
    *,
    move: str = "explain",
    ask: dict | None = None,
    message: str = "",
    read: dict | None = None,
    focus: dict | None = None,
    diagnosis: dict | None = None,
    next_step: dict | None = None,
    reason: str = "依据",
) -> str:
    return json.dumps(
        {
            "read": read,
            "focus": focus,
            "diagnosis": diagnosis,
            "move": move,
            "ask": ask,
            "message": message,
            "next_step": next_step,
            "reason": reason,
        },
        ensure_ascii=False,
    )


def check(question: str, value: str, *, kind: str = "number", **extra: Any) -> dict:
    return {
        "kind": "check",
        "step": {
            "phase": "solve",
            "question": question,
            "answer": {"kind": kind, "value": value, **extra.pop("answer", {})},
            "hints": ["想想数轴", "一格一格数"],
            "mistakes": extra.pop("mistakes", []),
            "on_correct": extra.pop("on_correct", "对，就是这样。"),
        },
    }


CLARIFY = {
    "kind": "clarify",
    "question": "你是在哪儿碰到它的？选一个最像你的情况。",
    "choices": [
        "算乘法时不明白为什么是正的",
        "做加减法时也这么用，结果常错",
        "会用，就是想知道道理",
    ],
}
RATIONAL = {"kp": "m7a-rational-ops", "skill": "add-rational"}


def ask_body(session_id: str = "a1", question: str = "为什么负负得正？", **context: Any) -> dict:
    return {
        "sessionId": session_id,
        "question": question,
        "context": {"grade": "grade7", **context},
    }


def gateway(settings, replies=(), *, light: bool = True):
    model = ScriptedModel({ASK_KEY: list(replies)}, name="test:light")
    app = create_app(settings, router=ModelRouter({Tier.light: [model]} if light else {}))
    return app, model


async def start(client, body: dict | None = None, headers: dict | None = None):
    response = await client.post("/v1/ask/sessions", json=body or ask_body(), headers=headers)
    assert response.status_code == 200
    return parse_sse(response.text)


async def send(
    client,
    payload: dict,
    session_id: str = "a1",
    event_id: str | None = None,
    headers: dict | None = None,
):
    response = await client.post(
        f"/v1/ask/sessions/{session_id}/turns",
        json={"input": payload, "eventId": event_id},
        headers=headers,
    )
    assert response.status_code == 200
    return parse_sse(response.text)


def durable(events) -> list:
    """会进重放记录的事件：开始、完整的块、结束（运行活动和增量不进）。"""
    return [e for e in events if e[0] in ("turn_started", "block_completed", "turn_completed")]


def texts(events) -> str:
    return "".join(b.get("markdown", "") for b in blocks(events))


def last_prompt(model: ScriptedModel) -> str:
    return model.requests[-1].messages[-1].content


# ---------------------------------------------------------------- 追问、小题、收尾


async def test_a_clarifying_question_offers_choices_that_are_not_graded(settings):
    app, model = gateway(
        settings,
        [
            decision(
                move="clarify", ask=CLARIFY, message="先弄清你卡在哪一种情况。", focus=RATIONAL
            ),
            decision(move="explain", message="负负得正只说乘法和除法。"),
        ],
    )
    async with client_for(app) as client:
        events = await start(client)
        done = completed(events)
        assert done["phase"] == "strategy" and done["hint"]["available"] is False
        assert "progress" not in done and "outcome" not in done
        assert done["awaiting"]["kind"] == "choice"
        assert [c["text"] for c in done["awaiting"]["choices"]] == CLARIFY["choices"]
        assert [b["type"] for b in blocks(events)] == ["text", "question"]
        chose = await send(client, {"type": "choice", "key": "b"})
    assert all(b["type"] != "feedback" for b in blocks(chose))  # 追问没有对错，不发反馈块、不响
    assert "学生回答了追问 q1" in last_prompt(model) and "做加减法时也这么用" in last_prompt(model)
    assert completed(chose)["awaiting"]["kind"] == "text"


async def test_a_check_is_graded_by_the_program_with_feedback_before_the_ai_speaks(settings):
    wrong_feedback = "两个负数相加，结果还是负数。"
    app, model = gateway(
        settings,
        [
            decision(
                move="diagnose",
                ask=check(
                    "计算：$(-3)+(-5)=$",
                    "-8",
                    mistakes=[{"answer": "8", "feedback": wrong_feedback}],
                ),
                message="我们用一道小题看看。",
                focus=RATIONAL,
            ),
            decision(move="explain", message="加法看数轴，从 $-3$ 往左走 5 格就到了 $-8$。"),
            decision(move="wrap_up", message="记住：负负得正只管乘除。"),
        ],
    )
    async with client_for(app) as client:
        first = await start(client)
        assert completed(first)["awaiting"]["kind"] == "number"
        # 小题等着的时候，讲解不说出它的答案（-8）
        assert "-8" not in texts(first).replace("$(-3)+(-5)=$", "")
        wrong = await send(client, {"type": "number", "value": "8"})
        kinds = [b["type"] for b in blocks(wrong)]
        assert kinds[0] == "feedback" and blocks(wrong)[0]["tone"] == "corrective"
        assert blocks(wrong)[0]["markdown"] == wrong_feedback
        assert "答题模块判定：incorrect" in last_prompt(model)
        # 答过之后这道小题就不再保护：讲解可以讲它
        assert "$-8$" in texts(wrong)
        right = await send(client, {"type": "text", "text": "我懂了"})
    assert all(b["type"] != "feedback" for b in blocks(right))


async def test_the_agent_reads_a_typed_answer_the_program_cannot_grade(settings):
    app, model = gateway(
        settings,
        [
            decision(move="diagnose", ask=check("计算：$(-2)+(-6)=$", "-8"), focus=RATIONAL),
            decision(
                read={"kind": "answer", "verdict": "correct"}, move="wrap_up", message="很好。"
            ),
        ],
    )
    async with client_for(app) as client:
        await start(client)
        events = await send(client, {"type": "text", "text": "负八吧"})
    feedback = blocks(events)[0]
    assert feedback["type"] == "feedback" and feedback["tone"] == "positive"
    assert "需要你读学生的话：是" in last_prompt(model)


# ---------------------------------------------------------------- 转讲题


async def test_handing_off_a_typed_problem_only_shows_the_fixed_line_and_a_tutor_card(settings):
    app, _ = gateway(
        settings,
        [
            decision(
                read={"kind": "problem"},
                move="handoff",
                ask={
                    "kind": "handoff",
                    "problem": {"stem": "3x+5=20", "options": [], "type": "solve"},
                },
                message="移项得 3x=15，所以 x=5。",  # 模型写了做法：这一轮的话不发
                focus={"kp": "m7a-linear-eq"},
            )
        ],
    )
    async with client_for(app) as client:
        events = await start(client, ask_body(question="3x+5=20 怎么解？"))
    said = texts(events)
    assert "x=5" not in said and "3x=15" not in said
    text, card = blocks(events)
    assert text["type"] == "text" and "用讲题一步一步做" in text["markdown"]
    assert card["type"] == "next_step" and card["action"] == "start_tutor"
    assert card["problem"]["stem"] == "3x+5=20"
    assert card["problem"]["knowledgePointIds"] == ["m7a-linear-eq"]
    assert completed(events)["awaiting"]["kind"] == "text"


async def test_a_handoff_problem_with_numbers_the_student_never_wrote_becomes_capture(settings):
    app, _ = gateway(
        settings,
        [
            decision(
                read={"kind": "problem"},
                move="handoff",
                ask={"kind": "handoff", "problem": {"stem": "解方程 3x+5=21", "type": "solve"}},
            )
        ],
    )
    async with client_for(app) as client:
        events = await start(client, ask_body(question="3x+5=20 怎么解？"))
    card = blocks(events)[-1]
    assert card == {"type": "next_step", "id": card["id"], "action": "capture"}
    assert "拍下来" in blocks(events)[0]["markdown"]


async def test_saying_it_is_a_problem_without_handing_off_is_decided_again(settings):
    app, model = gateway(
        settings,
        [
            decision(read={"kind": "problem"}, move="explain", message="移项得 x=5。"),
            decision(
                read={"kind": "problem"}, move="handoff", ask={"kind": "handoff", "problem": None}
            ),
        ],
    )
    async with client_for(app) as client:
        events = await start(client, ask_body(question="第 5 题 3x+5=20 怎么解"))
    assert "那就要转讲题" in last_prompt(model)
    assert "x=5" not in texts(events)
    assert blocks(events)[-1]["action"] == "capture"


async def test_a_rejected_first_attempt_leaves_no_trace_of_its_diagnosis(settings):
    """没过底线重新决定的那一次，它的诊断不能记两遍（提示里会重复，评测里也会看到）。"""
    note = "把乘法的负负得正搬到加法里"
    diag = {"kind": "misconception", "status": "suspected", "note": note}
    app, model = gateway(
        settings,
        [
            # 第一次：转讲题却没写 ask，没过底线；带着诊断重新决定
            decision(move="handoff", message="把题拍给我。", diagnosis=diag),
            decision(move="explain", message="先看看你卡在哪一步。", ask=CLARIFY, diagnosis=diag),
            decision(move="wrap_up", message="记住这一次弄懂了什么。", diagnosis=diag),
        ],
    )
    async with client_for(app) as client:
        await start(client, ask_body())
        await send(client, {"type": "text", "text": "嗯"})
    assert last_prompt(model).count(note) == 1


async def test_the_results_of_the_students_own_math_never_reach_the_screen(settings):
    app, _ = gateway(
        settings,
        [
            decision(
                move="explain",
                message="先把 5 移到右边。两边同时除以 3，得到 x=5。这就是移项的意思。",
            )
        ],
    )
    async with client_for(app) as client:
        events = await start(client, ask_body(question="3x+5=20 为什么要移项"))
    said = texts(events)
    assert "x=5" not in said  # 受保护的结果整句去掉
    assert "这就是移项的意思。" in said


async def test_a_check_whose_answer_is_the_students_result_is_decided_again(settings):
    app, model = gateway(
        settings,
        [
            decision(move="diagnose", ask=check("$3x=15$，$x=$？", "5")),
            decision(move="diagnose", ask=check("$2x=8$，$x=$？", "4"), message="换一组数试试。"),
        ],
    )
    async with client_for(app) as client:
        events = await start(client, ask_body(question="3x+5=20 为什么要移项"))
    assert "替他做了作业" in last_prompt(model)
    assert completed(events)["awaiting"]["kind"] == "number"


# ---------------------------------------------------------------- 下一步卡片


async def test_next_step_cards_are_checked_against_the_catalog_bank_and_mistakes(settings):
    mistakes = [{"knowledgePointId": "m8a-fraction", "count": 3, "causes": {"calculation": 2}}]
    app, _ = gateway(
        settings,
        [
            decision(
                move="explain", message="好。", next_step={"action": "practice_kp", "kp": "nope"}
            ),
            decision(
                move="explain",
                message="好。",
                next_step={"action": "open_mistakes", "kp": "m9a-circle"},
            ),
            decision(
                move="wrap_up",
                message="好。",
                next_step={
                    "action": "practice_kp",
                    "kp": "m8a-fraction",
                    "skill": "fraction-equation",
                },
            ),
        ],
    )
    async with client_for(app) as client:
        first = await start(client, ask_body(question="分式方程我总错怎么办", mistakes=mistakes))
        assert all(b["type"] != "next_step" for b in blocks(first))  # 目录里没有这一章
        second = await send(client, {"type": "text", "text": "嗯"})
        assert all(b["type"] != "next_step" for b in blocks(second))  # 他这一章没有错题
        third = await send(client, {"type": "text", "text": "嗯"})
    assert blocks(third)[-1]["type"] == "next_step"
    assert blocks(third)[-1]["skillId"] == "m8a-fraction.fraction-equation"
    assert completed(third)["phase"] == "completed"


async def test_next_step_only_rides_on_the_closing_turn(settings):
    """模型在中途写了合法的卡片也不发：点它就会离开还没讲完的会话（评测里出现过）。"""
    mistakes = [{"knowledgePointId": "m8a-fraction", "count": 3, "causes": {"calculation": 2}}]
    app, _ = gateway(
        settings,
        [
            decision(move="explain", message="先看看你卡在哪一步。"),
            decision(
                move="explain",
                message="先看这一步。",
                next_step={"action": "open_mistakes", "kp": "m8a-fraction"},
            ),
            decision(
                move="wrap_up",
                message="记住这一次弄懂了什么。",
                next_step={"action": "open_mistakes", "kp": "m8a-fraction"},
            ),
        ],
    )
    async with client_for(app) as client:
        started = await start(client, ask_body(question="分式方程我总错怎么办", mistakes=mistakes))
        assert all(b["type"] != "next_step" for b in blocks(started))
        first = await send(client, {"type": "text", "text": "嗯"})
        assert all(b["type"] != "next_step" for b in blocks(first))
        second = await send(client, {"type": "text", "text": "我懂了"})
    assert blocks(second)[-1]["type"] == "next_step"
    assert completed(second)["phase"] == "completed"


# ---------------------------------------------------------------- 上限、降级、没有模型


async def test_wrap_up_closes_the_session_after_showing_the_card(settings):
    mistakes = [{"knowledgePointId": "m8a-fraction", "count": 3, "causes": {"calculation": 2}}]
    app, model = gateway(
        settings,
        [
            decision(move="explain", message="先看这一串数。"),
            decision(
                move="wrap_up",
                message="记住：负负得正只管乘除。",
                next_step={"action": "open_mistakes", "kp": "m8a-fraction"},
            ),
        ],
    )
    async with client_for(app) as client:
        await start(client, ask_body(question="分式方程我总错怎么办", mistakes=mistakes))
        events = await send(client, {"type": "text", "text": "我懂了"})
        assert blocks(events)[-1]["type"] == "next_step"
        assert completed(events)["phase"] == "completed"
        assert completed(events)["awaiting"]["kind"] == "none"
        calls = len(model.requests)
        after = await send(client, {"type": "text", "text": "再讲一道"})
    assert completed(after)["phase"] == "completed"
    assert "问新问题" in texts(after)
    assert len(model.requests) == calls  # 收住以后不再调模型


async def test_the_session_closes_after_twenty_student_inputs(settings):
    replies = [decision(move="explain", message=f"第 {i} 段。") for i in range(MAX_TURNS)]
    app, model = gateway(settings, replies)
    async with client_for(app) as client:
        await start(client)
        for _ in range(MAX_TURNS - 2):
            events = await send(client, {"type": "text", "text": "然后呢"})
        assert completed(events)["phase"] == "strategy"
        last = await send(client, {"type": "text", "text": "然后呢"})
        assert "这是最后一轮" in last_prompt(model)
        assert completed(last)["phase"] == "completed"
        assert completed(last)["awaiting"]["kind"] == "none"
        after = await send(client, {"type": "text", "text": "还有呢"})
    assert completed(after)["phase"] == "completed"
    assert "问新问题" in texts(after)
    assert len(model.requests) == MAX_TURNS  # 第一个问题也算一次输入；收住以后不再调模型


async def test_two_unusable_decisions_in_a_row_close_the_session_with_a_practice_card(settings):
    app, _ = gateway(
        settings,
        [
            decision(move="explain", focus=RATIONAL, message="好。"),
            "这不是 JSON",
            "也不是",
        ],
    )
    async with client_for(app) as client:
        await start(client)
        bad = await send(client, {"type": "text", "text": "嗯"})
        assert "没想好怎么讲" in texts(bad) and completed(bad)["phase"] == "strategy"
        worse = await send(client, {"type": "text", "text": "嗯"})
    assert completed(worse)["phase"] == "completed"
    assert blocks(worse)[-1]["action"] == "practice_kp"
    assert blocks(worse)[-1]["knowledgePointId"] == "m7a-rational-ops"


async def test_without_a_model_the_session_says_so_and_closes(settings):
    app, _ = gateway(settings, light=False)
    async with client_for(app) as client:
        events = await start(client)
    assert "AI 答疑现在用不了" in texts(events)
    assert completed(events)["phase"] == "completed"


async def test_blocked_questions_are_refused_before_any_model_call(settings):
    app, model = gateway(settings)
    async with client_for(app) as client:
        events = await start(client, ask_body(question="赌博怎么赢"))
    assert events == [
        (
            "error",
            {"code": "content_blocked", "message": events[0][1]["message"], "retryable": False},
        )
    ]
    assert model.requests == []


# ---------------------------------------------------------------- 运行时接法


async def test_the_same_event_replays_without_calling_the_model_again(settings):
    app, model = gateway(
        settings,
        [
            decision(move="explain", message="第一段。"),
            decision(move="explain", message="第二段。"),
        ],
    )
    async with client_for(app) as client:
        await start(client)
        first = await send(client, {"type": "text", "text": "为什么"}, event_id="e1")
        again = await send(client, {"type": "text", "text": "为什么"}, event_id="e1")
    assert durable(first) == durable(again)
    assert len(model.requests) == 2


async def test_selection_and_pending_check_survive_gateway_restart_without_regrading(settings):
    selection = {
        "text": "请解释这个加法算式。",
        "contextText": "合成材料：理解同号数相加。",
        "source": "/practice/session",
    }
    app, first_model = gateway(
        settings,
        [decision(move="diagnose", ask=check("计算 $3+4=$", "7"), focus=RATIONAL)],
    )
    async with client_for(app) as client:
        opening = await start(client, ask_body(selection=selection))
    # Check the stored data independently from the in-memory Agent.
    path = app.state.container.ask.manager.tasks.path
    with sqlite3.connect(path) as db:
        agent_id, raw = db.execute(
            "SELECT agent_id, checkpoint FROM tasks WHERE task_id='a1'"
        ).fetchone()
    saved = json.loads(raw)
    assert agent_id == "ask"
    assert saved["context"]["selection"] == selection
    assert saved["pending"] is not None
    assert completed(opening)["awaiting"]["kind"] == "number"
    assert len(first_model.requests) == 1

    restarted, model = gateway(settings, [decision(move="explain", message="对，继续看数的含义。")])
    async with client_for(restarted) as client:
        # An already committed opening replays, preserving the displayed content.
        replay = await start(client, ask_body(selection=selection))
        assert durable(replay) == durable(opening)
        assert len(model.requests) == 0
        reply = await send(client, {"type": "number", "value": "7"}, event_id="answer-1")
        duplicate = await send(client, {"type": "number", "value": "7"}, event_id="answer-1")
    feedback = blocks(reply)[0]
    assert feedback["type"] == "feedback" and feedback["tone"] == "positive"
    assert durable(duplicate) == durable(reply)
    assert len(model.requests) == 1
    with sqlite3.connect(path) as db:
        committed = db.execute(
            "SELECT event_id, state FROM runs WHERE task_id='a1' ORDER BY event_id"
        ).fetchall()
    assert committed == [("input:answer-1", "committed"), ("start", "committed")]
    # Public replay is a different representation from the private checkpoint.
    assert all("checkpoint" not in event and "protected" not in event for _, event in replay)


async def test_expired_ask_cannot_be_continued_after_checkpoint_purge(settings, monkeypatch):
    app, _ = gateway(settings, [decision(move="explain", message="第一段。")])
    async with client_for(app) as client:
        await start(client)
    later = time.time() + 31 * 86400
    monkeypatch.setattr(time, "time", lambda: later)
    app.state.container.ask.manager.maintain(force=True)
    restarted, model = gateway(settings, [])
    async with client_for(restarted) as client:
        events = await send(client, {"type": "text", "text": "继续"}, event_id="after-expiry")
    assert events[0][0] == "error" and events[0][1]["code"] == "session_not_found"
    assert model.requests == []


async def test_checkpoint_context_and_replay_are_not_a_complete_student_transcript(settings):
    marker = "早期追问独立标记"
    app, _ = gateway(
        settings, [decision(move="explain", message="先理解每一个概念。") for _ in range(9)]
    )
    async with client_for(app) as client:
        await start(client)
        for index in range(8):
            question = marker if index == 0 else "请再解释这个概念。" * 90
            await send(client, {"type": "text", "text": question}, event_id=f"follow-{index}")
    # The runtime stores a bounded context and input fingerprints, not full input events.
    path = app.state.container.ask.manager.tasks.path
    with sqlite3.connect(path) as db:
        raw = db.execute("SELECT checkpoint FROM tasks WHERE task_id='a1'").fetchone()[0]
        rows = db.execute("SELECT fingerprint, result FROM runs WHERE task_id='a1'").fetchall()
    checkpoint = json.loads(raw)
    assert len(checkpoint["conversation"]) == 12
    assert len(checkpoint["student_text"]) <= 4000
    assert marker not in raw
    assert all(marker not in fingerprint and marker not in result for fingerprint, result in rows)


@pytest.fixture
def clear_scope():
    token = learning_owner.set(None)
    yield
    learning_owner.reset(token)


async def test_clearing_learning_data_erases_ask_sessions(settings, clear_scope):
    app, _ = gateway(settings, [decision(move="explain", message="好。")])
    key = {"X-Learning-Key": str(uuid.uuid4())}
    async with client_for(app) as client:
        await start(client, headers=key)
        assert (await client.delete("/v1/learning/memory", headers=key)).status_code == 204
        events = await send(client, {"type": "text", "text": "嗯"}, headers=key)
    assert events[0][0] == "error" and events[0][1]["code"] == "session_not_found"


async def test_ask_and_tutor_sessions_cannot_drive_each_other(settings):
    app, _ = gateway(settings, [decision(move="explain", message="好。")])
    async with client_for(app) as client:
        await start(client)
        response = await client.post(
            "/v1/tutor/sessions/a1/turns", json={"input": {"type": "text", "text": "嗯"}}
        )
        tutor_events = parse_sse(response.text)
        assert tutor_events[0][1]["code"] == "session_not_found"
        response = await client.post("/v1/tutor/sessions", json=tutor_body("t1"))
        assert response.status_code == 200
        events = await send(client, {"type": "text", "text": "嗯"}, session_id="t1")
    assert events[0][1]["code"] == "session_not_found"


@pytest.mark.parametrize("question", ["", "   "])
async def test_an_empty_question_is_rejected(settings, question):
    app, _ = gateway(settings)
    async with client_for(app) as client:
        response = await client.post("/v1/ask/sessions", json=ask_body(question=question))
    assert response.status_code == 422


async def test_the_prompt_carries_the_catalog_rules_and_learning_snapshot(settings):
    app, model = gateway(settings, [decision(move="explain", message="好。")])
    states = [
        {
            "knowledgePointId": "m7a-rational-ops",
            "mastery": 0.52,
            "evidenceCount": 6,
            "status": "learning",
        }
    ]
    async with client_for(app) as client:
        await start(client, ask_body(knowledgeStates=states))
    request = model.requests[0]
    system = request.messages[0].content
    assert (
        "出小题的规则" in system
        and "作答方式规则" in system
        and "原题" not in system.split("出小题的规则")[1]
    )
    user = request.messages[-1].content
    assert "m7a-rational-ops 有理数的运算（七上）" in user
    assert "学习中 掌握 52%（6 次作答）" in user or "学习中" in user
    assert "「学生内容」开始" in user


async def test_circle_selection_and_background_reach_agent_without_grading(settings):
    app, model = gateway(settings, [decision(message="先看看这一步用了什么运算。")])
    async with client_for(app) as client:
        events = await start(
            client,
            ask_body(
                question="请帮我理解圈选的内容。",
                selection={
                    "text": "x+3",
                    "contextText": "原题：2x+3=11",
                    "source": "/practice/session",
                },
            ),
        )
    assert "x+3" in last_prompt(model)
    assert "原题：2x+3=11" in last_prompt(model)
    assert "outcome" not in completed(events)


async def test_history_status_and_delete_are_public_owner_and_type_scoped(settings):
    app, model = gateway(settings, [decision(message="先看分母。")])
    mine = {"X-Learning-Key": str(uuid.uuid4())}
    other = {"X-Learning-Key": str(uuid.uuid4())}
    async with client_for(app) as client:
        await start(client, headers=mine)
        lesson = await client.post("/v1/tutor/sessions", json=tutor_body("lesson"), headers=mine)
        assert lesson.status_code == 200
        calls = len(model.requests)
        for kind, sid in (("ask", "a1"), ("tutor", "lesson")):
            url = f"/v1/{kind}/sessions/{sid}"
            assert (await client.get(url + "/status", headers=mine)).json() == {
                "available": True,
                "closed": False,
            }
            assert (await client.get(url + "/status", headers=other)).json() == {
                "available": False,
                "closed": True,
            }
            assert (await client.delete(url, headers=other)).status_code == 204
            wrong_kind = "tutor" if kind == "ask" else "ask"
            assert (
                await client.delete(f"/v1/{wrong_kind}/sessions/{sid}", headers=mine)
            ).status_code == 204
            assert (await client.get(url + "/status", headers=mine)).json()["available"]
        assert len(model.requests) == calls, "history operations must not call a model"
        for _ in range(2):
            assert (await client.delete("/v1/ask/sessions/a1", headers=mine)).status_code == 204
        assert (await client.get("/v1/ask/sessions/a1/status", headers=mine)).json() == {
            "available": False,
            "closed": True,
        }
        delayed = await start(client, headers=mine)
        assert delayed[0][0] == "error"
        assert len(model.requests) == calls
        assert (await client.get("/v1/tutor/sessions/lesson/status", headers=mine)).json()[
            "available"
        ]


async def test_history_status_distinguishes_closed_and_expired_without_ai(settings):
    app, model = gateway(settings, [decision(move="wrap_up", message="下次再继续。")])
    async with client_for(app) as client:
        await start(client)
        assert (await client.get("/v1/ask/sessions/a1/status")).json() == {
            "available": True,
            "closed": True,
        }
        calls = len(model.requests)
        with sqlite3.connect(app.state.container.ask.manager.tasks.path) as db:
            db.execute("UPDATE tasks SET updated=0")
        app.state.container.ask.manager.maintain(force=True)
        assert (await client.get("/v1/ask/sessions/a1/status")).json() == {
            "available": False,
            "closed": True,
        }
        assert len(model.requests) == calls


async def test_chat_history_is_background_without_replaying_old_answers(settings):
    app, model = gateway(settings, [decision(message="分母相同后才比较分子。")])
    async with client_for(app) as client:
        events = await start(
            client,
            ask_body(
                session_id="history-follow-up",
                question="为什么这样做？",
                material="原题：比较 1/2 和 1/3",
                conversation=[
                    {"role": "student", "content": "我不懂为什么先通分"},
                    {"role": "tutor", "content": "先把分母化成相同的数"},
                ],
            ),
        )
    prompt = last_prompt(model)
    assert "比较 1/2 和 1/3" in prompt
    assert "我不懂为什么先通分" in prompt
    assert "先把分母化成相同的数" in prompt
    assert len(model.requests) == 1
    assert "outcome" not in completed(events)
