import sqlite3
from contextlib import aclosing

from aigateway.harness.models import ModelRouter
from aigateway.main import create_app
from aigateway.ops.context import client_label
from aigateway.protocol.tutor import HintRequestInput, TurnCompleted

from .helpers import blocks, client_for, completed, parse_sse
from .test_tutor_api import SHIRT, generative_app, start_body


async def send(client, payload, event_id="answer"):
    response = await client.post(
        "/v1/tutor/sessions/s1/turns", json={"input": payload, "eventId": event_id}
    )
    assert response.status_code == 200
    return parse_sse(response.text)


def app(settings):
    return create_app(settings, router=ModelRouter({}))


async def test_committed_answer_replays_without_advancing_twice(settings):
    async with client_for(app(settings)) as client:
        await client.post("/v1/tutor/sessions", json=start_body())
        first = await send(client, {"type": "choice", "key": "b"})
        replay = await send(client, {"type": "choice", "key": "b"})
        assert completed(first) == completed(replay)
        assert blocks(first) == blocks(replay)
        assert completed(replay)["awaiting"]["kind"] == "number"
        next_turn = await send(client, {"type": "number", "value": "96"}, "next")
        assert completed(next_turn)["phase"] == "solve"
        conflict = await send(client, {"type": "choice", "key": "a"})
        assert conflict[0][1]["code"] == "event_conflict"


async def test_start_retry_does_not_reset_interaction(settings):
    async with client_for(app(settings)) as client:
        opening = parse_sse((await client.post("/v1/tutor/sessions", json=start_body())).text)
        await send(client, {"type": "choice", "key": "b"})
        replay = parse_sse((await client.post("/v1/tutor/sessions", json=start_body())).text)
        assert completed(opening) == completed(replay)
        assert (
            completed(await send(client, {"type": "number", "value": "96"}, "next"))["phase"]
            == "solve"
        )


async def test_committed_generated_script_restores_without_any_model(settings):
    first = generative_app(settings)
    async with client_for(first) as client:
        await client.post("/v1/tutor/sessions", json=start_body(problem=SHIRT))
        understood = await send(client, {"type": "text", "text": "200元的衣服打八折，求售价"})
        choice = await send(client, {"type": "choice", "key": "a"}, "choice")
        assert completed(choice)["awaiting"]["kind"] == "number"
    restarted = app(settings)
    async with client_for(restarted) as client:
        replay = await send(client, {"type": "text", "text": "200元的衣服打八折，求售价"})
        assert completed(replay) == completed(understood)
        variant = await send(client, {"type": "number", "value": "160"}, "final")
        assert completed(variant)["phase"] == "variant"
        assert blocks(variant)[-2]["type"] == "variant"
        done = await send(client, {"type": "number", "value": "135"}, "variant")
        outcome = completed(done)["outcome"]
        assert outcome["solved"] and outcome["evidenceEligible"]
        assert outcome["variantOutcome"]["correct"]


async def test_interrupt_rolls_back_hint_and_same_event_can_retry(settings):
    gateway = app(settings)
    async with client_for(gateway) as client:
        await client.post("/v1/tutor/sessions", json=start_body())
        service = gateway.state.container.tutor
        token = client_label.set("dev")
        try:
            async with aclosing(service.send("s1", HintRequestInput(), "hint")) as stream:
                first = await anext(stream)
                assert first.event == "turn_started"
            retry = [e async for e in service.send("s1", HintRequestInput(), "hint")]
            done = next(e for e in retry if isinstance(e, TurnCompleted))
            assert done.hint.used_level == 1
            assert service.sessions.get("s1").engine.export_state()["hints_used"] == 1
        finally:
            client_label.reset(token)


async def test_restart_preserves_hint_limits_and_can_skip_variant(settings):
    async with client_for(app(settings)) as client:
        await client.post("/v1/tutor/sessions", json=start_body())
        await send(client, {"type": "hint_request", "level": 1})
    async with client_for(app(settings)) as client:
        locked = await send(client, {"type": "hint_request", "level": 2}, "locked")
        assert completed(locked)["hint"]["usedLevel"] == 1
        assert not completed(locked)["hint"]["available"]
        for i, answer in enumerate(("b", "96", "a", "120")):
            kind = "choice" if answer.isalpha() else "number"
            payload = {"type": kind, "key" if kind == "choice" else "value": answer}
            await send(client, payload, str(i))
    async with client_for(app(settings)) as client:
        skipped = await send(client, {"type": "command", "command": "skip_variant"}, "skip")
        assert completed(skipped)["outcome"]["variantOutcome"].get("correct") is None


async def test_durable_task_is_scoped_to_authenticated_identity(settings):
    settings = settings.model_copy(
        update={"auth_mode": "token", "auth_tokens": "alice:aaaaaaaaaaaaaaaa,bob:bbbbbbbbbbbbbbbb"}
    )
    gateway = app(settings)
    async with client_for(gateway) as client:
        client.headers["Authorization"] = "Bearer aaaaaaaaaaaaaaaa"
        await client.post("/v1/tutor/sessions", json=start_body())
        await send(client, {"type": "choice", "key": "b"})
        client.headers["Authorization"] = "Bearer bbbbbbbbbbbbbbbb"
        missing = await send(client, {"type": "choice", "key": "b"})
        assert missing[0][1]["code"] == "session_not_found"
    with sqlite3.connect(settings.data_dir / "harness.sqlite3") as db:
        assert db.execute("SELECT count(*) FROM tasks").fetchone()[0] == 1


async def test_failed_checkpoint_commit_rolls_back_before_retry(settings, monkeypatch):
    gateway = app(settings)
    async with client_for(gateway) as client:
        await client.post("/v1/tutor/sessions", json=start_body())
        runtime = gateway.state.container.tutor.tasks
        commit = runtime.commit

        def unavailable(*args, **kwargs):
            raise OSError("simulated interrupted write")

        monkeypatch.setattr(runtime, "commit", unavailable)
        failed = await send(client, {"type": "choice", "key": "b"})
        assert failed[-1][0] == "error"
        assert not any(name == "turn_completed" for name, _ in failed)
        monkeypatch.setattr(runtime, "commit", commit)
        retry = await send(client, {"type": "choice", "key": "b"})
        assert completed(retry)["phase"] == "strategy"
        assert completed(retry)["hint"]["usedLevel"] == 0


async def test_crash_during_reply_reserves_id_without_advancing(settings):
    first = app(settings)
    async with client_for(first) as client:
        await client.post("/v1/tutor/sessions", json=start_body())
        token = client_label.set("dev")
        interrupted = first.state.container.tutor.send("s1", HintRequestInput(), "hint")
        try:
            partial = await anext(interrupted)
            assert partial.event == "turn_started"
            # 不关闭旧生成器，模拟进程在输出中消失；新运行器接管检查点。
            second = app(settings)
            async with client_for(second) as restarted:
                retry = await send(restarted, {"type": "hint_request", "level": 0}, "hint")
                assert completed(retry)["hint"]["usedLevel"] == 1
                assert completed(retry)["turnId"] != partial.turn_id
        finally:
            await interrupted.aclose()
            client_label.reset(token)


async def test_completed_variant_result_is_replayable_after_restart(settings):
    async with client_for(app(settings)) as client:
        await client.post("/v1/tutor/sessions", json=start_body())
        for i, value in enumerate(("b", "96", "a", "120", "200")):
            kind = "choice" if value.isalpha() else "number"
            done = await send(
                client, {"type": kind, "key" if kind == "choice" else "value": value}, str(i)
            )
    async with client_for(app(settings)) as client:
        replay = await send(client, {"type": "number", "value": "200"}, "4")
    assert completed(replay) == completed(done)
    assert completed(replay)["outcome"]["variantOutcome"]["correct"]


async def test_tutor_result_must_pass_domain_gate_before_event_and_checkpoint(
    settings, monkeypatch
):
    from dataclasses import replace

    from aigateway.harness.definition import ResultContract
    from aigateway.protocol.tutor import TurnCompleted
    from aigateway.tutor.agent import TutorAgent

    gateway = app(settings)
    async with client_for(gateway) as client:
        await client.post("/v1/tutor/sessions", json=start_body())
        definition = TutorAgent.definition
        monkeypatch.setattr(
            TutorAgent,
            "definition",
            replace(definition, result=ResultContract(TurnCompleted, lambda *args: False)),
        )
        failed = await send(client, {"type": "choice", "key": "b"})
        assert failed[-1][0] == "error"
        assert not any(name == "turn_completed" for name, _ in failed)
        monkeypatch.setattr(TutorAgent, "definition", definition)
        retry = await send(client, {"type": "choice", "key": "b"})
        assert completed(retry)["phase"] == "strategy"


async def test_old_event_records_remain_replayable(settings):
    import json

    gateway = app(settings)
    async with client_for(gateway) as client:
        opening = parse_sse((await client.post("/v1/tutor/sessions", json=start_body())).text)
    path = settings.data_dir / "harness.sqlite3"
    with sqlite3.connect(path) as db:
        saved = json.loads(db.execute("SELECT result FROM runs").fetchone()[0])
        legacy = [item["payload"] for item in saved]
        db.execute("UPDATE runs SET result=?", (json.dumps(legacy),))
    async with client_for(app(settings)) as client:
        replay = parse_sse((await client.post("/v1/tutor/sessions", json=start_body())).text)
    assert completed(opening) == completed(replay)
    assert blocks(opening) == blocks(replay)
