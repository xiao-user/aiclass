"""讲题接口：走完整的 HTTP + SSE。"""

import copy
import json

import pytest

from aigateway.harness.models import ModelRouter, ScriptedModel, Tier
from aigateway.main import create_app
from aigateway.protocol.tutor import HintRequestInput

from .helpers import blocks, client_for, completed, parse_sse

DISCOUNT = {
    "id": "demo-discount",
    "stem": "某商店将进价为 80 元的商品按标价的八折出售，仍可获利 $20\\%$。求该商品的标价是多少元？",
}


def start_body(session_id="s1", problem=DISCOUNT, strictness="standard"):
    return {
        "sessionId": session_id,
        "problem": problem,
        "context": {"grade": "grade7", "textbook": "pep", "hintStrictness": strictness},
    }


async def turn(client, session_id, payload):
    response = await client.post(f"/v1/tutor/sessions/{session_id}/turns", json={"input": payload})
    assert response.status_code == 200
    return parse_sse(response.text)


@pytest.fixture
def offline_app(settings):
    return create_app(settings, router=ModelRouter({}))


async def test_bank_problem_streams_protocol_events(offline_app):
    async with client_for(offline_app) as client:
        response = await client.post("/v1/tutor/sessions", json=start_body())
    assert response.headers["content-type"].startswith("text/event-stream")
    assert response.headers["x-aigc"] == "1"
    events = parse_sse(response.text)
    names = [name for name, _ in events]
    assert names[0] == "turn_started" and names[-1] == "turn_completed"
    assert "block_started" in names and "block_delta" in names
    started = events[0][1]
    assert started["turnId"] == "s1-t1" and started["status"] == "正在看题…"
    # 与客户端 TutorEvent / TutorBlock 的 JSON 字段一致
    question = next(b for b in blocks(events) if b["type"] == "question")
    assert set(question) == {"type", "id", "markdown"}
    done = completed(events)
    assert done["awaiting"]["kind"] == "choice"
    assert done["hint"] == {"usedLevel": 0, "nextLevel": 1, "available": True}


async def test_full_conversation_and_answer_protection(offline_app):
    async with client_for(offline_app) as client:
        await client.post("/v1/tutor/sessions", json=start_body())
        assert (
            completed(await turn(client, "s1", {"type": "choice", "key": "b"}))["phase"]
            == "strategy"
        )
        wrong = await turn(client, "s1", {"type": "number", "value": "64"})
        feedback = next(b for b in blocks(wrong) if b["type"] == "feedback")
        assert feedback["tone"] == "corrective" and "八折" in feedback["markdown"]
        hint = await turn(client, "s1", {"type": "hint_request", "level": 1})
        assert blocks(hint)[0]["type"] == "hint"


async def test_cancelled_turn_does_not_take_effect(offline_app):
    async with client_for(offline_app) as client:
        await client.post("/v1/tutor/sessions", json=start_body(strictness="lenient"))
        first = await turn(client, "s1", {"type": "hint_request", "level": 1})
        assert blocks(first)[0]["level"] == 1
        # 模拟"这一轮没发完就被打断"：服务端检查点还在时取消
        service = offline_app.state.container.tutor
        session = service.sessions.get("s1")
        rollback = session.engine.checkpoint()
        session.engine.plan(HintRequestInput())
        session.pending = ("s1-tx", rollback)
        assert (await client.post("/v1/tutor/sessions/s1/cancel")).status_code == 204
        again = await turn(client, "s1", {"type": "hint_request", "level": 2})
        assert blocks(again)[0]["level"] == 2


async def test_restore_rebuilds_session_after_gateway_restart(settings):
    app = create_app(settings, router=ModelRouter({}))
    async with client_for(app) as client:
        await client.post("/v1/tutor/sessions", json=start_body())
        await turn(client, "s1", {"type": "choice", "key": "b"})
    # 网关重启：会话丢失
    restarted = create_app(settings, router=ModelRouter({}))
    async with client_for(restarted) as client:
        lost = await turn(client, "s1", {"type": "number", "value": "96"})
        assert lost[0][0] == "error" and lost[0][1]["code"] == "session_not_found"
        body = {
            "problem": DISCOUNT,
            "context": {"grade": "grade7", "textbook": "pep", "hintStrictness": "standard"},
            "history": [{"type": "choice", "key": "b"}],
        }
        assert (await client.post("/v1/tutor/sessions/s1/restore", json=body)).status_code == 204
        resumed = await turn(client, "s1", {"type": "number", "value": "96"})
        assert completed(resumed)["phase"] == "solve"


PLAN = {
    "steps": [
        {
            "phase": "strategy",
            "question": "打八折，就是把原价乘以多少？",
            "answer": {
                "kind": "choice",
                "value": "a",
                "choices": [{"key": "a", "text": "0.8"}, {"key": "b", "text": "0.2"}],
            },
            "hints": ["想想「八折」是原价的几成。", "八折就是原价的 80%。"],
            "mistakes": [{"answer": "b", "feedback": "0.2 是便宜掉的部分，不是售价占原价的比例。"}],
            "on_correct": "对，八折就是乘以 0.8。",
        },
        {
            "phase": "answer",
            "question": "那么售价是多少元？",
            "answer": {"kind": "number", "value": "160", "unit": "元"},
            "hints": ["用原价乘以 0.8。", "$200 \\times 0.8$ 等于多少？"],
            "mistakes": [{"answer": "40", "feedback": "40 元是便宜的钱，题目问的是售价。"}],
            "on_correct": "完全正确！",
        },
    ],
    "final_answer": "售价是 160 元",
    "final_value": "160",
    "summary_title": "打折问题",
    "method_points": ["打几折就是乘以零点几"],
    "variant": {
        "stem": "一双鞋原价 150 元，打九折后售价是多少元？",
        "question": "售价是多少元？",
        "answer": {"kind": "number", "value": "135", "unit": "元"},
        "solution_steps": ["九折就是乘以 0.9", "$150 \\times 0.9 = 135$"],
    },
}
SHIRT = {"id": "prb_new", "stem": "一件衣服原价 200 元，打八折后售价是多少元？"}


def generative_app(settings, *, solve_value="160", respond=(), plans=(PLAN,)):
    reasoning = ScriptedModel(
        {
            "讲题脚本": [json.dumps(p, ensure_ascii=False) for p in plans],
            "独立解出": [json.dumps({"final_answer": "160 元", "final_value": solve_value})],
        },
        name="test:reasoning",
    )
    light = ScriptedModel(list(respond), name="test:light")
    return create_app(
        settings, router=ModelRouter({Tier.reasoning: [reasoning], Tier.light: [light]})
    )


async def test_new_problem_opens_immediately_then_uses_prepared_plan(settings):
    app = generative_app(settings)
    async with client_for(app) as client:
        opening = parse_sse(
            (await client.post("/v1/tutor/sessions", json=start_body(problem=SHIRT))).text
        )
        # 第一轮不等模型：开场 + 读懂题意
        assert completed(opening)["awaiting"]["kind"] == "text"
        understood = await turn(
            client, "s1", {"type": "text", "text": "已知原价 200 元打八折，求售价"}
        )
        question = [b for b in blocks(understood) if b["type"] == "question"]
        assert question[-1]["markdown"] == "打八折，就是把原价乘以多少？"
        assert completed(understood)["awaiting"]["kind"] == "choice"
        assert (
            completed(await turn(client, "s1", {"type": "choice", "key": "a"}))["awaiting"]["unit"]
            == "元"
        )
        wrong = await turn(client, "s1", {"type": "number", "value": "40"})
        assert "便宜的钱" in blocks(wrong)[0]["markdown"]


async def test_plan_with_answer_the_program_cannot_judge_is_sent_back_to_fix(settings):
    # GLM-5.3-Flash 实测：数值答案写成了一句话。以前整个脚本作废，学生看到"暂时没准备好"
    broken = copy.deepcopy(PLAN)
    broken["steps"][1]["answer"]["value"] = "原价乘以 0.8 的结果"
    app = generative_app(settings, plans=(broken, PLAN))
    async with client_for(app) as client:
        await client.post("/v1/tutor/sessions", json=start_body(problem=SHIRT))
        understood = await turn(client, "s1", {"type": "text", "text": "求售价"})
    question = [b for b in blocks(understood) if b["type"] == "question"]
    assert question[-1]["markdown"] == "打八折，就是把原价乘以多少？"


async def test_numbers_written_as_json_numbers_are_accepted(settings):
    # 模型常写成 "value": 160。只给一次回复：要是让它重写，就没有回复可用了
    plan = copy.deepcopy(PLAN)
    plan["steps"][1]["answer"]["value"] = 160
    plan["steps"][1]["mistakes"][0]["answer"] = 40
    plan["final_value"] = 160
    app = generative_app(settings, plans=(plan,))
    async with client_for(app) as client:
        await client.post("/v1/tutor/sessions", json=start_body(problem=SHIRT))
        await turn(client, "s1", {"type": "text", "text": "求售价"})
        await turn(client, "s1", {"type": "choice", "key": "a"})
        wrong = await turn(client, "s1", {"type": "number", "value": "40"})
    assert "便宜的钱" in blocks(wrong)[0]["markdown"]


async def test_plan_with_several_final_values_is_used(settings):
    # 螺钉螺母那类"各多少名"：两次求解都写 10, 12，比对时不能出错
    plan = copy.deepcopy(PLAN)
    plan["final_value"] = "10, 12"
    app = generative_app(settings, plans=(plan,), solve_value="10, 12")
    async with client_for(app) as client:
        await client.post("/v1/tutor/sessions", json=start_body(problem=SHIRT))
        understood = await turn(client, "s1", {"type": "text", "text": "求售价"})
    assert completed(understood)["awaiting"]["kind"] == "choice"
    session = app.state.container.tutor.sessions.get("s1")
    assert not session.engine.script.uncertain


async def test_mistake_the_program_cannot_read_is_skipped(settings):
    plan = copy.deepcopy(PLAN)
    plan["steps"][1]["mistakes"].insert(0, {"answer": "200 减去便宜的钱", "feedback": "……"})
    app = generative_app(settings, plans=(plan,))
    async with client_for(app) as client:
        await client.post("/v1/tutor/sessions", json=start_body(problem=SHIRT))
        await turn(client, "s1", {"type": "text", "text": "求售价"})
        await turn(client, "s1", {"type": "choice", "key": "a"})
        wrong = await turn(client, "s1", {"type": "number", "value": "40"})
    # 认不出的那条跳过，其余常见错误照常有针对性反馈
    assert "便宜的钱" in blocks(wrong)[0]["markdown"]


async def test_disagreeing_solutions_mark_problem_uncertain(settings):
    app = generative_app(settings, solve_value="150")
    async with client_for(app) as client:
        await client.post("/v1/tutor/sessions", json=start_body(problem=SHIRT))
        understood = await turn(client, "s1", {"type": "text", "text": "求售价"})
    session = app.state.container.tutor.sessions.get("s1")
    assert session.engine.script.uncertain
    # 开场时课还没备好；备好的第一步前面告诉学生
    texts = [b["markdown"] for b in blocks(understood)]
    assert "不太有把握" in texts[-2] and texts[-1] == "打八折，就是把原价乘以多少？"


async def test_off_script_input_is_answered_by_model_without_leaking(settings):
    reply = (
        '<block type="text">乘 1.2 是因为利润是进价的 20%。售价是 96 元。</block>'
        '<block type="question">你来算算售价是多少？</block>'
    )
    app = generative_app(settings, respond=[reply])
    async with client_for(app) as client:
        await client.post("/v1/tutor/sessions", json=start_body())
        await turn(client, "s1", {"type": "choice", "key": "b"})
        events = await turn(client, "s1", {"type": "text", "text": "为什么要乘 1.2 啊"})
    text = " ".join(b["markdown"] for b in blocks(events))
    assert "利润是进价的 20%" in text
    assert "96" not in text  # 防泄露把说出售价的那一句换掉了
    assert completed(events)["awaiting"]["kind"] == "number"


async def test_unknown_session_and_invalid_body(offline_app):
    async with client_for(offline_app) as client:
        events = await turn(client, "nope", {"type": "text", "text": "hi"})
        assert events == [
            (
                "error",
                {"code": "session_not_found", "message": "会话不存在或已过期", "retryable": False},
            )
        ]
        bad = await client.post("/v1/tutor/sessions", json={"problem": {}})
        assert bad.status_code == 422 and bad.json()["error"]["code"] == "invalid_input"


async def test_token_auth(settings):
    secured = settings.model_copy(update={"auth_mode": "token", "auth_tokens": "t-1,t-2"})
    app = create_app(secured, router=ModelRouter({}))
    async with client_for(app) as client:
        denied = await client.post("/v1/tutor/sessions", json=start_body())
        assert denied.status_code == 401 and denied.json()["error"]["code"] == "unauthorized"
        allowed = await client.post(
            "/v1/tutor/sessions", json=start_body(), headers={"Authorization": "Bearer t-2"}
        )
        assert allowed.status_code == 200
