"""板书讲解（docs/tech/explain-agent.md）：学生主动用 `show_explanation` 看这道题的完整做法，一拍一拍。

模型的拍过 `board.py` 的底线；写不出来、写到一半断了、没有结论，都由程序兜住。"""

import json

from aigateway.harness.models import ModelRouter, ScriptedReply
from aigateway.main import create_app
from aigateway.tutor import explain

from ..tutor_kit import ABS, ABS_PLAN, EXPLAIN_KEY, body, decision, gateway
from .helpers import blocks, client_for, completed
from .test_tutor_agent import agent_of, send, start

SHOW = {"type": "command", "command": "show_explanation"}
WRONG = {"type": "number", "value": "7"}  # ABS_PLAN 的 p2 答案是 5
MISTAKE = {"type": "number", "value": "-5"}  # 命中误解 m2：以为负数的绝对值还是负数


def add(card_id, kind, title=None, at=0):
    return {"do": "card", "at": at, "card": card_id, "kind": kind, "title": title}


def put(line, content, kind="text", at=0):
    return {"do": "write", "at": at, "line": line, "kind": kind, "content": content}


def mark(do, line, at=0):
    return {"do": do, "at": at, "line": line}


GIVEN = {
    "say": "先看已知：四个数里要找绝对值最小的。",
    "acts": [
        add("c1", "given", "已知"),
        put("l1", "比较四个数的绝对值", at=3),
        mark("underline", "l1", at=8),
    ],
}
STEP = {
    "say": "绝对值是到原点的距离，先把 $-5$ 的绝对值算出来。",
    "acts": [
        add("c2", "step", "算绝对值"),
        put("l2", "|-5|=5", "formula"),
        mark("highlight", "l2", 10),
    ],
}
CONCLUSION = {
    "say": "所以选 B，$\\frac{1}{2}$ 离原点最近。",
    "acts": [
        add("c3", "result", "结论"),
        put("l3", "选 B，绝对值最小的数是 $\\frac{1}{2}$"),
        mark("circle", "l3"),
    ],
}
GOOD = {"beats": [GIVEN, STEP, CONCLUSION]}


def lesson_gateway(settings, explains, wrong=5, **extra):
    return gateway(
        settings,
        plans=[ABS_PLAN],
        solve="b",
        decide=[decision("p2")] * (wrong + 1),
        explains=explains,
        **extra,
    )


async def finished_lesson(client, wrong=5, answer=WRONG):
    """开讲，连续答错，在询问里选“今天先到这里”：讲完了（没解出来），答案已经可以给。"""
    await start(client, body(problem=ABS))
    for _ in range(wrong):
        await send(client, answer)
    return await send(client, {"type": "choice", "key": "stop"})


def _result_of(agent):
    ledger = agent.ledger
    return (ledger.solved, ledger.completed, ledger.wrong_attempts, ledger.hints_used)


def explain_requests(model):
    return [r for r in model.requests if EXPLAIN_KEY in r.messages[0].content]


def beats_of(events):
    return [b for b in blocks(events) if b["type"] == "beat"]


# ---------------------------------------------------------------- 什么时候可用


async def test_board_is_available_before_completion_and_retains_help_exposure(settings):
    app, model, _ = lesson_gateway(settings, [GOOD], wrong=0)
    async with client_for(app) as client:
        await start(client, body(problem=ABS))
        agent = agent_of(app)
        before = (agent.input_count, list(agent.conversation), agent.ledger.current)
        events = await send(client, SHOW)
    assert len(beats_of(events)) == 3
    assert completed(events)["phase"] != "completed" and "outcome" not in completed(events)
    assert len(explain_requests(model)) == 1
    assert (agent.input_count, agent.conversation, agent.ledger.current) == before
    assert not agent.ledger.solved and not agent.ledger.completed
    assert agent.ledger.max_hint_level == 4
    assert agent.help_history.blocks


async def test_fresh_problem_starts_board_without_opening_one_on_one(settings):
    app, model, _ = lesson_gateway(settings, [GOOD], wrong=0)
    async with client_for(app) as client:
        request = {**body(problem=ABS), "mode": "explain"}
        events = await start(client, request)
        repeated = await start(client, request)
    agent = agent_of(app)
    assert len(beats_of(events)) == 3
    assert blocks(repeated) == blocks(events)
    assert not any(b["type"] == "question" for b in blocks(events))
    assert "outcome" not in completed(events)
    assert not agent.ledger.completed and not agent.ledger.solved
    assert agent.input_count == 0 and not agent.evidence and not agent.conversation
    assert len(explain_requests(model)) == 1
    restarted = create_app(settings, router=ModelRouter({}))
    async with client_for(restarted) as client:
        restored = await start(client, request)
    assert blocks(restored) == blocks(events)
    assert agent_of(restarted).ledger.max_hint_level == 4
    assert not agent_of(restarted).ledger.completed


async def test_answering_after_viewing_board_is_not_independent_completion(settings):
    app, _, _ = gateway(
        settings,
        plans=[ABS_PLAN],
        solve="b",
        decide=[decision("p1"), decision("p2"), decision("final", move="verify")],
        explains=[GOOD],
    )
    async with client_for(app) as client:
        await start(client, body(problem=ABS))
        await send(client, SHOW)
        await send(client, {"type": "choice", "key": "a"})
        await send(client, {"type": "number", "value": "5"})
        answered = await send(client, {"type": "choice", "key": "b"})
        events = (
            answered
            if "outcome" in completed(answered)
            else await send(client, {"type": "command", "command": "skip_variant"})
        )
    outcome = completed(events)["outcome"]
    assert outcome["solved"] is True
    assert outcome["independenceEligible"] is False
    assert outcome["maxHintLevel"] == 4


async def test_a_lesson_without_a_solution_has_nothing_to_show(settings):
    app, _, _ = gateway(settings, decide=[], explains=[GOOD], light=True)
    async with client_for(app) as client:
        await start(client, body(problem=ABS))  # 没有备课：课没备好，开场就如实说明并结束
        events = await send(client, SHOW)
    assert blocks(events)[-1]["markdown"] == explain.GATE_NO_LESSON


# ---------------------------------------------------------------- 一拍一拍地发


async def test_the_beats_arrive_one_by_one_and_leave_the_lesson_result_alone(settings):
    app, model, _ = lesson_gateway(settings, [GOOD])
    async with client_for(app) as client:
        done = await finished_lesson(client)
        inputs = agent_of(app).input_count
        before = _result_of(agent_of(app))
        events = await send(client, SHOW)
    shown = beats_of(events)
    assert [b["say"] for b in shown] == [GIVEN["say"], STEP["say"], CONCLUSION["say"]]
    assert len({b["id"] for b in shown}) == 3
    assert shown[0]["acts"][0] == {
        "do": "card",
        "at": 0,
        "card": "c1",
        "kind": "given",
        "title": "已知",
    }
    assert shown[1]["acts"][1] == {
        "do": "write",
        "at": 0,
        "line": "l2",
        "kind": "formula",
        "content": "|-5|=5",
    }
    names = [name for name, _ in events]
    assert names[0] == "turn_started" and names[-1] == "turn_completed"
    assert names.count("block_completed") == 3 and "block_delta" not in names
    final = completed(events)
    assert final["phase"] == "completed" and final["awaiting"]["kind"] == "none"
    assert "outcome" not in final
    agent = agent_of(app)
    assert _result_of(agent) == before  # 讲题的结果没动：没解出来、答错次数、帮助次数都照旧
    assert agent.input_count == inputs
    assert completed(done)["outcome"]["solved"] is False
    assert len(explain_requests(model)) == 1
    assert agent.explained and len(agent.explanation) == 3


async def test_the_model_is_given_the_verified_solution_and_the_misconceptions_he_hit(settings):
    app, model, _ = lesson_gateway(settings, [GOOD])
    async with client_for(app) as client:
        await finished_lesson(client, answer=MISTAKE)
        await send(client, SHOW)
    text = str(explain_requests(model)[0].messages[1].content)
    assert ABS_PLAN["final_answer"] in text
    assert "想想绝对值的定义" not in text and ABS_PLAN["steps"][0]["hints"][-1] in text
    assert ABS_PLAN["final_hints"][-1] in text
    assert "以为负数的绝对值还是负数" in text  # 他答错时命中的误解
    assert "把“绝对值最小”当成“数最小”" not in text  # 没命中的不提
    assert "不要另找方法" in explain_requests(model)[0].messages[0].content


async def test_after_solving_the_problem_the_board_is_available_too(settings):
    app, _, _ = gateway(
        settings,
        plans=[ABS_PLAN],
        solve="b",
        decide=[decision("p2"), decision("final", move="verify")],
        wrapups=[{"message": "你把绝对值最小当成了数最小。", "variant": "offer"}],
        explains=[GOOD],
    )
    async with client_for(app) as client:
        await start(client, body(problem=ABS, attempt={"kind": "choice", "value": "a"}))
        await send(client, {"type": "number", "value": "5"})
        await send(client, {"type": "choice", "key": "b"})
        done = await send(client, {"type": "command", "command": "skip_variant"})
        events = await send(client, SHOW)
    assert completed(done)["outcome"]["solved"] is True
    assert len(beats_of(events)) == 3 and "outcome" not in completed(events)
    assert agent_of(app).ledger.solved


# ---------------------------------------------------------------- 底线


async def test_a_beat_with_a_wrong_calculation_is_dropped_and_the_rest_stay(settings):
    wrong = {
        "say": "把 $80\\times0.8=62$ 算出来。",
        "acts": [add("c9", "step"), put("l9", "80\\times0.8=62", "formula")],
    }
    app, _, _ = lesson_gateway(settings, [{"beats": [GIVEN, wrong, STEP, CONCLUSION]}])
    async with client_for(app) as client:
        await finished_lesson(client)
        events = await send(client, SHOW)
    assert [b["say"] for b in beats_of(events)] == [GIVEN["say"], STEP["say"], CONCLUSION["say"]]


async def test_a_mark_that_points_at_nothing_loses_only_the_mark(settings):
    stray = {"say": "再看这一行。", "acts": [mark("highlight", "l77"), put("l5", "只剩一个")]}
    app, _, _ = lesson_gateway(settings, [{"beats": [GIVEN, stray, CONCLUSION]}])
    async with client_for(app) as client:
        await finished_lesson(client)
        events = await send(client, SHOW)
    second = beats_of(events)[1]
    assert second["say"] == "再看这一行。" and [a["do"] for a in second["acts"]] == ["write"]


async def test_marks_on_the_problem_come_out_in_its_own_words_or_not_at_all(settings):
    marked = {
        "say": "题目要找绝对值最小的数，先看选项 B。",
        "acts": [
            {"do": "mark", "at": 3, "quote": "绝对值最小的数"},
            {"do": "mark", "at": 14, "quote": "B. $\\frac{1}{2}$"},
            {"do": "mark", "at": 14, "quote": "绝对值最大的数"},  # 题目里没有：只丢这个
        ],
    }
    app, _, _ = lesson_gateway(settings, [{"beats": [marked, STEP, CONCLUSION]}], wrong=0)
    async with client_for(app) as client:
        await start(client, body(problem=ABS))
        events = await send(client, SHOW)
        replayed = await send(client, SHOW)
    first = beats_of(events)[0]
    assert first["acts"] == [
        {"do": "mark", "at": 3, "quote": "绝对值最小的数"},
        {"do": "mark", "at": 14, "quote": "$\\frac{1}{2}$", "option": "b"},
    ]
    assert beats_of(replayed)[0]["acts"] == first["acts"]  # 存下来的拍原样重放


async def test_the_model_is_told_to_mark_the_problem_instead_of_copying_it(settings):
    app, model, _ = lesson_gateway(settings, [GOOD], wrong=0)
    async with client_for(app) as client:
        await start(client, body(problem=ABS))
        await send(client, SHOW)
    system = explain_requests(model)[0].messages[0].content
    assert "mark" in system and "不要把已知条件抄到板上" in system


async def test_the_board_starts_from_its_purpose_and_the_purpose_stays_in_the_gateway(settings):
    goal = "讲清：负数的绝对值等于它的相反数"
    app, model, _ = lesson_gateway(settings, [{"goal": goal, **GOOD}], wrong=0)
    async with client_for(app) as client:
        await start(client, body(problem=ABS))
        events = await send(client, SHOW)
    system = explain_requests(model)[0].messages[0].content
    assert "先定讲解的目的" in system and "先写 goal" in system
    assert list(explain.ExplainScript.model_fields)[:2] == ["goal", "beats"]  # 先想目的再写板
    assert [b["say"] for b in beats_of(events)] == [b["say"] for b in GOOD["beats"]]
    assert goal not in json.dumps(events, ensure_ascii=False)  # 目的只让模型先想清楚，不下发


async def test_a_beat_that_corrects_itself_never_reaches_the_student(settings):
    muddled = {"say": "选 C？不对——重新算，应该是 B。", "acts": []}
    app, _, _ = lesson_gateway(settings, [{"beats": [GIVEN, muddled, CONCLUSION]}])
    async with client_for(app) as client:
        await finished_lesson(client)
        events = await send(client, SHOW)
    assert [b["say"] for b in beats_of(events)] == [GIVEN["say"], CONCLUSION["say"]]


async def test_a_conclusion_that_contradicts_the_answer_is_replaced_by_the_programs(settings):
    wrong = {"say": "所以选 C。", "acts": [add("c3", "result", "结论"), put("l3", "选 C")]}
    app, _, _ = lesson_gateway(settings, [{"beats": [GIVEN, STEP, wrong]}])
    async with client_for(app) as client:
        await finished_lesson(client)
        events = await send(client, SHOW)
    shown = beats_of(events)
    assert [b["say"] for b in shown[:2]] == [GIVEN["say"], STEP["say"]]
    last = shown[-1]
    assert last["say"] == f"所以，{ABS_PLAN['final_answer']}。"
    assert [a["do"] for a in last["acts"]] == ["card", "write", "circle"]
    assert last["acts"][1]["content"] == ABS_PLAN["final_answer"]
    assert len(shown) == 3


async def test_a_board_without_any_conclusion_gets_the_programs_conclusion(settings):
    app, _, _ = lesson_gateway(settings, [{"beats": [GIVEN, STEP]}])
    async with client_for(app) as client:
        await finished_lesson(client)
        events = await send(client, SHOW)
    assert beats_of(events)[-1]["acts"][1]["content"] == ABS_PLAN["final_answer"]


async def test_a_conclusion_that_matches_is_not_repeated(settings):
    app, _, _ = lesson_gateway(settings, [GOOD])
    async with client_for(app) as client:
        await finished_lesson(client)
        events = await send(client, SHOW)
    assert len(beats_of(events)) == 3


async def test_the_board_stops_at_the_limit_and_still_ends_with_the_answer(settings):
    many = [{"say": f"第 {i} 句。", "acts": []} for i in range(30)]
    app, _, _ = lesson_gateway(settings, [{"beats": many}])
    async with client_for(app) as client:
        await finished_lesson(client)
        events = await send(client, SHOW)
    shown = beats_of(events)
    assert len(shown) == 25  # 24 拍 + 程序补的结论
    assert shown[-1]["acts"][1]["content"] == ABS_PLAN["final_answer"]


# ---------------------------------------------------------------- 重放和检查点


async def test_asking_again_replays_the_stored_beats_without_the_model(settings):
    app, model, _ = lesson_gateway(settings, [GOOD])
    async with client_for(app) as client:
        await finished_lesson(client)
        first = await send(client, SHOW)
        again = await send(client, SHOW)
    assert [(b["say"], b["acts"]) for b in beats_of(again)] == [
        (b["say"], b["acts"]) for b in beats_of(first)
    ]
    assert len({b["id"] for b in beats_of(first)} & {b["id"] for b in beats_of(again)}) == 0
    assert len(explain_requests(model)) == 1
    assert completed(again)["phase"] == "completed"


async def test_the_stored_board_survives_a_restart_of_the_gateway(settings):
    first, _, _ = lesson_gateway(settings, [GOOD])
    async with client_for(first) as client:
        await finished_lesson(client)
        shown = beats_of(await send(client, SHOW))
    restarted = create_app(settings, router=ModelRouter({}))
    async with client_for(restarted) as client:
        restored = await client.post("/v1/tutor/sessions/s1/restore", json={"problem": ABS})
        assert restored.status_code == 204
        again = beats_of(await send(client, SHOW))
    assert [(b["say"], b["acts"]) for b in again] == [(b["say"], b["acts"]) for b in shown]


async def test_an_old_checkpoint_without_the_board_still_loads(settings):
    app, _, _ = lesson_gateway(settings, [GOOD])
    async with client_for(app) as client:
        await finished_lesson(client)
        saved = agent_of(app).snapshot()
    for name in ("explanation", "explained"):
        saved.pop(name)
    agent = agent_of(app)
    agent.restore(saved)
    assert agent.explanation == [] and agent.explained is False


# ---------------------------------------------------------------- 写不出来：降级的板


def solution_sentences():
    return [h for step in ABS_PLAN["steps"] for h in step["hints"][-1:]] + ABS_PLAN["final_hints"][
        -1:
    ]


async def test_when_the_model_fails_the_board_is_built_from_the_verified_solution(settings):
    app, _, _ = lesson_gateway(settings, [ScriptedReply(fail=RuntimeError("boom"))])
    async with client_for(app) as client:
        await finished_lesson(client)
        events = await send(client, SHOW)
    shown = beats_of(events)
    assert [b["say"] for b in shown[:-1]] == solution_sentences()
    assert [a["do"] for a in shown[0]["acts"]] == ["card", "write", "highlight"]
    assert shown[0]["acts"][0]["title"] == "第 1 步"
    assert shown[-1]["acts"][1]["content"] == ABS_PLAN["final_answer"]
    assert completed(events)["phase"] == "completed"
    assert not agent_of(app).explained  # 降级的板不算讲过，下次再点重新试


async def test_after_a_failure_the_next_try_asks_the_model_again(settings):
    app, model, _ = lesson_gateway(settings, [ScriptedReply(fail=RuntimeError("boom")), GOOD])
    async with client_for(app) as client:
        await finished_lesson(client)
        await send(client, SHOW)
        events = await send(client, SHOW)
    assert [b["say"] for b in beats_of(events)] == [GIVEN["say"], STEP["say"], CONCLUSION["say"]]
    assert len(explain_requests(model)) == 2 and agent_of(app).explained


async def test_without_a_light_model_the_fallback_board_is_shown(settings):
    app, _, _ = gateway(settings, plans=[ABS_PLAN], solve="b", light=False)
    async with client_for(app) as client:
        # 没有教学模型也能走完：降级路线从第一问（选择题）问起，连续答错到上限时程序兜底的询问不调模型
        await finished_lesson(client, answer={"type": "choice", "key": "b"})
        events = await send(client, SHOW)
    shown = beats_of(events)
    assert [b["say"] for b in shown[:-1]] == solution_sentences()
    assert shown[-1]["acts"][1]["content"] == ABS_PLAN["final_answer"]


async def test_a_model_that_writes_nothing_usable_falls_back_too(settings):
    app, _, _ = lesson_gateway(settings, [{"beats": [{"say": ""}, "oops", {"acts": []}]}])
    async with client_for(app) as client:
        await finished_lesson(client)
        events = await send(client, SHOW)
    assert [b["say"] for b in beats_of(events)[:-1]] == solution_sentences()


async def test_an_answer_cut_off_midway_keeps_what_was_sent_and_adds_the_conclusion(settings):
    text = json.dumps(GOOD, ensure_ascii=False)
    cut = text.index('"say": "所以选 B')
    app, _, _ = lesson_gateway(settings, [text[:cut]])
    async with client_for(app) as client:
        await finished_lesson(client)
        events = await send(client, SHOW)
    shown = beats_of(events)
    assert [b["say"] for b in shown[:2]] == [GIVEN["say"], STEP["say"]]
    assert shown[-1]["acts"][1]["content"] == ABS_PLAN["final_answer"]
    assert len(shown) == 3
    assert not agent_of(app).explained


async def test_the_fallback_board_never_exceeds_the_limit_and_keeps_the_answer(settings):
    from aigateway.protocol.problem import Problem
    from aigateway.tutor.authoring import LessonPlan, plan_to_script

    plan = {**ABS_PLAN, "final_hints": [*ABS_PLAN["final_hints"][:-1], "第一句。第二句。" * 20]}
    script = plan_to_script(LessonPlan.model_validate(plan), Problem.model_validate(ABS))
    beats = explain.fallback_beats(script)
    assert len(beats) <= 24
    assert beats[-1]["acts"][1]["content"] == ABS_PLAN["final_answer"]
