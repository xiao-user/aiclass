"""Current-task correctness, with synthetic problems and no student data/API calls."""

import json
import sqlite3
from contextlib import aclosing

import pytest

from aigateway.bank import BankEntry, LocalQuestionBank
from aigateway.harness.models import ModelRouter, ScriptedModel, Tier
from aigateway.main import create_app
from aigateway.ops.context import client_label
from aigateway.protocol.base import AwaitingKind, TutorPhase
from aigateway.protocol.problem import Problem, ProblemFigure
from aigateway.protocol.tutor import AwaitingInput, NumberInput
from aigateway.tutor.answers import NumberAnswer
from aigateway.tutor.script import ScriptStep, ScriptSummary, ScriptVariant, TutorScript

from .helpers import blocks, client_for, completed
from .test_tutor_api import start_body, turn

ORIGINAL = Problem(
    id="focus-original", stem="原题：计算 2+3。", figures=[ProblemFigure(id="original-figure")]
)
VARIANT = Problem(
    id="focus-variant", stem="同类题：计算 3+4。", figures=[ProblemFigure(id="variant-figure")]
)
SCRIPT = TutorScript(
    intro=[],
    steps=[
        ScriptStep(
            id="final",
            phase=TutorPhase.answer,
            ask=[{"type": "question", "markdown": "结果是多少？"}],
            awaiting=AwaitingInput(kind=AwaitingKind.number),
            accept=NumberAnswer(5.0),
        )
    ],
    summary=ScriptSummary("加法", ["根据加法计算"], final_answer="5"),
    variant=ScriptVariant(
        VARIANT,
        ScriptStep(
            id="variant",
            phase=TutorPhase.variant,
            ask=[{"type": "question", "markdown": "结果是多少？"}],
            awaiting=AwaitingInput(kind=AwaitingKind.number),
            accept=NumberAnswer(7.0),
            hints=["分别数出两个部分", "合并两个部分"],
        ),
        final_answer="7",
    ),
)


def gateway(settings, replies=()):
    model = ScriptedModel(list(replies))
    app = create_app(settings, router=ModelRouter({Tier.light: [model]} if replies else {}))
    service = app.state.container.tutor
    service._bank = LocalQuestionBank([BankEntry(ORIGINAL, script=SCRIPT)])
    return app, model


async def enter_variant(client):
    await client.post("/v1/tutor/sessions", json=start_body(problem=ORIGINAL.to_wire()))
    result = await turn(client, "s1", {"type": "number", "value": "5"})
    assert completed(result)["phase"] == "variant"
    return result


async def test_full_calculation_answers_variant_without_any_model(settings):
    app, model = gateway(settings)
    async with client_for(app) as client:
        await enter_variant(client)
        result = completed(await turn(client, "s1", {"type": "text", "text": "3+4=7"}))
    assert result["phase"] == "completed"
    assert result["outcome"]["solved"]
    assert result["outcome"]["variantOutcome"]["correct"]
    assert result["outcome"]["wrongAttempts"] == 0 and not model.requests
    session = app.state.container.tutor.sessions.get("s1")
    assert session.conversation_focus_id == "variant:focus-variant"
    history = str(session.conversation)
    assert "2+3" not in history and "3+4" in history


async def test_bad_equation_does_not_pass_from_matching_last_digit(settings):
    app, _ = gateway(settings)
    async with client_for(app) as client:
        await enter_variant(client)
        wrong = completed(await turn(client, "s1", {"type": "text", "text": "1+1=7"}))
        assert wrong["phase"] == "variant" and wrong.get("outcome") is None
        right = completed(await turn(client, "s1", {"type": "text", "text": "3+4=7"}))
    assert right["outcome"]["variantOutcome"]["wrongAttempts"] == 1
    assert right["outcome"]["wrongAttempts"] == 0


async def test_variant_rephrase_uses_only_current_problem_and_memory(settings, monkeypatch):
    app, model = gateway(settings, ['<block type="text">先看这道同类题的两个加数。</block>'])
    seen = []
    monkeypatch.setattr(
        app.state.container.tutor.plans,
        "figure_data",
        lambda problem: seen.append(problem.id) or (),
    )
    async with client_for(app) as client:
        await enter_variant(client)
        response = await turn(client, "s1", {"type": "command", "command": "rephrase"})
    prompt = str(model.requests[-1].messages)
    assert "3+4" in prompt and "2+3" not in prompt
    assert "variant:focus-variant" in prompt and seen == [VARIANT.id]
    assert completed(response)["phase"] == "variant"
    assert any("同类题" in block.get("markdown", "") for block in blocks(response))


@pytest.mark.parametrize(
    "verdict,confidence,complete", [("correct", 0.95, True), ("uncertain", 0.9, False)]
)
async def test_natural_answer_is_judged_against_variant_not_original(
    settings, verdict, confidence, complete
):
    app, model = gateway(
        settings,
        [json.dumps({"verdict": verdict, "confidence": confidence, "feedback": "检查当前计算。"})],
    )
    async with client_for(app) as client:
        await enter_variant(client)
        result = completed(
            await turn(client, "s1", {"type": "text", "text": "把三个和四个合起来是七个"})
        )
    prompt = str(model.requests[-1].messages)
    assert "3+4" in prompt and "2+3" not in prompt
    assert "内部判定参考" in prompt and "7" in prompt
    assert (result["phase"] == "completed") is complete
    if not complete:
        assert result.get("outcome") is None
        assert (
            app.state.container.tutor.sessions.get("s1").engine.export_state()["variant_attempts"]
            == 0
        )


async def test_legacy_variant_checkpoint_does_not_reuse_ambiguous_original_memory(settings):
    app, _ = gateway(settings)
    async with client_for(app) as client:
        await enter_variant(client)
    with sqlite3.connect(settings.data_dir / "harness.sqlite3") as db:
        data = json.loads(db.execute("SELECT checkpoint FROM tasks").fetchone()[0])
        data.pop("conversation_focus_id", None)
        data["conversation"] = [{"role": "tutor", "content": "ORIGINAL_ONLY_WRONG_CONTEXT: 2+3"}]
        db.execute("UPDATE tasks SET checkpoint=?", (json.dumps(data),))
    restarted, model = gateway(settings, ['<block type="text">继续当前同类题。</block>'])
    async with client_for(restarted) as client:
        await turn(client, "s1", {"type": "command", "command": "rephrase"})
        result = completed(await turn(client, "s1", {"type": "number", "value": "7"}))
    assert "ORIGINAL_ONLY" not in str(model.requests[0].messages)
    assert "2+3" not in str(model.requests[0].messages)
    assert result["outcome"]["variantOutcome"]["correct"]


async def test_focus_switch_rolls_back_when_transition_is_interrupted(settings):
    app, _ = gateway(settings)
    async with client_for(app) as client:
        await client.post("/v1/tutor/sessions", json=start_body(problem=ORIGINAL.to_wire()))
        service = app.state.container.tutor
        token = client_label.set("dev")
        try:
            async with aclosing(service.send("s1", NumberInput(value="5"), "switch")) as stream:
                assert (await anext(stream)).event == "turn_started"
            session = service.sessions.get("s1")
            assert not session.engine.in_variant
            assert session.conversation_focus_id == "original:focus-original"
            retried = [e async for e in service.send("s1", NumberInput(value="5"), "switch")]
            assert retried[-1].phase == TutorPhase.variant
            assert session.conversation_focus_id == "variant:focus-variant"
        finally:
            client_label.reset(token)


async def test_natural_choice_answer_receives_current_step_options(settings):
    from dataclasses import replace

    from aigateway.protocol.tutor import InputChoice
    from aigateway.tutor.answers import ChoiceAnswer

    app, model = gateway(settings, [json.dumps({"verdict": "correct", "confidence": 0.95})])
    choice_step = replace(
        SCRIPT.variant.step,
        ask=[{"type": "question", "markdown": "应该如何运算？"}],
        awaiting=AwaitingInput(
            kind=AwaitingKind.choice,
            choices=[
                InputChoice(key="a", text="先做减法"),
                InputChoice(key="b", text="把两部分相加"),
            ],
        ),
        accept=ChoiceAnswer(frozenset({"b"})),
    )
    script = replace(SCRIPT, variant=replace(SCRIPT.variant, step=choice_step))
    app.state.container.tutor._bank = LocalQuestionBank([BankEntry(ORIGINAL, script=script)])
    async with client_for(app) as client:
        await enter_variant(client)
        result = completed(await turn(client, "s1", {"type": "text", "text": "我选择把两部分合并"}))
    prompt = str(model.requests[-1].messages)
    assert "A. 先做减法" in prompt and "B. 把两部分相加" in prompt
    assert "2+3" not in prompt
    assert result["outcome"]["variantOutcome"]["correct"]
