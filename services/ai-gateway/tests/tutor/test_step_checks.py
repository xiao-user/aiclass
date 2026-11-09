"""教学检查点的备课后独立核验（docs/tech/ai-gateway.md 5.6、learning-agent-runtime.md 第 9 节）。

脚本假模型按系统指令分流：备课 PLAN_KEY、原题第二意见 SOLVE_KEY、检查点核验 STEP_KEY。
覆盖：一致、不一致、失败、超时、迟到（从下一回合起生效、不重判）、旧缓存、重启、不拖慢开场、不进备课进度。
"""

from __future__ import annotations

import asyncio
import json
import time
from dataclasses import replace

import pytest

from aigateway.bank import Reference
from aigateway.harness import Harness
from aigateway.harness.models import ModelRouter, ScriptedModel, ScriptedReply, Tier
from aigateway.harness.tools import MATH_TOOLS, ToolRegistry
from aigateway.main import create_app
from aigateway.ops import ReviewLog
from aigateway.protocol.problem import Problem
from aigateway.tutor import planning
from aigateway.tutor.assessment import AnswerAssessment
from aigateway.tutor.authoring import (
    STEP_SOLVER_SOURCE,
    LessonPlan,
    PlannedStep,
    checkable,
    checkpoint,
    plan_to_script,
    step_solution_assessment,
)
from aigateway.tutor.planning import PlanCache, PlanService, plan_key
from aigateway.tutor.script import TutorScript, checkpoint_fingerprint, with_checkpoint_assessments

from ..api.helpers import blocks, client_for
from ..api.test_tutor_agent import agent_of, send, start
from ..tutor_kit import DECIDE_KEY, PLAN_KEY, SHIRT, SHIRT_PLAN, SOLVE_KEY, body, decision

STEP_KEY = "解题路上的一问"
# 不命中真实题库：独立求解、检查点核验是否可用完全由本文件控制
PROBLEM_JSON = {**SHIRT, "id": "step-checks", "stem": SHIRT["stem"] + "（用元作答）"}
PROBLEM = Problem.model_validate(PROBLEM_JSON)
FIRST = "打八折是按标价的多少来卖？"
SECOND = "设标价为 $x$ 元，八折后的售价用 $x$ 怎么表示？写出 $x$ 前面的系数。"


def step_reply(answer: str | ScriptedReply) -> str | ScriptedReply:
    if isinstance(answer, ScriptedReply):
        return answer
    return json.dumps({"conclusion": "我的结论", "answer": answer}, ensure_ascii=False)


class Routed:
    """包住脚本假模型：检查点核验这一路可以先扣住（模拟迟到）、逐次慢下来（模拟超时），
    并记下同时在跑的最多几个；原题第二意见这一路可以整体慢下来。"""

    def __init__(
        self,
        inner: ScriptedModel,
        *,
        step_delays: tuple[float, ...] = (),
        solve_delay: float = 0.0,
        held: bool = False,
    ) -> None:
        self.inner = inner
        self.name = inner.name
        self._step_delays = list(step_delays)
        self._solve_delay = solve_delay
        self.gate = asyncio.Event()
        if not held:
            self.gate.set()
        self.running = 0
        self.most = 0

    async def stream(self, request):
        system = str(request.messages[0].content)
        if STEP_KEY not in system:
            if SOLVE_KEY in system and self._solve_delay:
                await asyncio.sleep(self._solve_delay)
            async for chunk in self.inner.stream(request):
                yield chunk
            return
        self.running += 1
        self.most = max(self.most, self.running)
        try:
            await self.gate.wait()
            iterator = self.inner.stream(request).__aiter__()
            first = await anext(iterator)  # 先取走这一次的回复：被掐断的那次不会占用下一次的
            await asyncio.sleep(self._step_delays.pop(0) if self._step_delays else 0)
            yield first
            async for chunk in iterator:
                yield chunk
        finally:
            self.running -= 1


def models(plans=(SHIRT_PLAN,), steps=(), solve="160", **routing) -> Routed:
    return Routed(
        ScriptedModel(
            {
                PLAN_KEY: [json.dumps(p, ensure_ascii=False) for p in plans],
                SOLVE_KEY: [
                    json.dumps({"final_answer": "答案", "final_value": solve}, ensure_ascii=False)
                    for _ in plans
                ],
                STEP_KEY: [step_reply(s) for s in steps],
            },
            name="test:reasoning",
        ),
        **routing,
    )


def build(tmp_path, *, steps=(), grace_s=20.0, timeout_s=60.0, reference=False, **routing):
    model = models(steps=steps, **routing)
    review = ReviewLog(tmp_path / "review.jsonl")
    service = PlanService(
        harness=Harness(ModelRouter({Tier.reasoning: [model]}), ToolRegistry(MATH_TOOLS)),
        catalog="",
        cache=PlanCache(tmp_path / "plans"),
        review=review,
        verify_grace_s=grace_s,
        verify_reference=reference,
        verify_steps=True,
        step_check_timeout_s=timeout_s,
    )
    return service, model, review


def step_requests(model: Routed) -> list[str]:
    return [
        str(r.messages[1].content)
        for r in model.inner.requests
        if STEP_KEY in str(r.messages[0].content)
    ]


def asked(model: Routed, key: str) -> int:
    return sum(key in str(r.messages[0].content) for r in model.inner.requests)


def teaching(service: PlanService) -> list[tuple[str, str, str, str]]:
    """新会话会拿到的教学检查点：(ID, 提问, 核验状态, 依据)。"""
    cached = service.peek(PROBLEM, "grade7")
    assert cached is not None
    script = plan_to_script(cached.plan, PROBLEM, checked=cached.checks)
    return [
        (s.id, s.question.splitlines()[0], s.assessment.status, s.assessment.source)
        for s in script.teaching
    ]


# ---------------------------------------------------------------- 一致 / 不一致 / 失败 / 超时


async def test_checkpoints_an_independent_answer_agrees_with_are_verified(tmp_path):
    service, model, review = build(tmp_path, steps=["a", "4/5"])
    await service.ensure(PROBLEM, "grade7")
    await service.settle()
    assert teaching(service) == [
        ("p1", FIRST, "verified", STEP_SOLVER_SOURCE),
        ("p2", SECOND, "verified", STEP_SOLVER_SOURCE),
    ]
    assert service.stats()["step_checks"] == {"verified": 2} and review.recent() == []
    # 每个检查点一次调用，一个接一个；只看得到题目和这一问（选项照给），看不到答案键、提示和反馈
    first, second = step_requests(model)
    assert model.most == 1
    assert FIRST in first and "a. 标价的 80%" in first and "八折就是十分之八" not in first
    assert SECOND in second and "0.8" not in second  # 答案键 0.8 只在提示和答对的话里出现过


@pytest.mark.parametrize("answer", ["b", "none"])
async def test_a_checkpoint_the_independent_answer_disagrees_with_is_not_used(tmp_path, answer):
    service, _, review = build(tmp_path, steps=[answer, "0.8"])
    await service.ensure(PROBLEM, "grade7")
    await service.settle()
    # 冲突的那一问新会话里不出（后面的 ID 顺延），对上的照常核验
    assert teaching(service) == [("p1", SECOND, "verified", STEP_SOLVER_SOURCE)]
    statuses = sorted(a.status for a in service.peek(PROBLEM, "grade7").checks.values())
    assert statuses == ["conflict", "verified"]
    assert service.stats()["step_checks"] == {"conflict": 1, "verified": 1}
    item = review.recent()[0]
    assert item["kind"] == "checkpoint_conflict" and item["solve"] == answer
    assert FIRST in item["question"] and item["answer"] == {"choices": ["a"]}


async def test_a_failed_or_unreadable_check_leaves_the_checkpoint_unverified(tmp_path):
    service, model, review = build(
        tmp_path, steps=[ScriptedReply(fail=RuntimeError("provider down")), "大约是八成"]
    )
    await service.ensure(PROBLEM, "grade7")
    await service.settle()
    assert service.peek(PROBLEM, "grade7").checks == {}
    assert [status for _, _, status, _ in teaching(service)] == ["unverified", "unverified"]
    assert service.stats()["step_checks"] == {"no_result": 2} and review.recent() == []
    assert len(step_requests(model)) == 2  # 第一个失败了，第二个照样核验


async def test_a_check_that_takes_too_long_is_given_up_and_the_next_one_still_runs(tmp_path):
    service, _, _ = build(tmp_path, steps=["a", "0.8"], step_delays=(5.0, 0.0), timeout_s=0.1)
    began = time.perf_counter()
    await service.ensure(PROBLEM, "grade7")
    await service.settle()
    assert time.perf_counter() - began < 3
    assert teaching(service) == [
        ("p1", FIRST, "unverified", "outside_calculation_scope"),
        ("p2", SECOND, "verified", STEP_SOLVER_SOURCE),
    ]
    assert service.stats()["step_checks"] == {"no_result": 1, "verified": 1}


# ---------------------------------------------------------------- 学生不多等


async def test_checks_never_hold_up_the_lesson(tmp_path):
    service, model, _ = build(tmp_path, steps=["a", "0.8"], held=True)
    prepared = await asyncio.wait_for(service.ensure(PROBLEM, "grade7"), 2)
    # 学生拿到备课的时候核验还没回来：开场不等它
    assert prepared.checks == {} and step_requests(model) == []
    assert len(service._late) == 1
    model.gate.set()
    await service.settle()
    assert len(service.peek(PROBLEM, "grade7").checks) == 2


async def test_checks_are_not_part_of_the_preparation_progress_the_student_sees(tmp_path):
    # 题库题：交付后还要等标准答案核对的宽限期，核验正好在这段时间里跑（备课进度还开着）
    service, _, _ = build(tmp_path, steps=["a", "0.8"], reference=True, solve_delay=0.3)
    task = service.ensure(PROBLEM, "grade7", Reference(kind="number", value="160"))
    seen: list[str] = []

    async def watch():
        async for event in service.progress(task):
            seen.append(event.skill)

    watcher = asyncio.create_task(watch())
    await task
    await watcher
    await service.settle()
    assert "problem.solve" in seen and "problem.solve_step" not in seen
    assert len(service.peek(PROBLEM, "grade7").checks) == 2  # 核验确实跑了


@pytest.mark.parametrize(
    ("solve_delay", "step_delays"),
    [(0.3, ()), (0.15, (0.3, 0.3))],
    ids=["answer-check-after-checkpoint-checks", "checkpoint-checks-after-answer-check"],
)
async def test_the_two_kinds_of_late_results_do_not_overwrite_each_other(
    tmp_path, solve_delay, step_delays
):
    service, _, _ = build(
        tmp_path,
        steps=["a", "0.8"],
        grace_s=0.05,
        solve_delay=solve_delay,
        step_delays=step_delays,
    )
    await service.ensure(PROBLEM, "grade7")
    await service.settle()
    cached = service.peek(PROBLEM, "grade7")
    assert cached.assessment.status == "verified" and not cached.uncertain
    assert len(cached.checks) == 2


# ---------------------------------------------------------------- 缓存


async def test_check_results_are_cached_with_the_plan_and_survive_a_restart(tmp_path):
    service, _, _ = build(tmp_path, steps=["a", "0.8"])
    await service.ensure(PROBLEM, "grade7")
    await service.settle()
    restarted, model, _ = build(tmp_path)
    prepared = await restarted.ensure(PROBLEM, "grade7")
    assert len(prepared.checks) == 2 and model.inner.requests == []


async def test_plans_cached_before_checkpoint_checks_are_prepared_and_checked_again(
    tmp_path, monkeypatch
):
    with monkeypatch.context() as patch:
        patch.setattr(planning, "PLAN_VERSION", "11")
        old_key = plan_key(PROBLEM, "grade7")
    old = tmp_path / "plans" / f"{old_key}.json"
    old.parent.mkdir(parents=True)
    old.write_text(
        json.dumps(
            {
                "v": "11",
                "t": time.time(),
                "uncertain": False,
                "assessment": {"status": "verified", "source": "independent_solver_agreement"},
                "plan": SHIRT_PLAN,
            },
            ensure_ascii=False,
        ),
        "utf-8",
    )
    service, model, _ = build(tmp_path, steps=["a", "0.8"])
    assert not old.exists()  # 启动时清掉旧版本的缓存
    await service.ensure(PROBLEM, "grade7")
    await service.settle()
    assert asked(model, PLAN_KEY) == 1 and len(step_requests(model)) == 2
    assert [status for _, _, status, _ in teaching(service)] == ["verified", "verified"]


async def test_switched_off_by_default_so_evals_and_unit_tests_spend_nothing(tmp_path):
    model = models(steps=["a", "0.8"])
    service = PlanService(
        harness=Harness(ModelRouter({Tier.reasoning: [model]}), ToolRegistry(MATH_TOOLS)),
        catalog="",
        cache=PlanCache(tmp_path / "plans"),
        review=ReviewLog(None),
    )
    await service.ensure(PROBLEM, "grade7")
    await service.settle()
    assert step_requests(model) == [] and service.stats()["step_checks"] == {}


# ---------------------------------------------------------------- 比对规则和对回脚本


def shirt_script() -> TutorScript:
    return plan_to_script(LessonPlan.model_validate(SHIRT_PLAN), PROBLEM)


def test_independent_answers_are_compared_with_the_rules_used_for_students():
    choice, number = shirt_script().teaching

    def status(step, answer):
        found = step_solution_assessment(step, answer)
        return None if found is None else found.status

    assert [status(choice, a) for a in ("a", "A.", "标价的 80%", "b", "none", "第一个")] == [
        "verified",
        "verified",
        "verified",  # 写的是选项内容
        "conflict",
        "conflict",  # 没有一个选项对
        None,
    ]
    assert [status(number, a) for a in ("0.8", "4/5", "0.8元", "0.2", "八折", "")] == [
        "verified",
        "verified",
        "verified",
        "conflict",
        None,
        None,
    ]
    expression = checkpoint(
        "p9",
        PlannedStep.model_validate(
            {
                "phase": "solve",
                "question": "把 1.3 写成分数",
                "answer": {"kind": "expression", "value": "13/10"},
                "hints": ["看小数点后有几位", "1.3 是十分之十三"],
                "on_correct": "对",
            }
        ),
    )
    assert [status(expression, a) for a in ("1.3", "13/10", "7/5")] == [
        "verified",
        "verified",
        "conflict",
    ]


def test_text_answers_and_settled_checkpoints_are_not_sent_for_a_check():
    words = checkpoint(
        "p9",
        PlannedStep.model_validate(
            {
                "phase": "strategy",
                "question": "用自己的话说说八折是什么意思",
                "answer": {"kind": "text", "value": "80%|十分之八"},
                "hints": ["想想折扣", "八折就是十分之八"],
                "on_correct": "对",
            }
        ),
    )
    arithmetic = checkpoint(
        "p8",
        PlannedStep.model_validate(
            {
                "phase": "solve",
                "question": "计算 4+3 的值。",
                "answer": {"kind": "number", "value": "7"},
                "hints": ["数一数", "4 再加 3"],
                "on_correct": "对",
            }
        ),
    )
    script = shirt_script()
    assert arithmetic.assessment.status == "verified"  # 四则运算已经精确核验过
    assert [checkable(s) for s in (*script.steps, words, arithmetic)] == [
        True,
        True,
        False,  # 原题最终核对另有核验
        False,
        False,
    ]


def test_checks_find_their_checkpoint_by_content_in_a_restored_session():
    script = shirt_script()
    restored = TutorScript.from_json(json.loads(json.dumps(script.to_json())))
    assert [checkpoint_fingerprint(s) for s in restored.steps] == [
        checkpoint_fingerprint(s) for s in script.steps
    ]
    arithmetic = checkpoint(
        "p3",
        PlannedStep.model_validate(
            {
                "phase": "solve",
                "question": "计算 4+3 的值。",
                "answer": {"kind": "number", "value": "7"},
                "hints": ["数一数", "4 再加 3"],
                "on_correct": "对",
            }
        ),
    )
    generated = replace(restored.teaching[0], id="adaptive-1")
    session = replace(restored, steps=[*restored.teaching, arithmetic, generated, *restored.finals])
    wrong = AnswerAssessment(status="conflict", source=STEP_SOLVER_SOURCE)
    checks = {checkpoint_fingerprint(s): wrong for s in session.steps}
    updated = with_checkpoint_assessments(session, checks)
    # 只改仍未核验的备课检查点：四则运算的结论、AI 现出的小问题、原题最终核对都不动
    assert [(s.id, s.assessment.status) for s in updated.steps] == [
        ("p1", "conflict"),
        ("p2", "conflict"),
        ("p3", "verified"),
        ("adaptive-1", "unverified"),
        ("final", "unverified"),
    ]
    assert with_checkpoint_assessments(session, {}) is session


# ---------------------------------------------------------------- 进行中的会话


def step_gateway(settings, *, decide, steps):
    """真实 Runner / SSE / SQLite 的网关；检查点核验先扣住，由用例决定什么时候放行。"""
    config = settings.model_copy(update={"plan_verify_steps": True})
    light = ScriptedModel(
        {DECIDE_KEY: [d if isinstance(d, str) else json.dumps(d) for d in decide]},
        name="test:light",
    )
    reasoning = models(steps=steps, held=True)
    app = create_app(config, router=ModelRouter({Tier.light: [light], Tier.reasoning: [reasoning]}))
    return app, reasoning


async def test_a_late_check_counts_from_the_next_turn_and_never_regrades_earlier_answers(
    settings,
):
    app, reasoning = step_gateway(
        settings,
        decide=[decision("p1"), decision("p2"), decision("p2")],
        steps=["a", "0.8"],
    )
    async with client_for(app) as client:
        await start(client, body(problem=PROBLEM_JSON))
        early = await send(client, {"type": "choice", "key": "a"})  # 核验还没回来
        reasoning.gate.set()
        await app.state.container.tutor.plans.settle()
        late = await send(client, {"type": "number", "value": "0.2"})
    # 还没核验：不标对错（不响）；核验过：对错标在作答上（客户端据此放声音），再补上备课写好的话
    assert all(b["type"] not in ("verdict", "feedback") for b in blocks(early))
    assert blocks(late)[0]["type"] == "verdict" and blocks(late)[0]["verdict"] == "incorrect"
    assert blocks(late)[1]["type"] == "text"
    agent = agent_of(app)
    # 先前那次作答保持当时的判断依据，不重判；之后的作答有核验依据，计入对外的答错次数
    assert [
        (e.resource_id, e.verdict, e.reference_assessment.status, e.objective)
        for e in agent.evidence
    ] == [("p1", "correct", "unverified", False), ("p2", "incorrect", "verified", True)]
    assert agent.ledger.verified_wrong_attempts == 1
    assert agent.script.step("p1").assessment.status == "verified"
    saved = agent.snapshot()["script"]["steps"][0]["answerAssessment"]
    assert saved == {"status": "verified", "source": STEP_SOLVER_SOURCE, "version": "1"}


async def test_a_checkpoint_found_wrong_after_it_was_shown_is_neither_graded_nor_offered_again(
    settings,
):
    app, reasoning = step_gateway(
        settings,
        decide=[decision("p1"), decision("p2"), decision("p1")],
        steps=["b", "0.8"],
    )
    async with client_for(app) as client:
        await start(client, body(problem=PROBLEM_JSON))
        reasoning.gate.set()
        await app.state.container.tutor.plans.settle()
        answered = await send(client, {"type": "choice", "key": "a"})
        await start(client, body("s2", problem=PROBLEM_JSON))
    # 参考有冲突：不判对错，也不把“参考有冲突”这种内部状态说给学生（告诉的是 Agent）
    assert all(b["type"] not in ("verdict", "feedback") for b in blocks(answered))
    assert not any("参考有冲突" in b.get("markdown", "") for b in blocks(answered))
    agent = agent_of(app)
    assert [(e.verdict, e.objective) for e in agent.evidence] == [("unsure", False)]
    assert agent.selectable("p1") is None and agent.ledger.current == "p2"
    # 之后开始的会话里没有这一问
    fresh = agent_of(app, "s2")
    assert [s.question.splitlines()[0] for s in fresh.script.teaching] == [SECOND]
    assert fresh.script.teaching[0].assessment.status == "verified"
