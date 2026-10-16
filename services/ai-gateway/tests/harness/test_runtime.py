import asyncio
from dataclasses import replace

import pytest
from pydantic import BaseModel

from aigateway.education.guards import AnswerLeakGuard, GuardContext, ProtectedAnswer
from aigateway.harness import Harness, Skill, SkillError
from aigateway.harness.blocks import BlockClosed
from aigateway.harness.models import (
    ChatMessage,
    ModelRouter,
    ModelUnavailableError,
    ScriptedModel,
    ScriptedReply,
    Tier,
    ToolCall,
)
from aigateway.harness.tools import MATH_TOOLS, ToolRegistry
from aigateway.tutor.blocks import TUTOR_CODEC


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


RESPOND = Skill[str, BaseModel](
    name="test.respond",
    tier=Tier.light,
    instructions="回应学生。",
    build_messages=lambda text: [ChatMessage.user(text)],
    guards=(AnswerLeakGuard(),),
)


async def test_stream_blocks_applies_guards():
    model = ScriptedModel(
        ['<block type="hint" level="1">想想售价和标价的关系。标价是 120 元。</block>'],
        name="x:light",
    )
    events = [
        e
        async for e in harness_with(model, Tier.light).stream_blocks(
            RESPOND,
            "我不懂",
            codec=TUTOR_CODEC,
            id_prefix="t9",
            guard_context=GuardContext(protected=[ProtectedAnswer("final", ("120",))]),
        )
    ]
    block = next(e.block for e in events if isinstance(e, BlockClosed))
    assert block.level == 1
    assert "120" not in block.markdown
    assert block.markdown.startswith("想想售价和标价的关系。")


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
