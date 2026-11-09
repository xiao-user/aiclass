"""审查反例的行为验收：隔离 SQLite、固定模型输出与显式取消边界。"""

from contextlib import aclosing
from copy import deepcopy
from dataclasses import replace
from fractions import Fraction

import pytest

from aigateway.harness.agent import Finish
from aigateway.ops.context import client_label
from aigateway.protocol.tutor import HintRequestInput
from aigateway.tutor.ledger import Ledger
from aigateway.tutor.reply import Reply

from ..tutor_kit import SHIRT, body, decision, gateway, plan
from .helpers import blocks, client_for, completed
from .test_tutor_agent import agent_of, decide_requests, send, start

# 不命中真实题库，让独立求解是否可用完全由本用例控制。
PROBLEM = {**SHIRT, "id": "integrity-discount", "stem": SHIRT["stem"] + "（请用元作答）"}
ENTRY = {"kind": "number", "value": "102.4", "reportedCorrect": False}


async def test_unreviewed_probe_cannot_confirm_or_exclude_diagnosis(settings):
    app, _, _ = gateway(
        settings,
        plans=[plan(variant=None)],
        solve="160",
        decide=[
            decision(
                "p1",
                diagnosis={
                    "misconception": "m1",
                    "status": "suspected",
                    "support_ids": ["practice-entry"],
                },
            ),
            decision(
                "p2",
                diagnosis={
                    "misconception": "m1",
                    "status": "ruled_out",
                    "support_ids": ["answer:1"],
                },
            ),
            decision("final", move="verify"),
        ],
    )
    async with client_for(app) as client:
        await start(client, body(problem=PROBLEM, attempt=ENTRY))
        await send(client, {"type": "choice", "key": "a"})
        await send(client, {"type": "number", "value": "0.8"})
        done = await send(client, {"type": "number", "value": "160"})
    agent = agent_of(app)
    assert [n["status"] for n in agent.diagnosis] == ["suspected"]
    assert agent.diagnosis_admissions[-1]["reason"] == "reviewed_probe_required"
    assert completed(done)["outcome"]["solved"]
    # 模型的 ruled_out 没被接纳；结果按练习入口的客观错答（102.4 命中 m1）归因，不是确认
    assert completed(done)["outcome"]["diagnosis"] == "把八折用在了售价上，用 128×0.8 去算标价"
    assert agent.current_diagnosis()[0]["status"] == "suspected"


async def test_rejected_diagnosis_never_enters_state_or_retry_context(settings):
    app, model, _ = gateway(
        settings,
        plans=[plan(variant=None)],
        solve="160",
        decide=[
            decision("missing", diagnosis={"misconception": "m1", "status": "confirmed"}),
            decision("p1"),
        ],
    )
    async with client_for(app) as client:
        await start(client, body(problem=PROBLEM, attempt=ENTRY))
    agent = agent_of(app)
    assert agent.diagnosis == []
    assert agent.decisions[0]["source"] == "rejected"
    assert agent.decisions[0]["proposal"]["diagnosis"]["status"] == "confirmed"
    prompt = decide_requests(model)[1].messages[1].content
    assert "你之前的诊断：（还没有）" in prompt
    assert len(decide_requests(model)) == 2


@pytest.mark.parametrize("move", ["socratic", "explain"])
async def test_same_explanation_counts_as_help_regardless_of_move(settings, move):
    app, _, _ = gateway(
        settings,
        plans=[plan(variant=None)],
        solve="160",
        decide=[decision("final", move=move, message="折后价等于标价乘折扣，求标价时用除法。")],
    )
    async with client_for(app) as client:
        await start(client, body(problem=PROBLEM))
        done = await send(client, {"type": "number", "value": "160"})
    outcome = completed(done)["outcome"]
    assert outcome["hintsUsed"] == outcome["maxHintLevel"] == 1
    assert not outcome["independenceEligible"]
    assert len(agent_of(app).help_history.blocks) == 1


async def test_neutral_acknowledgment_is_not_a_hint(settings):
    app, _, _ = gateway(
        settings,
        plans=[plan(variant=None)],
        solve="160",
        decide=[decision("final", move="verify", message="好的。")],
    )
    async with client_for(app) as client:
        await start(client, body(problem=PROBLEM))
        done = await send(client, {"type": "number", "value": "160"})
    outcome = completed(done)["outcome"]
    assert outcome["independenceEligible"] and outcome["hintsUsed"] == 0


async def test_passed_checkpoint_rejected_and_revised_without_repeat(settings):
    app, model, _ = gateway(
        settings,
        plans=[plan(variant=None)],
        solve="160",
        decide=[decision("p1"), decision("p1"), decision("final", move="verify")],
    )
    async with client_for(app) as client:
        await start(client, body(problem=PROBLEM))
        events = await send(client, {"type": "choice", "key": "a"})
    agent = agent_of(app)
    assert agent.ledger.current == "final"
    assert agent.decisions[-2]["source"] == "rejected"
    assert len(decide_requests(model)) == 3
    assert blocks(events)[-1]["markdown"] == agent.script.finals[0].question


@pytest.mark.parametrize(("value", "accepted"), [("5", False), ("4", True)])
async def test_new_question_requires_independent_arithmetic(settings, value, accepted):
    question = {
        "phase": "strategy",
        "question": "$2+2$ 等于多少？",
        "answer": {"kind": "number", "value": value},
        "hints": ["把两个二相加", "用加法计算"],
        "on_correct": "对了。",
    }
    app, _, _ = gateway(
        settings,
        plans=[plan(variant=None)],
        solve="160",
        decide=[decision(question=question), decision("p1")],
    )
    async with client_for(app) as client:
        await start(client, body(problem=PROBLEM))
    agent = agent_of(app)
    assert Fraction(2) + 2 == 4
    assert bool(agent.generated) == accepted
    assert agent.ledger.current == ("adaptive-1" if accepted else "p1")
    if not accepted:
        assert "conflict" in agent.decisions[0]["reason"]


# 2026-11-03～04 网关存档里，被“新问题只认四则运算”拦下的 7 个真实提议
# （docs/reviews/2026-11-05-agent-harness-official/）。前 5 个答案键是对的；后 2 个跟着那道题备课里
# 错误的答案键一起错了。放行后都只是未核验的教学参考：判定不进客观错答，反馈不断言对错。
ARCHIVED_PROPOSALS = [
    {
        "phase": "solve",
        "question": "当 $a=2$，$b=3$ 时，$3a+b$ 的值是多少？",
        "answer": {"kind": "number", "value": "9"},
        "hints": ["把 $a=2$ 代进去：$3a$ 就是 $3\\times2$", "$3a+b=3\\times2+3$，算出来"],
        "mistakes": [{"answer": "18", "feedback": "中间是加号，不是乘。"}],
        "on_correct": "对，$3a+b=9$。",
    },
    {
        "phase": "solve",
        "question": "在数轴上，表示 -2 的点到原点隔了几个单位长度？（填一个数）",
        "answer": {"kind": "number", "value": "2"},
        "hints": ["在数轴上找到 -2 的位置，再找到 0 的位置。", "一段一段数。"],
        "mistakes": [{"answer": "-2", "feedback": "距离是走了多远，不会是负数，再数一数。"}],
        "on_correct": "对，距离数出来是多少就是多少，跟正负号没关系。",
    },
    {
        "phase": "strategy",
        "question": "想一想：小明从家出发沿直线走了 $5$ 米，别管他往哪个方向走，“他走了多远”这个数和方向有关系吗？",
        "answer": {
            "kind": "choice",
            "value": "a",
            "choices": [
                {"key": "a", "text": "没关系，只看走了几米"},
                {"key": "b", "text": "有关系，方向变了距离就变"},
                {"key": "c", "text": "有关系，距离要带正负号"},
            ],
        },
        "hints": ["用生活里“走了多远”来想。", "往东走 5 米和往西走 5 米，路程是不是一样？"],
        "on_correct": "对，“走了多远”就是一个不带正负号的数。",
    },
    {
        "phase": "solve",
        "question": "在数轴上，表示 $-2$ 的点到原点（0 那个点）隔了几个单位长度？",
        "answer": {"kind": "number", "unit": "个单位长度", "value": 2},
        "hints": ["从 0 出发往左走了 2 格的地方。", "隔几格就是从 0 数到那个点要迈几步。"],
        "on_correct": "对，这就是绝对值在数轴上数的东西：离开原点几格。",
    },
    {
        "phase": "solve",
        "question": "如果一个两位数的十位数字是 2，那么十位上这个数字本身表示的数值是多少？",
        "answer": {
            "kind": "choice",
            "value": "a",
            "choices": [
                {"key": "a", "text": "2"},
                {"key": "b", "text": "20"},
                {"key": "c", "text": "200"},
            ],
        },
        "hints": ["十位数字就是写在十位上的那个数字本身。", "数字本身和它的贡献是两回事。"],
        "on_correct": "对，十位数字本身还是 2；而它让整个数多了 20。",
    },
    {
        "phase": "strategy",
        "question": "如果十位上的数字是 2，这个数字表示的实际数值是多少？",
        "answer": {
            "kind": "choice",
            "value": "c",
            "choices": [
                {"key": "a", "text": "2"},
                {"key": "b", "text": "20"},
                {"key": "c", "text": "看 2 具体是几"},
            ],
        },
        "hints": ["十位上的数字 2 表示的就是 2。", "它不是 20。"],
        "on_correct": "对。",
    },
    {
        "phase": "strategy",
        "question": "如果十位上的数字是 2，这个数字本身是多少？它对整个数 23 的贡献是多少？",
        "answer": {
            "kind": "choice",
            "value": "c",
            "choices": [
                {"key": "a", "text": "本身是 2，贡献也是 2"},
                {"key": "b", "text": "本身是 2，贡献是 20"},
                {"key": "c", "text": "本身是 2，贡献是 2（贡献取决于它是十位还是个位）"},
            ],
        },
        "hints": ["数字本身只看它写的是什么。", "十位上的数字要乘以 10 才是它对整个数的贡献。"],
        "on_correct": "对。",
    },
]


@pytest.mark.parametrize("question", ARCHIVED_PROPOSALS, ids=[f"archived-{i}" for i in range(7)])
async def test_archived_teaching_questions_are_admitted_as_unverified_references(
    settings, question
):
    app, _, _ = gateway(
        settings,
        plans=[plan(variant=None)],
        solve="160",
        decide=[decision(question=question), decision("p1")],
    )
    async with client_for(app) as client:
        events = await start(client, body(problem=PROBLEM))
    agent = agent_of(app)
    assert [d["source"] for d in agent.decisions] == ["model"]
    assert agent.generated == 1 and agent.ledger.current == "adaptive-1"
    assert agent.script.step("adaptive-1").assessment.status == "unverified"
    assert blocks(events)[-1]["markdown"] == question["question"]


async def test_answers_to_an_unverified_new_question_never_assert_or_count_objectively(settings):
    app, _, _ = gateway(
        settings,
        plans=[plan(variant=None)],
        solve="160",
        decide=[
            decision(question=ARCHIVED_PROPOSALS[1]),
            decision("adaptive-1"),
            decision("p1"),
        ],
    )
    async with client_for(app) as client:
        await start(client, body(problem=PROBLEM))
        wrong = await send(client, {"type": "number", "value": "-2"})
        right = await send(client, {"type": "number", "value": "2"})
    # 不标对错（不响对错的声音），也没有程序写的固定话：Agent 这里没写回应，只摆出下一问
    for events in (wrong, right):
        assert [b["type"] for b in blocks(events)] == ["question"]
    agent = agent_of(app)
    assert [(e.verdict, e.objective) for e in agent.evidence] == [
        ("incorrect", False),
        ("correct", False),
    ]
    assert agent.ledger.wrong_attempts == 1 and agent.ledger.verified_wrong_attempts == 0


async def test_missing_solver_never_turns_wrong_reference_into_a_grade(settings):
    app, _, _ = gateway(
        settings,
        plans=[
            plan(
                variant=None,
                final_answer="标价是159元",
                answers=[{"kind": "number", "value": "159"}],
            )
        ],
        decide=[decision("final", move="verify"), decision("final", move="verify")],
    )
    async with client_for(app) as client:
        await start(client, body(problem=PROBLEM))
        events = await send(client, {"type": "number", "value": "159"})
    agent = agent_of(app)
    assert Fraction(128) / Fraction(4, 5) == 160
    assert agent.script.assessment.status == "unverified"
    assert agent.evidence[-1].verdict == "unsure"
    assert not agent.ledger.solved and agent.ledger.wrong_attempts == 0
    assert not agent.outcome().evidence_eligible
    assert all(b["type"] not in ("verdict", "feedback") for b in blocks(events))
    assert "答案还不能确认" in blocks(events)[0]["markdown"]
    assert "outcome" not in completed(events)


async def test_cancelled_hint_survives_recovery_and_committed_replay(settings):
    app, _, _ = gateway(
        settings,
        plans=[plan(variant=None)],
        solve="160",
        decide=[decision("final", move="verify")],
    )
    async with client_for(app) as client:
        await start(client, body(problem=PROBLEM))
    service = app.state.container.tutor
    token = client_label.set("dev")
    try:
        async with aclosing(service.send("s1", HintRequestInput(), "help")) as stream:
            async for event in stream:
                if event.event == "block_delta":
                    await service.cancel("s1")
        snapshot = agent_of(app).snapshot()
    finally:
        client_label.reset(token)
    assert snapshot["ledger"]["hints_used"] == 1
    assert len(snapshot["help_history"]["blocks"]) == 1
    assert snapshot["evidence"] == [] and snapshot["ledger"]["current"] == "final"
    # 新服务/Agent 从同一隔离 SQLite 接管；不借用旧对象里的暴露记录。
    recovered, model, _ = gateway(settings)
    async with client_for(recovered) as client:
        done = await send(client, {"type": "number", "value": "160"}, event_id="answer")
        replay = await send(client, {"type": "number", "value": "160"}, event_id="answer")
    outcome = completed(done)["outcome"]
    assert outcome["hintsUsed"] == outcome["maxHintLevel"] == 1
    assert not outcome["independenceEligible"]
    assert completed(done) == completed(replay)
    assert blocks(done) == blocks(replay)
    assert len(agent_of(recovered).help_history.blocks) == 1
    assert not decide_requests(model)


async def test_legacy_checkpoint_cannot_invent_trust_or_independence(settings):
    app, _, _ = gateway(
        settings, plans=[plan(variant=None)], solve="160", decide=[decision("final")]
    )
    async with client_for(app) as client:
        await start(client, body(problem=PROBLEM))
    agent = agent_of(app)
    old = deepcopy(agent.snapshot())
    old.pop("help_history")
    old["script"].pop("answerAssessment")
    old["script"]["uncertain"] = False
    agent.restore(old)
    agent.ledger.solve()
    assert not agent.outcome().evidence_eligible
    assert not agent.outcome().independence_eligible
    assert not agent.help_history.known


@pytest.mark.parametrize(
    ("second", "status", "solved"),
    [("160", "verified", True), ("159", "conflict", False), (None, "unverified", False)],
)
async def test_late_verification_changes_next_turn_without_rejudging_history(
    settings, second, status, solved
):
    import asyncio
    import json

    from aigateway.harness.models import ModelRouter, ScriptedModel, Tier
    from aigateway.main import create_app

    from ..tutor_kit import DECIDE_KEY, PLAN_KEY, SOLVE_KEY

    class GatedSolver(ScriptedModel):
        def __init__(self):
            super().__init__(
                {
                    SOLVE_KEY: [json.dumps({"final_answer": "x", "final_value": second})]
                    if second
                    else []
                }
            )
            self.started = asyncio.Event()
            self.release = asyncio.Event()

        async def stream(self, request):
            self.started.set()
            await self.release.wait()
            async for chunk in super().stream(request):
                yield chunk

    verifier = GatedSolver()
    reasoning = ScriptedModel({PLAN_KEY: [json.dumps(plan(variant=None))]})
    light = ScriptedModel({DECIDE_KEY: [decision("final", move="verify")] * 3})
    app = create_app(
        settings,
        router=ModelRouter(
            {Tier.reasoning: [reasoning], Tier.verify: [verifier], Tier.light: [light]}
        ),
    )
    plans = app.state.container.tutor.deps.plans
    plans._verify_grace_s = 0
    async with client_for(app) as client:
        opening = await start(client, body(problem=PROBLEM))
        await asyncio.wait_for(verifier.started.wait(), 3)
        before = await send(client, {"type": "number", "value": "160"})
        agent = agent_of(app)
        assert not agent.ledger.solved and agent.evidence[-1].verdict == "unsure"
        verifier.release.set()
        await asyncio.wait_for(plans.settle(), 3)
        after = await send(client, {"type": "number", "value": "160"})
    assert agent.script.assessment.status == status
    assert agent.ledger.solved is solved
    assert agent.evidence[0].verdict == "unsure"
    assert len(verifier.requests) == 1
    assert "outcome" not in completed(opening) and "outcome" not in completed(before)
    if solved:
        assert completed(after)["outcome"]["evidenceEligible"]
    else:
        assert "outcome" not in completed(after)
        assert agent.ledger.wrong_attempts == 0


async def test_variant_does_not_inherit_original_answer_trust(settings):
    app, _, _ = gateway(
        settings, plans=[plan()], solve="160", decide=[decision("final", move="verify")]
    )
    async with client_for(app) as client:
        await start(client, body(problem=PROBLEM))
        await send(client, {"type": "number", "value": "160"})
        events = await send(client, {"type": "number", "value": "200"})
    outcome = completed(events)["outcome"]
    assert outcome["evidenceEligible"]
    assert not outcome["variantOutcome"]["evidenceEligible"]
    assert outcome["variantOutcome"]["wrongAttempts"] == 0
    assert "correct" not in outcome["variantOutcome"]
    assert all(b["type"] not in ("verdict", "feedback") for b in blocks(events))
    assert "还不能确认" in blocks(events)[0]["markdown"]


async def test_cancelled_corrective_feedback_is_help_without_unlocking_hint_ladder(settings):
    from aigateway.protocol.tutor import ChoiceInput

    # 独立可核验的小问保留原有“帮助已可能送达”的取消边界。2026-11-05 起纠错的话不再是反馈卡片：
    # Agent 没写回应时补上的备课反馈是一段老师的话（文字块），同样按帮助记账。
    lesson = plan(variant=None)
    lesson["steps"][0].update(
        question="计算 2+3 的值。",
        answer={
            "kind": "choice",
            "value": "a",
            "choices": [{"key": "a", "text": "5"}, {"key": "b", "text": "4"}],
        },
        mistakes=[{"answer": "b", "feedback": "加法表示把两部分合在一起。", "misconception": "m2"}],
    )
    app, _, _ = gateway(settings, plans=[lesson], solve="160", decide=[decision("p1")])
    async with client_for(app) as client:
        await start(client, body(problem=PROBLEM))
    service = app.state.container.tutor
    token = client_label.set("dev")
    try:
        async with aclosing(service.send("s1", ChoiceInput(key="b"), "wrong")) as source:
            async for event in source:
                if (
                    event.event == "block_completed"
                    and event.block.type == "text"
                    and event.block.markdown == "加法表示把两部分合在一起。"
                ):
                    await service.cancel("s1")
        agent = agent_of(app)
        assert agent.ledger.wrong_attempts == 0 and agent.evidence == []
        assert agent.ledger.hints_used == 1 and agent.ledger.max_hint_level == 1
        assert agent.ledger.record("p1").hint_level == 0
    finally:
        client_label.reset(token)
    async with client_for(app) as client:
        await send(client, {"type": "command", "command": "i_solved_it"})
        done = await send(client, {"type": "number", "value": "160"})
    assert not completed(done)["outcome"]["independenceEligible"]


@pytest.mark.parametrize(
    ("field", "value"),
    [
        ("phase", "understand"),
        ("awaiting", {"kind": "none"}),
        ("awaiting", {"kind": "choice", "choices": [{"key": "x", "text": "不存在"}]}),
        ("hint", {"available": False}),
        ("progress", {"done": 3, "total": 3}),
    ],
)
async def test_runner_rejects_waiting_state_that_disagrees_with_checkpoint(
    settings, monkeypatch, field, value
):
    app, _, _ = gateway(
        settings,
        plans=[plan(variant=None)],
        solve="160",
        decide=[decision("p1"), decision("final", move="verify")],
    )
    async with client_for(app) as client:
        await start(client, body(problem=PROBLEM))
    agent = agent_of(app)
    before, original, mutations = deepcopy(agent.snapshot()), agent.execute, []

    async def corrupt(run):
        async with aclosing(original(run)) as signals:
            async for signal in signals:
                if isinstance(signal, Finish):
                    assert field not in signal.result or signal.result[field] != value
                    mutations.append(signal)
                    yield replace(signal, result={**signal.result, field: value})
                else:
                    yield signal

    monkeypatch.setattr(agent, "execute", corrupt)
    async with client_for(app) as client:
        events = await send(client, {"type": "choice", "key": "a"}, event_id="bad-view")
    assert mutations and all(name != "turn_completed" for name, _ in events)
    saved = app.state.container.tasks.tasks.load(agent.owner, agent.id, agent.definition)
    assert saved["evidence"] == before["evidence"] == agent.snapshot()["evidence"]
    assert saved["ledger"]["current"] == before["ledger"]["current"] == agent.ledger.current
    assert not Ledger.model_validate(saved["ledger"]).completed


async def test_first_completion_missing_outcome_rolls_back_and_can_be_retried(
    settings, monkeypatch
):
    app, _, _ = gateway(
        settings,
        plans=[plan(variant=None)],
        solve="160",
        decide=[decision("final", move="verify")],
        wrapups=[{}, {}],
    )
    async with client_for(app) as client:
        await start(client, body(problem=PROBLEM))
    agent, original_finishes = agent_of(app), []
    original = agent.execute

    async def corrupt(run):
        async with aclosing(original(run)) as signals:
            async for signal in signals:
                if isinstance(signal, Finish) and signal.completed:
                    original_finishes.append(signal)
                    yield replace(signal, result={**signal.result, "outcome": None})
                else:
                    yield signal

    monkeypatch.setattr(agent, "execute", corrupt)
    async with client_for(app) as client:
        events = await send(client, {"type": "number", "value": "160"}, event_id="finish")
    saved = app.state.container.tasks.tasks.load(agent.owner, agent.id, agent.definition)
    assert original_finishes[0].result["outcome"]["solved"]
    assert all(name != "turn_completed" for name, _ in events)
    assert not agent.ledger.completed and not Ledger.model_validate(saved["ledger"]).completed
    assert not agent.ledger.solved and not saved["ledger"]["solved"]
    assert saved["evidence"] == agent.evidence == []
    monkeypatch.setattr(agent, "execute", original)
    async with client_for(app) as client:
        retried = await send(client, {"type": "number", "value": "160"}, event_id="finish")
    assert completed(retried)["outcome"]["solved"] and agent.ledger.completed


async def test_completed_followup_without_new_outcome_survives_restart(settings):
    app, _, _ = gateway(
        settings,
        plans=[plan(variant=None)],
        solve="160",
        decide=[decision("final", move="verify")],
        wrapups=[{}],
    )
    async with client_for(app) as client:
        await start(client, body(problem=PROBLEM))
        done = await send(client, {"type": "number", "value": "160"})
    assert completed(done)["outcome"]["solved"]
    recovered, model, _ = gateway(settings)
    async with client_for(recovered) as client:
        followup = await send(client, {"type": "text", "text": "谢谢"}, event_id="after-done")
        replay = await send(client, {"type": "text", "text": "谢谢"}, event_id="after-done")
    assert completed(followup) == completed(replay)
    assert blocks(followup) == blocks(replay)
    assert completed(followup)["phase"] == "completed"
    assert not completed(followup).get("outcome") and not model.requests
    assert agent_of(recovered).ledger.completed


async def test_hint_projection_uses_reply_time_and_old_checkpoints_can_recover(
    settings, monkeypatch, clock
):
    app, _, _ = gateway(settings, plans=[plan(variant=None)], decide=[decision("p1")])
    async with client_for(app) as client:
        await start(client, body(problem=PROBLEM))
    agent = agent_of(app)
    old = deepcopy(agent.snapshot())
    old.pop("reply_at")
    agent.restore(old)
    assert agent.reply_at is None
    monkeypatch.setattr(agent.deps, "now", clock)
    record = agent.ledger.record(agent.ledger.current)
    record.hint_level, record.last_hint_at = 1, clock()
    clock.advance(59.5)
    result = Reply(agent, "正在思考…").complete()[-1].to_wire()
    checkpoint = agent.snapshot()
    assert result["hint"]["unlockAfterSeconds"] == 1
    clock.advance(1)
    assert agent.hint_state.available  # 时钟越过解锁边界，不应误拒刚产出的合法回复。
    assert agent.verify(result, checkpoint, False)
    result["hint"]["available"] = True
    assert not agent.verify(result, checkpoint, False)
