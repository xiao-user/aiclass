"""讲题接口：完整的 HTTP + SSE（没有模型时：题库示例题的教研脚本 + 降级路线）。"""

import asyncio
from contextlib import aclosing

import pytest

from aigateway.harness.models import ModelRouter
from aigateway.main import create_app
from aigateway.ops.context import client_label
from aigateway.protocol.tutor import HintRequestInput, NumberInput

from ..tutor_kit import DISCOUNT, body
from .helpers import blocks, client_for, completed, parse_sse


def start_body(session_id="s1", problem=DISCOUNT, strictness="standard"):
    return body(session_id, problem, strictness=strictness)


async def turn(client, session_id, payload, event_id=None):
    response = await client.post(
        f"/v1/tutor/sessions/{session_id}/turns", json={"input": payload, "eventId": event_id}
    )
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
    question = next(b for b in blocks(events) if b["type"] == "question")
    assert set(question) == {"type", "id", "markdown"}
    done = completed(events)
    assert done["awaiting"]["kind"] == "choice"
    assert done["hint"] == {"usedLevel": 0, "nextLevel": 1, "available": True}
    assert done["progress"] == {"done": 0, "total": 4}


async def test_unverified_references_get_no_verdict_mark_before_continuing(offline_app):
    async with client_for(offline_app) as client:
        await client.post("/v1/tutor/sessions", json=start_body())
        wrong = await turn(client, "s1", {"type": "choice", "key": "a"})
        # 答案键没核验：不标对错（不响），也不发反馈卡片；降级路线只用老师的话请他再看看
        assert [b["type"] for b in blocks(wrong)] == ["text"]
        assert completed(wrong)["awaiting"]["kind"] == "choice"  # 还在这一问
        right = await turn(client, "s1", {"type": "choice", "key": "b"})
        assert all(b["type"] not in ("verdict", "feedback") for b in blocks(right))
        assert completed(right)["progress"] == {"done": 1, "total": 4}
        # 没有模型：降级路线问下一个没做过的检查点
        assert completed(right)["awaiting"]["kind"] == "number"


async def test_a_whole_lesson_to_the_variant_and_its_outcome(offline_app):
    async with client_for(offline_app) as client:
        await client.post("/v1/tutor/sessions", json=start_body())
        await turn(client, "s1", {"type": "choice", "key": "b"})
        await turn(client, "s1", {"type": "number", "value": "64"})  # 用错了基准量
        solved_it = await turn(client, "s1", {"type": "command", "command": "i_solved_it"})
        assert completed(solved_it)["phase"] == "answer"
        assert "最终答案" in blocks(solved_it)[0]["markdown"]
        final = await turn(client, "s1", {"type": "number", "value": "120元"})
        kinds = [b["type"] for b in blocks(final)]
        # 原题答案可信：对勾标在作答上；没有模型写收尾，用备课写好的那句话（老师的话）
        assert blocks(final)[0] == {
            "type": "verdict",
            "id": blocks(final)[0]["id"],
            "verdict": "correct",
        }
        assert kinds[1] == "text" and "summary" in kinds and "variant" in kinds
        assert "feedback" not in kinds
        assert completed(final)["phase"] == "variant"
        assert completed(final)["progress"] == {"done": 4, "total": 4}
        done = await turn(client, "s1", {"type": "number", "value": "200"})
        outcome = completed(done)["outcome"]
        assert outcome["solved"] and outcome["evidenceEligible"]
        assert outcome["wrongAttempts"] == 0 and outcome["variantCorrect"] is True
        assert outcome["finalAnswer"] == "标价是 120 元"
        assert outcome["variantOutcome"]["correct"] is True
        after = await turn(client, "s1", {"type": "number", "value": "1"})
        assert completed(after)["phase"] == "completed" and "outcome" not in completed(after)
        assert "讲完" in blocks(after)[0]["markdown"]


async def test_a_variant_answered_wrong_twice_shows_its_solution_and_ends(offline_app):
    async with client_for(offline_app) as client:
        await client.post("/v1/tutor/sessions", json=start_body())
        await turn(client, "s1", {"type": "command", "command": "i_solved_it"})
        await turn(client, "s1", {"type": "number", "value": "120"})
        first = await turn(client, "s1", {"type": "number", "value": "1"})
        assert blocks(first)[0]["verdict"] == "incorrect" and "outcome" not in completed(first)
        assert blocks(first)[1]["type"] == "text"  # 纠错的话是老师的话，不是卡片
        second = await turn(client, "s1", {"type": "number", "value": "2"})
        assert any(b["type"] == "steps" for b in blocks(second))
        outcome = completed(second)["outcome"]
        assert outcome["solved"] and outcome["variantCorrect"] is False
        assert outcome["variantOutcome"]["wrongAttempts"] == 2


async def test_skipping_the_variant_keeps_it_reviewable(offline_app):
    async with client_for(offline_app) as client:
        await client.post("/v1/tutor/sessions", json=start_body())
        await turn(client, "s1", {"type": "command", "command": "i_solved_it"})
        await turn(client, "s1", {"type": "number", "value": "120"})
        skipped = await turn(client, "s1", {"type": "command", "command": "skip_variant"})
        outcome = completed(skipped)["outcome"]
        assert outcome.get("variantCorrect") is None and "correct" not in outcome["variantOutcome"]
    assert outcome["variantOutcome"]["evidenceEligible"] is True


async def test_hints_follow_the_unlock_rules_and_asking_for_the_answer_gets_a_hint(offline_app):
    async with client_for(offline_app) as client:
        await client.post("/v1/tutor/sessions", json=start_body())
        hint = await turn(client, "s1", {"type": "hint_request", "level": 1})
        assert blocks(hint)[0]["type"] == "hint" and blocks(hint)[0]["level"] == 1
        assert completed(hint)["hint"]["available"] is False  # L2 要先试一次或等 60 秒
        locked = await turn(client, "s1", {"type": "hint_request", "level": 2})
        assert "先按刚才的提示试一试" in blocks(locked)[0]["markdown"]
        await turn(client, "s1", {"type": "choice", "key": "a"})
        refused = await turn(client, "s1", {"type": "text", "text": "直接告诉我答案吧"})
        assert "不会直接告诉你答案" in blocks(refused)[0]["markdown"]
        assert blocks(refused)[1] == {**blocks(refused)[1], "type": "hint", "level": 2}


async def test_the_same_event_is_replayed_and_a_different_input_conflicts(offline_app):
    async with client_for(offline_app) as client:
        await client.post("/v1/tutor/sessions", json=start_body())
        first = await turn(client, "s1", {"type": "choice", "key": "b"}, "e1")
        again = await turn(client, "s1", {"type": "choice", "key": "b"}, "e1")
        # 重放的是可重放的事件（turn_started、block_completed、turn_completed），内容一样
        # （答案键没核验：不标对错，降级路线只摆出下一问）
        assert blocks(again) == blocks(first) and completed(again) == completed(first)
        assert [n for n, _ in again] == ["turn_started", "block_completed", "turn_completed"]
        conflict = await turn(client, "s1", {"type": "choice", "key": "a"}, "e1")
        assert conflict[0][1]["code"] == "event_conflict"


async def test_a_cancelled_turn_does_not_take_effect(offline_app):
    service = offline_app.state.container.tutor
    async with client_for(offline_app) as client:
        await client.post("/v1/tutor/sessions", json=start_body(strictness="lenient"))
        await turn(client, "s1", {"type": "hint_request", "level": 1})
    token = client_label.set("dev")
    try:
        events = []
        async with aclosing(service.send("s1", HintRequestInput(level=2), "h2")) as stream:
            async for event in stream:
                events.append(event)
                if event.event == "block_started":
                    await service.cancel("s1")
        assert not any(e.event == "turn_completed" for e in events)
        agent = service.session("s1")
        assert agent.ledger.hints_used == 2  # 发送边界已过，取消不能证明没看到。
        retry = [e async for e in service.send("s1", HintRequestInput(level=2), "h2")]
        assert retry[-1].event == "turn_completed" and service.session("s1").ledger.hints_used == 3
    finally:
        client_label.reset(token)


async def test_a_restarted_gateway_takes_over_from_the_checkpoint(settings):
    first = create_app(settings, router=ModelRouter({}))
    async with client_for(first) as client:
        await client.post("/v1/tutor/sessions", json=start_body())
        await turn(client, "s1", {"type": "choice", "key": "b"}, "e1")
        answered = await turn(client, "s1", {"type": "number", "value": "96"}, "e2")
    restarted = create_app(settings, router=ModelRouter({}))
    async with client_for(restarted) as client:
        assert (
            await client.post("/v1/tutor/sessions/s1/restore", json={"problem": DISCOUNT})
        ).status_code == 204
        replay = await turn(client, "s1", {"type": "number", "value": "96"}, "e2")
        # 已提交的事件原样重放，不用模型
        assert blocks(replay) == blocks(answered) and completed(replay) == completed(answered)
        following = await turn(client, "s1", {"type": "choice", "key": "a"})
        assert completed(following)["phase"] in ("solve", "answer")
        missing = await client.post("/v1/tutor/sessions/nope/restore", json={"problem": DISCOUNT})
        assert missing.status_code == 409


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


async def test_busy_and_blocked_content(offline_app, monkeypatch):
    from aigateway.harness import manager

    service = offline_app.state.container.tutor
    async with client_for(offline_app) as client:
        await client.post("/v1/tutor/sessions", json=start_body())
        live = service.manager.get("dev", "s1")
        await live.acquire()  # 上一轮还在跑
        original = manager.LiveTask.acquire

        async def quick(self, wait_s=None):
            return await original(self, 0.01 if wait_s else wait_s)

        monkeypatch.setattr(manager.LiveTask, "acquire", quick)
        busy = await turn(client, "s1", {"type": "choice", "key": "b"})
        assert busy == [("error", {"code": "busy", "message": "上一轮还没结束", "retryable": True})]
        live.release()
        monkeypatch.undo()
        before = service.session("s1").input_count
        blocked = await turn(client, "s1", {"type": "text", "text": "我们去赌博吧"})
        assert "放回题目" in blocks(blocked)[0]["markdown"]
        agent = service.session("s1")
        assert agent.input_count == before
        assert not any("赌博" in m.content for m in agent.conversation)
        refused = await client.post(
            "/v1/tutor/sessions", json=start_body("s2", problem={"id": "x", "stem": "赌博"})
        )
        assert refused.text.count("content_blocked") == 1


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


async def test_a_new_problem_without_any_model_says_so_honestly(offline_app):
    async with client_for(offline_app) as client:
        events = parse_sse(
            (
                await client.post(
                    "/v1/tutor/sessions",
                    json=start_body(problem={"id": "prb_x", "stem": "解方程 $3x+5=26$。"}),
                )
            ).text
        )
    assert "没有接入 AI 模型" in blocks(events)[0]["markdown"]
    outcome = completed(events)["outcome"]
    assert outcome["solved"] is False and outcome["evidenceEligible"] is False


async def test_two_sessions_run_side_by_side(offline_app):
    async with client_for(offline_app) as client:
        await asyncio.gather(
            client.post("/v1/tutor/sessions", json=start_body("a")),
            client.post("/v1/tutor/sessions", json=start_body("b")),
        )
        a, b = await asyncio.gather(
            turn(client, "a", {"type": "choice", "key": "b"}),
            turn(client, "b", {"type": "choice", "key": "a"}),
        )
    # 示例题的教学小问没有逐题核验：不标对错；对上答案键的往下走，没对上的留在这一问
    assert all(x["type"] not in ("verdict", "feedback") for x in [*blocks(a), *blocks(b)])
    assert completed(a)["progress"]["done"] == 1 and completed(b)["progress"]["done"] == 0
    assert NumberInput(value="1").type == "number"
