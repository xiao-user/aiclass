import pytest
from pydantic import BaseModel

from aigateway.harness import Harness, Skill, SkillError
from aigateway.harness.blocks import BlockClosed
from aigateway.harness.guards import AnswerLeakGuard, GuardContext, ProtectedAnswer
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
            id_prefix="t9",
            guard_context=GuardContext(protected=[ProtectedAnswer("final", ("120",))]),
        )
    ]
    block = next(e.block for e in events if isinstance(e, BlockClosed))
    assert block.level == 1
    assert "120" not in block.markdown
    assert block.markdown.startswith("想想售价和标价的关系。")
