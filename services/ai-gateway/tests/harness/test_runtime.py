import asyncio
import json
from dataclasses import replace

import pytest
from pydantic import BaseModel

from aigateway.harness import Harness, Skill, SkillError
from aigateway.harness.models import (
    ChatMessage,
    ModelRouter,
    ModelUnavailableError,
    ScriptedModel,
    ScriptedReply,
    Tier,
    ToolCall,
    Usage,
)
from aigateway.harness.tools import MATH_TOOLS, ToolRegistry
from aigateway.harness.tracing import Trace
from aigateway.ops import UsageMeter
from aigateway.ops.context import skill_name


class Answer(BaseModel):
    value: str
    reason: str


SOLVE = Skill[str, Answer](
    name="test.solve",
    tier=Tier.reasoning,
    instructions="解题并给出答案。",
    build_messages=lambda stem: [ChatMessage.user(stem)],
    output=Answer,
    tools=("calc",),
)


def harness_with(model: ScriptedModel, tier: Tier = Tier.reasoning) -> Harness:
    return Harness(ModelRouter({tier: [model]}), ToolRegistry(MATH_TOOLS))


async def test_run_calls_tools_then_validates_output():
    model = ScriptedModel(
        [
            ScriptedReply(tool_calls=[ToolCall("c1", "calc", '{"expression": "80*(1+20%)"}')]),
            '```json\n{"value": "96", "reason": "售价 = 进价 × 1.2"}\n```',
        ]
    )
    result = await harness_with(model).run(SOLVE, "售价是多少？")
    assert result == Answer(value="96", reason="售价 = 进价 × 1.2")
    # 第二次请求里带上了工具结果
    tool_message = model.requests[1].messages[-1]
    assert tool_message.role == "tool" and '"exact": "96"' in tool_message.content


async def test_run_ignores_extra_characters_after_the_json():
    # GLM-5.3-Flash 实测：末尾多写了一个 }。只给一次回复：要是让它重写，就没有回复可用了
    model = ScriptedModel(['{"value": "96", "reason": "售价 = 进价 × 1.2"}}'])
    result = await harness_with(model).run(SOLVE, "售价是多少？")
    assert result.value == "96"


async def test_run_accepts_a_trailing_comma_instead_of_rewriting_everything():
    # 2026-10-17 真实评测：备课的 JSON 末尾写成 `…"}, }`，整份重写多等了 33 秒。只给一次回复
    model = ScriptedModel(['{"value": "a, }", "reason": "列表 [1, 2,] 不在字符串外",}'])
    result = await harness_with(model).run(SOLVE, "题目")
    assert result == Answer(value="a, }", reason="列表 [1, 2,] 不在字符串外")


async def test_trailing_commas_are_dropped_only_outside_strings():
    from aigateway.harness.objects import drop_trailing_commas

    raw = r'{"a": [1, 2,], "b": {"c": "x,}", "d": "\\",},}'  # "d" 是一个反斜杠
    assert drop_trailing_commas(raw) == r'{"a": [1, 2], "b": {"c": "x,}", "d": "\\"}}'


async def test_run_keeps_latex_when_the_model_writes_single_backslashes():
    # 真实模型把 \frac 写成单个反斜杠：JSON 里 \f 是换页，学生会看到 "rac{1}{3}"；\times \triangle 同理
    written = r"$\frac{1}{3}+\frac{1}{6}$、$80 \times 0.8$、$\triangle$、$\right)$、$\beta$"
    model = ScriptedModel(['{"value": "' + written + '", "reason": "ok"}'])
    result = await harness_with(model).run(SOLVE, "题目")
    assert result.value == written
    assert not any(ord(c) < 32 for c in result.value)


async def test_run_leaves_correct_escapes_and_real_whitespace_alone():
    raw = r'{"value": "$\\frac{1}{3}$\nx = 3\t结束", "reason": "ok"}'  # 双反斜杠、换行后接字母、制表后接汉字
    result = await harness_with(ScriptedModel([raw])).run(SOLVE, "题目")
    assert result.value == "$\\frac{1}{3}$\nx = 3\t结束"


async def test_run_repairs_invalid_output_once():
    model = ScriptedModel(['{"value": 96}', '{"value": "96", "reason": "修正"}'])
    result = await harness_with(model).run(SOLVE, "题目")
    assert result.value == "96"
    assert "不符合要求" in model.requests[1].messages[-1].content


async def test_a_json_syntax_error_is_shown_where_it_is_not_as_the_whole_output():
    # 整份输出再贴回去，模型会照抄、把同一处错原样抄回来；只给出错位置附近（位置按字节，汉字要换算）
    filler = "开头的一大段说明" * 40
    broken = '{"value": "' + filler + '", "reason": "九十六",, "extra": 1}'
    model = ScriptedModel([broken, '{"value": "96", "reason": "修正"}'])
    await harness_with(model).run(SOLVE, "题目")
    repair = model.requests[1].messages[-1].content
    assert '"reason": "九十六",⟨这里⟩, "extra": 1}' in repair
    assert filler not in repair and len(repair) < 400


async def test_run_gives_up_after_second_invalid_output():
    model = ScriptedModel(["not json", "still not json"])
    with pytest.raises(SkillError):
        await harness_with(model).run(SOLVE, "题目")


async def test_unconfigured_tier_raises():
    harness = Harness(ModelRouter({}), ToolRegistry())
    assert not harness.available(Tier.light)
    with pytest.raises(ModelUnavailableError):
        await harness.run(SOLVE, "题目")


async def test_fallback_model_used_when_primary_fails_before_first_chunk():
    broken = ScriptedModel([ScriptedReply(fail=ConnectionError("down"))], name="a:broken")
    backup = ScriptedModel(['{"value": "1", "reason": "r"}'], name="b:backup")
    harness = Harness(ModelRouter({Tier.reasoning: [broken, backup]}), ToolRegistry(MATH_TOOLS))
    assert (await harness.run(SOLVE, "题目")).value == "1"


async def test_last_step_takes_the_tools_away_and_asks_for_the_final_answer():
    # 模型一直验算，到最后一轮也没给结果：最后一轮不再提供工具，把工具结果并进对话，要求直接作答
    calc = ScriptedReply(tool_calls=[ToolCall("c1", "calc", '{"expression": "80*(1+20%)"}')])
    answer = replace(SOLVE, max_steps=3)
    model = ScriptedModel(
        [
            calc,
            ScriptedReply(tool_calls=[ToolCall("c2", "calc", '{"expression": "1+1"}')]),
            '{"value": "96", "reason": "按验算结果"}',
        ]
    )
    result = await harness_with(model).run(answer, "售价是多少？")
    assert result.value == "96"
    last = model.requests[-1]
    assert last.tools is None and last.json_mode  # 没有工具，开 JSON 模式
    roles = [m.role for m in last.messages]
    assert "tool" not in roles and all(not m.tool_calls for m in last.messages)
    text = " ".join(str(m.content) for m in last.messages if m.role == "user")
    assert "calc" in text and '"exact": "96"' in text and "不要再调用工具" in text
    # 前面几轮照常带着工具
    assert all(r.tools for r in model.requests[:-1])


async def test_a_skill_may_allow_more_than_one_repair():
    skill = replace(SOLVE, max_steps=4, max_repairs=2)
    model = ScriptedModel(["not json", '{"value": 1}', '{"value": "96", "reason": "第三次对了"}'])
    result = await harness_with(model).run(skill, "题目")
    assert result.value == "96" and len(model.requests) == 3
    # 改够了次数还不行，就放弃
    stubborn = ScriptedModel(["not json", '{"value": 1}', "{}"])
    with pytest.raises(SkillError, match="invalid output"):
        await harness_with(stubborn).run(skill, "题目")


async def test_undeclared_registered_tool_is_rejected_at_execution():
    model = ScriptedModel(
        [
            ScriptedReply(tool_calls=[ToolCall("bad", "solve", '{"equation":"x+1=2"}')]),
            '{"value":"1","reason":"fallback"}',
        ]
    )
    await harness_with(model).run(SOLVE, "题目")
    assert "tool not allowed: solve" in model.requests[1].messages[-1].content


async def test_skill_can_wait_for_structured_output_without_changing_tier_default():
    class Delayed:
        name = "slow:json"

        async def stream(self, request):
            from aigateway.harness.models.base import TextDelta

            await asyncio.sleep(0.04)
            yield TextDelta('{"value":"96","reason":"checked"}')

    router = ModelRouter({Tier.light: [Delayed()]}, first_chunk_s={Tier.light: 0.01})
    harness = Harness(router, ToolRegistry(MATH_TOOLS))
    skill = replace(SOLVE, tier=Tier.light, first_chunk_timeout_s=0.2)
    assert (await harness.run(skill, "synthetic")).value == "96"


async def test_skill_effort_override_reaches_model_without_changing_other_skills():
    model = ScriptedModel(['{"value":"96","reason":"验算"}', '{"value":"96","reason":"验算"}'])
    harness = harness_with(model)
    await harness.run(replace(SOLVE, reasoning_effort="low"), "微问题")
    await harness.run(SOLVE, "整题")
    assert model.requests[0].reasoning_effort == "low"
    assert model.requests[1].reasoning_effort is None


async def test_model_span_records_thinking_cache_and_first_chunk_when_the_provider_reports_them():
    reported = Usage(
        2900,
        160,
        reasoning_tokens=120,
        cached_tokens=0,
        first_chunk_ms=900.0,
        first_content_ms=2600.5,
    )
    model = ScriptedModel([ScriptedReply(text='{"value": "96", "reason": "ok"}', usage=reported)])
    trace = Trace("test.solve")
    await harness_with(model).run(SOLVE, "题目", trace=trace)
    span = next(s for s in trace.spans if s.kind == "model")
    assert span.attrs["tokens"] == [2900, 160]
    assert span.attrs["usage"] == {
        "reasoning": 120,
        "cached": 0,
        "first_chunk_ms": 900.0,
        "first_content_ms": 2600.5,
    }


async def test_model_span_has_no_usage_detail_when_the_provider_reports_none():
    # 只报告输入输出的服务商：日志里不多出一个空的 usage
    model = ScriptedModel(['{"value": "96", "reason": "ok"}'])
    trace = Trace("test.solve")
    await harness_with(model).run(SOLVE, "题目", trace=trace)
    span = next(s for s in trace.spans if s.kind == "model")
    assert span.attrs["tokens"][0] == 10 and "usage" not in span.attrs


class GatedModel:
    """一次回复分成两段：第二段要等测试放行才发，用来证明第一段的字段已经交出来了。"""

    name = "gated:test"

    def __init__(self, first: str, second: str) -> None:
        self.first, self.second = first, second
        self.release = asyncio.Event()
        self.requests = []

    async def stream(self, request):
        from aigateway.harness.models import TextDelta

        self.requests.append(request)
        yield TextDelta(self.first)
        await self.release.wait()
        yield TextDelta(self.second)
        yield Usage(prompt_tokens=10, completion_tokens=20)


async def test_stream_object_hands_over_fields_before_the_model_is_done():
    from aigateway.harness.objects import FieldDelta, FieldDone, FieldStarted

    model = GatedModel('{"value": "96", "reason": "', '先乘 1.2。"}')
    stream = harness_with(model).stream_object(SOLVE, "售价是多少？", stream_strings=("reason",))
    first = [await anext(stream), await anext(stream)]
    assert first == [FieldStarted("value"), FieldDone("value", "96")]
    assert not model.release.is_set()  # 模型还没写完，value 已经在手里
    model.release.set()
    rest = [event async for event in stream]
    assert FieldDone("reason", "先乘 1.2。") in rest
    assert "".join(e.text for e in rest if isinstance(e, FieldDelta)) == "先乘 1.2。"


async def test_stream_object_sends_the_same_prompt_as_run_and_asks_for_json():
    streamed, plain = (
        ScriptedModel(['{"value": "1", "reason": "r"}']),
        ScriptedModel(['{"value": "1", "reason": "r"}']),
    )
    _ = [event async for event in harness_with(streamed).stream_object(SOLVE, "q")]
    await harness_with(plain).run(SOLVE, "q")
    assert streamed.requests[0].messages == plain.requests[0].messages
    assert streamed.requests[0].json_mode is True


async def test_stream_object_records_the_model_span_and_finishes_the_trace():
    model = ScriptedModel([ScriptedReply(text='{"value": "1", "reason": "r"}', usage=Usage(7, 9))])
    trace = Trace("test.solve")
    _ = [event async for event in harness_with(model).stream_object(SOLVE, "q", trace=trace)]
    span = next(s for s in trace.spans if s.kind == "model")
    assert span.attrs["tokens"] == [7, 9]
    assert trace.outcome == "ok"


async def test_stream_object_stops_cleanly_when_the_caller_stops_reading():
    model = GatedModel('{"value": "96", ', '"reason": "x"}')
    trace = Trace("test.solve")
    stream = harness_with(model).stream_object(SOLVE, "q", trace=trace)
    event = await anext(stream)
    assert event.key == "value"
    await stream.aclose()
    assert trace.outcome == "closed"


async def test_stream_object_raises_skill_error_on_a_malformed_object():
    model = ScriptedModel(['{"value" "96"}'])
    with pytest.raises(SkillError, match="invalid output"):
        _ = [event async for event in harness_with(model).stream_object(SOLVE, "q")]


@pytest.mark.parametrize("size", [1, 2, 3, 5, 7, 1000])
async def test_stream_object_default_events_match_legacy_sequence(size):
    from aigateway.harness.objects import FieldDone, FieldStarted, ObjectDone

    model = ScriptedModel([ScriptedReply(text='{"questions":[{"x":1},2]}', chunk_size=size)])
    events = [event async for event in harness_with(model).stream_object(SOLVE, "q")]
    assert events == [
        FieldStarted("questions"),
        FieldDone("questions", [{"x": 1}, 2]),
        ObjectDone({"questions": [{"x": 1}, 2]}),
    ]


@pytest.mark.parametrize("streaming", [False, True])
@pytest.mark.parametrize("first_chunk_ms", [None, 0, 17.5])
async def test_skill_usage_logs_name_and_optional_provider_timing(
    tmp_path, streaming, first_chunk_ms
):
    meter = UsageMeter(tmp_path)
    model = ScriptedModel(
        [
            ScriptedReply(
                text='{"value": "96", "reason": "ok"}',
                usage=Usage(12, 8, first_chunk_ms=first_chunk_ms),
            )
        ]
    )
    harness = Harness(ModelRouter({Tier.reasoning: [model]}, meter=meter), ToolRegistry())
    skill = replace(SOLVE, tools=())
    trace = Trace("caller.trace")  # 不能误用调用方传入的 trace 名称
    if streaming:
        async for _ in harness.stream_object(skill, "不应写入日志的学生内容", trace=trace):
            assert skill_name.get() == "-"
    else:
        await harness.run(skill, "不应写入日志的学生内容", trace=trace)
    assert skill_name.get() == "-"
    raw = next(tmp_path.glob("*.jsonl")).read_text()
    item = json.loads(raw)
    assert item["skill"] == "test.solve"
    assert item["in"] == 12 and item["out"] == 8
    assert "学生内容" not in raw
    if first_chunk_ms is None:
        assert "first_chunk_ms" not in item
    else:
        assert item["first_chunk_ms"] == first_chunk_ms


@pytest.mark.parametrize("cancelled", [False, True])
async def test_skill_context_is_restored_after_failure_or_cancellation(cancelled):
    class FailingModel:
        name = "test:failure"

        async def stream(self, request):
            assert skill_name.get() == SOLVE.name
            if cancelled:
                raise asyncio.CancelledError
            raise ValueError("failed")
            yield  # pragma: no cover

    token = skill_name.set("outer.skill")
    try:
        harness = Harness(ModelRouter({Tier.reasoning: [FailingModel()]}), ToolRegistry())
        with pytest.raises(asyncio.CancelledError if cancelled else SkillError):
            await harness.run(SOLVE, "题目")
        assert skill_name.get() == "outer.skill"
    finally:
        skill_name.reset(token)


async def test_background_task_inherits_skill_after_run_context_is_restored(tmp_path):
    meter = UsageMeter(tmp_path)
    release = asyncio.Event()
    tasks = []

    async def background():
        await release.wait()
        meter.record(tier="light", model="background:test", prompt=1, completion=2, ms=3)

    def messages(data):
        tasks.append(asyncio.create_task(background()))
        return [ChatMessage.user(data)]

    skill = replace(SOLVE, tools=(), build_messages=messages)
    model = ScriptedModel(['{"value": "96", "reason": "ok"}'])
    await Harness(ModelRouter({Tier.reasoning: [model]}), ToolRegistry()).run(skill, "题目")
    assert skill_name.get() == "-"
    release.set()
    await asyncio.wait_for(asyncio.gather(*tasks), timeout=1)
    assert json.loads(next(tmp_path.glob("*.jsonl")).read_text())["skill"] == SOLVE.name


async def test_interleaved_skill_streams_keep_their_own_usage_context(tmp_path):
    meter = UsageMeter(tmp_path)
    model = ScriptedModel(['{"value": "1"}', '{"value": "2"}'])
    harness = Harness(ModelRouter({Tier.reasoning: [model]}, meter=meter), ToolRegistry())
    first = harness.stream_object(replace(SOLVE, name="test.first"), "甲")
    second = harness.stream_object(replace(SOLVE, name="test.second"), "乙")
    await anext(first)
    await anext(second)
    assert skill_name.get() == "-"
    async for _ in first:
        pass
    async for _ in second:
        pass
    items = [json.loads(line) for line in next(tmp_path.glob("*.jsonl")).read_text().splitlines()]
    assert [item["skill"] for item in items] == ["test.first", "test.second"]


class GatedItemModel(ScriptedModel):
    """逐字符的 ScriptedModel：首项以后停住，记录上游是否真的关闭。"""

    def __init__(self):
        self.first = '{"questions":[{"x":1}'
        super().__init__(
            [ScriptedReply(text=self.first + ',{"x":2}]}', chunk_size=1, usage=Usage(12, 8))]
        )
        self.release = asyncio.Event()
        self.stopped = asyncio.Event()
        self.characters = 0
        self.finished = False

    async def stream(self, request):
        from contextlib import aclosing

        from aigateway.harness.models import TextDelta

        try:
            async with aclosing(super().stream(request)) as upstream:
                async for chunk in upstream:
                    if isinstance(chunk, TextDelta):
                        if self.characters == len(self.first):
                            await self.release.wait()
                        self.characters += len(chunk.text)
                    yield chunk
            self.finished = True
        finally:
            self.stopped.set()


async def test_stream_object_hands_over_items_before_model_finishes_and_records_skill(tmp_path):
    from aigateway.harness.objects import FieldDone, FieldStarted, ItemDone, ObjectDone

    model = GatedItemModel()
    meter = UsageMeter(tmp_path)
    harness = Harness(ModelRouter({Tier.reasoning: [model]}, meter=meter), ToolRegistry())
    trace = Trace("caller.trace")
    stream = harness.stream_object(SOLVE, "q", stream_items=("questions",), trace=trace)
    try:
        first = await asyncio.wait_for(anext(stream), timeout=1)
        item = await asyncio.wait_for(anext(stream), timeout=1)
        assert [first, item] == [FieldStarted("questions"), ItemDone("questions", 0, {"x": 1})]
        assert model.characters == len(model.first)
        assert not model.release.is_set() and not model.finished
        assert skill_name.get() == "-"
        model.release.set()
        rest = [event async for event in stream]
    finally:
        await stream.aclose()
    assert rest == [
        ItemDone("questions", 1, {"x": 2}),
        FieldDone("questions", [{"x": 1}, {"x": 2}]),
        ObjectDone({"questions": [{"x": 1}, {"x": 2}]}),
    ]
    assert model.finished and model.stopped.is_set()
    assert trace.outcome == "ok"
    span = next(s for s in trace.spans if s.kind == "model")
    assert span.attrs["tokens"] == [12, 8]
    item = json.loads(next(tmp_path.glob("*.jsonl")).read_text())
    assert item["skill"] == SOLVE.name
    assert item["in"] == 12 and item["out"] == 8
    assert skill_name.get() == "-"


async def test_closing_item_stream_stops_upstream_before_remaining_items():
    from aigateway.harness.objects import FieldStarted, ItemDone

    model = GatedItemModel()
    trace = Trace("caller.trace")
    stream = harness_with(model).stream_object(SOLVE, "q", stream_items=("questions",), trace=trace)
    try:
        assert await asyncio.wait_for(anext(stream), timeout=1) == FieldStarted("questions")
        assert await asyncio.wait_for(anext(stream), timeout=1) == ItemDone(
            "questions", 0, {"x": 1}
        )
    finally:
        await stream.aclose()
    await asyncio.wait_for(model.stopped.wait(), timeout=1)
    assert model.characters == len(model.first)
    assert not model.release.is_set() and not model.finished
    assert trace.outcome == "closed"
    assert skill_name.get() == "-"


async def test_stream_object_bad_item_is_skill_error_before_array_finishes():
    from aigateway.harness.objects import FieldStarted

    # 没有数组结尾；解析器必须在坏元素闭合的那一片报错。
    model = ScriptedModel([ScriptedReply(text='{"questions":[{"x":}', chunk_size=1)])
    trace = Trace("caller.trace")
    stream = harness_with(model).stream_object(SOLVE, "q", stream_items=("questions",), trace=trace)
    assert await anext(stream) == FieldStarted("questions")
    with pytest.raises(SkillError, match=r"test\.solve: invalid output") as caught:
        await anext(stream)
    assert isinstance(caught.value.__cause__, ValueError)
    assert trace.outcome.startswith("error:")
    assert skill_name.get() == "-"


# ---------------------------------------------------------------- 提前关流后的用量（2026-11-05）


async def test_settle_usage_records_the_call_after_the_caller_stops_reading(tmp_path):
    """讲题决策读到对象结尾就关流；服务商在最后一个片段里才给用量。打开 settle_usage 时，剩下的
    部分在后台读完，模型路由照常记账（之前 tutor.decide / ask.turn / explain.script 从没记上）。"""
    from aigateway.harness import runtime
    from aigateway.harness.objects import ObjectDone

    model = ScriptedModel(
        [ScriptedReply(text='{"value": "1", "reason": "r"}', chunk_size=4, usage=Usage(11, 6))]
    )
    meter = UsageMeter(tmp_path)
    harness = Harness(ModelRouter({Tier.reasoning: [model]}, meter=meter), ToolRegistry())
    trace = Trace("caller.trace")
    stream = harness.stream_object(SOLVE, "q", trace=trace, settle_usage=True)
    async for event in stream:
        if isinstance(event, ObjectDone):
            break
    await stream.aclose()
    await asyncio.wait_for(asyncio.gather(*list(runtime._settling)), timeout=1)
    item = json.loads(next(tmp_path.glob("*.jsonl")).read_text())
    assert (item["skill"], item["in"], item["out"]) == (SOLVE.name, 11, 6)
    assert trace.outcome == "closed"
    assert skill_name.get() == "-"


async def test_without_settle_usage_an_early_close_records_nothing(tmp_path):
    from aigateway.harness.objects import ObjectDone

    model = ScriptedModel(
        [ScriptedReply(text='{"value": "1", "reason": "r"}', chunk_size=4, usage=Usage(11, 6))]
    )
    harness = Harness(
        ModelRouter({Tier.reasoning: [model]}, meter=UsageMeter(tmp_path)), ToolRegistry()
    )
    stream = harness.stream_object(SOLVE, "q")
    async for event in stream:
        if isinstance(event, ObjectDone):
            break
    await stream.aclose()
    await asyncio.sleep(0)
    assert next(tmp_path.glob("*.jsonl"), None) is None


async def test_a_cancelled_stream_is_not_settled_in_the_background():
    """学生停止、断线（调用被取消）：模型那一头当场断开，不为记账多读。"""
    from aigateway.harness import runtime
    from aigateway.harness.objects import FieldStarted, ItemDone

    model = GatedItemModel()
    stream = harness_with(model).stream_object(
        SOLVE, "q", stream_items=("questions",), settle_usage=True
    )
    assert await asyncio.wait_for(anext(stream), timeout=1) == FieldStarted("questions")
    assert await asyncio.wait_for(anext(stream), timeout=1) == ItemDone("questions", 0, {"x": 1})
    reader = asyncio.ensure_future(anext(stream))
    await asyncio.sleep(0.05)  # 停在闸门前，模型还没写完
    reader.cancel()
    with pytest.raises(asyncio.CancelledError):
        await reader
    await asyncio.wait_for(model.stopped.wait(), timeout=1)
    assert not model.finished and not runtime._settling
