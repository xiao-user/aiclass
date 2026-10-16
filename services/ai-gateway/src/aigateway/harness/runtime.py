"""Harness：运行技能的统一入口。

- run()：结构化输出。模型可以调用技能声明的工具；输出按 Pydantic 模型校验，不合格时把错误告诉模型让它修一次
- stream_blocks()：内容块流。边生成边解析，按句过策略后才放出
所有运行都留下追踪记录。
"""

from __future__ import annotations

import json
import logging
import re
from collections.abc import AsyncIterator
from typing import TypeVar

from pydantic import BaseModel, ValidationError

from .blocks import BlockCodec, BlockEvent, BlockStreamParser, GuardHit, SentenceGate
from .execution import RuntimePolicyError, current_execution
from .guards import GuardContext
from .models.base import (
    ChatMessage,
    ChatModel,
    ChatRequest,
    ModelUnavailableError,
    TextDelta,
    Tier,
    ToolCall,
    ToolCallsReady,
    Usage,
)
from .models.router import ModelRouter
from .progress import activity
from .skill import Skill
from .tools.base import ToolRegistry
from .tracing import Trace

log = logging.getLogger(__name__)

In = TypeVar("In")
Out = TypeVar("Out", bound=BaseModel)

_FENCE = re.compile(r"^```(?:json)?\s*|\s*```$", re.MULTILINE)


class SkillError(Exception):
    """技能没能给出合格的结果（模型不可用、多次输出不合格、超出步数）。"""


class Harness:
    def __init__(self, router: ModelRouter, tools: ToolRegistry) -> None:
        self.router = router
        self.tools = tools

    def available(self, tier: Tier) -> bool:
        return self.router.available(tier)

    # ------------------------------------------------------------ 结构化输出

    async def run(self, skill: Skill[In, Out], data: In, *, trace: Trace | None = None) -> Out:
        if scope := current_execution():
            scope.skill(skill.name)
        assert skill.output is not None, f"{skill.name} 没有声明输出结构"
        trace = trace or Trace(skill.name)
        model = self._model(skill, trace)
        schema = json.dumps(skill.output.model_json_schema(), ensure_ascii=False)
        messages = [
            ChatMessage.system(
                f"{skill.system_prompt()}\n\n只输出一个 JSON 对象，符合以下 JSON Schema：\n{schema}"
            ),
            *skill.build_messages(data),
        ]
        tools = self.tools.specs(skill.tools) if skill.tools else None
        repairs = 0
        try:
            for step in range(skill.max_steps):
                step_tools = tools
                if (
                    tools
                    and step == skill.max_steps - 1
                    and any(m.role == "tool" for m in messages)
                ):
                    # 工具轮数用完了（实测模型会一直验算下去，到上限也没给出结果）：
                    # 把工具结果并进对话，不再提供工具，让它直接给出最终的 JSON
                    messages = _without_tools(messages)
                    step_tools = None
                text, calls = await self._complete(model, messages, step_tools, skill, trace, step)
                if calls:
                    messages.append(ChatMessage(role="assistant", tool_calls=calls))
                    for call in calls:
                        with (
                            activity(skill.name, "tool", tool=call.name),
                            trace.span("tool", call.name, arguments=call.arguments) as span,
                        ):
                            result = await self.tools.call(
                                call.name, call.arguments, allowed=skill.tools
                            )
                            span.attrs["result"] = result[:500]
                        messages.append(
                            ChatMessage(role="tool", content=result, tool_call_id=call.id)
                        )
                    continue
                try:
                    with activity(skill.name, "validation"):
                        output = skill.output.model_validate_json(
                            _fix_latex_escapes(_strip_fence(text))
                        )
                except ValidationError as error:
                    trace.event("step", "invalid_output", errors=str(error)[:500])
                    if repairs >= skill.max_repairs:
                        raise SkillError(f"{skill.name}: invalid output") from error
                    repairs += 1
                    messages.append(ChatMessage(role="assistant", content=text))
                    messages.append(
                        ChatMessage.user(
                            f"上面的输出不符合要求：{error.errors(include_url=False)}。"
                            "请只输出修正后的 JSON。"
                        )
                    )
                    continue
                trace.finish()
                return output
            raise SkillError(f"{skill.name}: exceeded {skill.max_steps} steps")
        except Exception as error:
            trace.finish(f"error: {error}")
            # Policy refusals keep their type so callers can tell "out of budget" from "model failed".
            if isinstance(error, SkillError | RuntimePolicyError):
                raise
            raise SkillError(f"{skill.name}: {error}") from error

    # ------------------------------------------------------------ 内容块流

    async def stream_blocks(
        self,
        skill: Skill[In, BaseModel],
        data: In,
        *,
        id_prefix: str,
        guard_context: GuardContext,
        codec: BlockCodec,
        trace: Trace | None = None,
    ) -> AsyncIterator[BlockEvent]:
        """产出 BlockOpened / BlockText / BlockClosed / BlockRejected。策略命中记录在追踪里。"""
        if scope := current_execution():
            scope.skill(skill.name)
            scope.charge(model_calls=1, output_tokens=skill.max_tokens)
        trace = trace or Trace(skill.name)
        model = self._model(skill, trace)
        messages = [ChatMessage.system(skill.system_prompt()), *skill.build_messages(data)]
        parser = BlockStreamParser(id_prefix, codec)
        gate = SentenceGate(skill.guards, guard_context, codec)
        request = ChatRequest(
            messages=messages,
            temperature=skill.temperature,
            max_tokens=skill.max_tokens,
            reasoning_effort=skill.reasoning_effort,
        )
        try:
            with activity(skill.name, "model"), trace.span("model", model.name) as span:
                async for chunk in model.stream(request):
                    if isinstance(chunk, TextDelta):
                        for event in parser.feed(chunk.text):
                            for out in gate.process(event):
                                if isinstance(out, GuardHit):
                                    trace.event("guard", out.guard, reason=out.reason)
                                else:
                                    yield out
                    elif isinstance(chunk, Usage):
                        span.attrs["tokens"] = [chunk.prompt_tokens, chunk.completion_tokens]
                for event in parser.close():
                    for out in gate.process(event):
                        if isinstance(out, GuardHit):
                            trace.event("guard", out.guard, reason=out.reason)
                        else:
                            yield out
            trace.finish()
        except BaseException as error:
            trace.finish(f"error: {error!r}")
            raise

    # ------------------------------------------------------------ 内部

    def _model(self, skill: Skill, trace: Trace) -> ChatModel:
        try:
            return self.router.get(skill.tier, first_chunk_s=skill.first_chunk_timeout_s)
        except ModelUnavailableError:
            trace.finish("model unavailable")
            raise

    async def _complete(
        self,
        model: ChatModel,
        messages: list[ChatMessage],
        tools: list[dict] | None,
        skill: Skill,
        trace: Trace,
        step: int,
    ) -> tuple[str, list[ToolCall]]:
        if scope := current_execution():
            scope.charge(model_calls=1, output_tokens=skill.max_tokens)
        request = ChatRequest(
            messages=messages,
            tools=tools,
            temperature=skill.temperature,
            max_tokens=skill.max_tokens,
            json_mode=tools is None,
            reasoning_effort=skill.reasoning_effort,
        )
        parts: list[str] = []
        calls: list[ToolCall] = []
        with activity(skill.name, "model"), trace.span("model", model.name, step=step) as span:
            async for chunk in model.stream(request):
                if isinstance(chunk, TextDelta):
                    parts.append(chunk.text)
                elif isinstance(chunk, ToolCallsReady):
                    calls.extend(chunk.calls)
                elif isinstance(chunk, Usage):
                    span.attrs["tokens"] = [chunk.prompt_tokens, chunk.completion_tokens]
            span.attrs["model"] = model.name
        return "".join(parts), calls


def _without_tools(messages: list[ChatMessage]) -> list[ChatMessage]:
    """把"模型调用工具 → 工具返回结果"改写成普通对话：工具结果变成用户消息，调用本身去掉。
    各家接口对"对话里有工具调用、请求里却没有 tools"的态度不一，改写后哪家都能收。"""
    calls = {c.id: c for m in messages for c in (m.tool_calls or [])}
    rewritten: list[ChatMessage] = []
    for message in messages:
        if message.role == "assistant" and message.tool_calls:
            continue
        if message.role == "tool":
            call = calls.get(message.tool_call_id or "")
            used = f"{call.name}({call.arguments})" if call else "工具"
            rewritten.append(ChatMessage.user(f"[你调用 {used} 得到的结果] {message.content}"))
        else:
            rewritten.append(message)
    rewritten.append(
        ChatMessage.user(
            "工具调用次数已经用完，不要再调用工具：根据已有的结果，直接输出最终的 JSON。"
        )
    )
    return rewritten


_ESCAPE = re.compile(r"\\([\s\S])")


def _fix_latex_escapes(text: str) -> str:
    """模型在 JSON 字符串里把 LaTeX 的反斜杠写成单个时（\\frac、\\times、\\triangle、\\right），
    \\f \\t \\b \\r 恰好是合法的 JSON 转义，解析后变成换页、制表、退格、回车，公式就坏了（学生看到 "rac{1}{3}"）。
    这四个转义后面紧跟字母时，不会是真的控制字符，补成双反斜杠；写对的 \\\\frac 不受影响。
    \\n 不处理：换行后面接字母（"第一步…\\nx=3"）是常见的正常写法。"""

    def fix(match: re.Match[str]) -> str:
        following = text[match.end() : match.end() + 1]
        if match.group(1) in "bfrt" and following.isascii() and following.isalpha():
            return "\\\\" + match.group(1)
        return match.group(0)

    return _ESCAPE.sub(fix, text)


def _strip_fence(text: str) -> str:
    """模型有时会把 JSON 包在 ``` 代码块里，或者在后面多写几个字符（例如多一个 }）：
    只取第一个完整的 JSON 对象，不为这个让模型重写一遍。"""
    stripped = _FENCE.sub("", text.strip()).strip()
    start = stripped.find("{")
    if start < 0:
        return stripped
    try:
        _, end = json.JSONDecoder().raw_decode(stripped, start)
    except json.JSONDecodeError:
        # 本身就不是合法 JSON：原样交给校验，错误信息告诉模型错在哪
        end = stripped.rfind("}") + 1
    return stripped[start:end] if end > start else stripped
