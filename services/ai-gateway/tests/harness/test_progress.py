import asyncio
from contextlib import aclosing

from aigateway.harness.models import ScriptedModel, ScriptedReply, ToolCall
from aigateway.harness.progress import ProgressJournal, RunActivity, observe_progress
from tests.harness.test_runtime import SOLVE, harness_with


async def test_progress_is_actual_model_tool_and_validation_without_sensitive_data():
    model = ScriptedModel(
        [
            ScriptedReply(tool_calls=[ToolCall("c", "calc", '{"expression":"80*1.2"}')]),
            '{"value":"96","reason":"private answer"}',
        ]
    )
    events = []
    with observe_progress(events.append):
        assert (await harness_with(model).run(SOLVE, "private question")).value == "96"
    assert [(e.operation, e.state) for e in events] == [
        ("model", "running"),
        ("model", "completed"),
        ("tool", "running"),
        ("tool", "completed"),
        ("model", "running"),
        ("model", "completed"),
        ("validation", "running"),
        ("validation", "completed"),
    ]
    assert events[2].tool == "calc"
    assert events[2].id == events[3].id
    assert not any(
        secret in str([e.model_dump(exclude={"id"}) for e in events])
        for secret in ("80*1.2", "96", "private")
    )
    before = len(events)
    await harness_with(ScriptedModel(['{"value":"1","reason":"r"}'])).run(SOLVE, "x")
    assert len(events) == before  # Observer is scoped to one run.


async def test_shared_journal_replays_bounded_history_and_unsubscribe_does_not_stop_other_reader():
    journal = ProgressJournal()
    journal.publish(RunActivity(id="a", skill="tutor.plan", operation="model"))
    async with aclosing(journal.watch()) as first:
        assert (await anext(first)).id == "a"
    async with aclosing(journal.watch()) as second:
        assert (await anext(second)).id == "a"
        result = asyncio.create_task(anext(second))
        await asyncio.sleep(0)
        journal.publish(
            RunActivity(id="a", skill="tutor.plan", operation="model", state="completed")
        )
        assert (await result).state == "completed"
        journal.close()
        assert [event async for event in second] == []
    assert not journal._subscribers
    bounded = ProgressJournal()
    for index in range(200):
        bounded.publish(RunActivity(id=str(index), skill="s", operation="model"))
    bounded.close()
    assert len([event async for event in bounded.watch()]) == 128
