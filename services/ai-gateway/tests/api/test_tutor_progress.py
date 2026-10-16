"""讲题进度只看证据：学生做对了几个备课步骤，不看当前在哪个阶段
（docs/product/features/tutor.md「顶栏：步骤条」、ai-protocol.md 4.3 的 progress）。"""

import pytest

from aigateway.harness.models import ModelRouter
from aigateway.main import create_app

from .helpers import client_for, completed, parse_sse
from .test_tutor_api import DISCOUNT, start_body, turn
from .test_tutor_teaching import MICRO, body, gateway, proposal

# demo-discount 的备课：s1 读题(选 b) → s2 列式(96) → s3 选择(a) → s4 最终答案(120)
TOTAL = 4
APPROVED = {"approved": True, "reason": "独立核验通过"}


def progress(events):
    return completed(events).get("progress")


@pytest.fixture
def offline_app(settings):
    return create_app(settings, router=ModelRouter({}))


async def test_each_step_done_moves_the_bar_and_nothing_moves_it_back(offline_app):
    async with client_for(offline_app) as client:
        opening = parse_sse((await client.post("/v1/tutor/sessions", json=start_body())).text)
        assert progress(opening) == {"done": 0, "total": TOTAL}

        wrong = await turn(client, "s1", {"type": "choice", "key": "a"})
        assert progress(wrong) == {"done": 0, "total": TOTAL}
        first = await turn(client, "s1", {"type": "choice", "key": "b"})
        assert progress(first) == {"done": 1, "total": TOTAL}

        slip = await turn(client, "s1", {"type": "number", "value": "64"})
        hint = await turn(client, "s1", {"type": "hint_request", "level": 1})
        assert progress(slip) == progress(hint) == {"done": 1, "total": TOTAL}

        assert progress(await turn(client, "s1", {"type": "number", "value": "96"})) == {
            "done": 2,
            "total": TOTAL,
        }
        assert progress(await turn(client, "s1", {"type": "choice", "key": "a"})) == {
            "done": 3,
            "total": TOTAL,
        }
        final = await turn(client, "s1", {"type": "number", "value": "120"})
        assert completed(final)["phase"] == "variant"
        assert progress(final) == {"done": TOTAL, "total": TOTAL}

        skipped = await turn(client, "s1", {"type": "command", "command": "skip_variant"})
        assert completed(skipped)["phase"] == "completed"
        assert progress(skipped) == {"done": TOTAL, "total": TOTAL}


async def test_solving_the_original_directly_fills_the_whole_bar(offline_app):
    """没逐步做、直接交出最终答案并被核验为正确：全部格子一起填满；没核验正确之前一格都不算。"""
    async with client_for(offline_app) as client:
        await client.post("/v1/tutor/sessions", json=start_body())
        solved = await turn(client, "s1", {"type": "command", "command": "i_solved_it"})
        assert completed(solved)["phase"] == "answer"
        assert progress(solved) == {"done": 0, "total": TOTAL}
        wrong = await turn(client, "s1", {"type": "number", "value": "100"})
        assert progress(wrong) == {"done": 0, "total": TOTAL}
        final = await turn(client, "s1", {"type": "number", "value": "120"})
        assert progress(final) == {"done": TOTAL, "total": TOTAL}


async def test_a_micro_question_is_not_a_step_and_does_not_move_the_bar(settings):
    app, _, _ = gateway(
        settings,
        [proposal(question=MICRO), proposal("s4", method="verify", evidence=("answer:1",))],
        reviews=[APPROVED],
    )
    async with client_for(app) as client:
        opening = parse_sse((await client.post("/v1/tutor/sessions", json=body())).text)
        assert progress(opening) == {"done": 0, "total": TOTAL}
        # 答对了 AI 现出的小问题：它不是备课的步骤，格子数不变、也不算做对一步
        engine = app.state.container.tutor.sessions.get("s1").engine
        assert any(step.id.startswith("adaptive-") for step in engine.script.steps)
        following = await turn(client, "s1", {"type": "choice", "key": "a"})
        assert progress(following) == {"done": 0, "total": TOTAL}
        final = await turn(client, "s1", {"type": "number", "value": "120"})
        assert progress(final) == {"done": TOTAL, "total": TOTAL}


async def test_steps_done_out_of_order_still_count_and_a_restart_keeps_them(settings):
    app, _, _ = gateway(settings, [proposal("s2"), proposal("s4", method="verify")])
    async with client_for(app) as client:
        opening = parse_sse((await client.post("/v1/tutor/sessions", json=body())).text)
        assert progress(opening) == {"done": 0, "total": TOTAL}
        # AI 直接问了第 2 步（没问第 1 步）：做对就算一步
        second = await turn(client, "s1", {"type": "number", "value": "96"})
        assert progress(second) == {"done": 1, "total": TOTAL}
    # 网关重启：做对的步骤随检查点保存，没有模型也接着往下走
    restarted = create_app(settings, router=ModelRouter({}))
    async with client_for(restarted) as client:
        hint = await turn(client, "s1", {"type": "hint_request", "level": 1})
    assert progress(hint) == {"done": 1, "total": TOTAL}


async def test_a_replayed_turn_returns_the_same_progress(offline_app):
    async with client_for(offline_app) as client:
        await client.post("/v1/tutor/sessions", json=start_body(problem=DISCOUNT))
        payload = {"input": {"type": "choice", "key": "b"}, "eventId": "once"}
        one = parse_sse((await client.post("/v1/tutor/sessions/s1/turns", json=payload)).text)
        two = parse_sse((await client.post("/v1/tutor/sessions/s1/turns", json=payload)).text)
    assert progress(one) == progress(two) == {"done": 1, "total": TOTAL}
