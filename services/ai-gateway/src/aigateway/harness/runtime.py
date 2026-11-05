"""Harness：运行技能的统一入口。

- run()：结构化输出。模型可以调用技能声明的工具；输出按 Pydantic 模型校验，不合格时把错误告诉模型让它修一次
- stream_object()：同样的结构化输出，但边生成边读：字段一写完就交出，文字字段逐段交出；不带工具、不修复
所有运行都留下追踪记录。
"""

from __future__ import annotations

import asyncio
import json
import logging
import re
from collections.abc import AsyncIterator, Collection
from typing import Any, TypeVar

from pydantic import BaseModel, ValidationError

from ..ops.context import skill_name
from .execution import RuntimePolicyError, current_execution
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
from .objects import ObjectEvent, ObjectStreamParser, drop_trailing_commas
from .progress import activity
from .skill import Skill
from .tools.base import ToolRegistry
from .tracing import Trace, record_usage

log = logging.getLogger(__name__)

In = TypeVar("In")
Out = TypeVar("Out", bound=BaseModel)

_FENCE = re.compile(r"^```(?:json)?\s*|\s*```$", re.MULTILINE)

# stream_object(settle_usage=True) 关流以后，在后台读完剩下的流最多等多久（拿到用量）
SETTLE_USAGE_S = 15.0
# 还在后台读的流：留着引用，免得任务被垃圾回收；测试可以等它们读完
_settling: set[asyncio.Task] = set()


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
        token = skill_name.set(skill.name)
        try:
            if scope := current_execution():
                scope.skill(skill.name)
            trace = trace or Trace(skill.name)
            model = self._model(skill, trace)
            messages = _structured_messages(skill, data)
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
                    text, calls = await self._complete(
                        model, messages, step_tools, skill, trace, step
                    )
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
                                _fix_latex_escapes(_strip_fence(drop_trailing_commas(text)))
                            )
                    except ValidationError as error:
                        trace.event("step", "invalid_output", errors=str(error)[:500])
                        if repairs >= skill.max_repairs:
                            raise SkillError(f"{skill.name}: invalid output") from error
                        repairs += 1
                        messages.append(ChatMessage(role="assistant", content=text))
                        messages.append(ChatMessage.user(_repair_request(error)))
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
        finally:
            skill_name.reset(token)

    async def stream_object(
        self,
        skill: Skill[In, BaseModel],
        data: In,
        *,
        stream_strings: Collection[str] = (),
        stream_items: Collection[str] = (),
        trace: Trace | None = None,
        settle_usage: bool = False,
    ) -> AsyncIterator[ObjectEvent]:
        """结构化输出的流式读取：每个字段一写完就交出（`FieldDone`），`stream_strings` 里的文字字段
        还逐段交出（`FieldDelta`），不等整个对象写完。提示、预算、活动、追踪和 `run()` 一样。
        `stream_items` 里的顶层数组还逐项交出（`ItemDone`）。

        不带工具，也不做修复重试：输出不合格就抛错（`SkillError`）或只交出读到的那些字段，
        由调用方决定怎么办——学生正在等，重写一遍的代价比降级大。对象合不合格（字段缺不缺、
        各字段之间对不对）也由调用方按 `skill.output` 自己校验。

        调用方读完需要的字段就关掉这个流时，默认模型那一头当场断开。服务商在最后一个片段里才给用量，
        所以这样的调用记不上用量。`settle_usage` 为真时改成在后台把剩下的部分读完（最多
        `SETTLE_USAGE_S` 秒），模型路由照常记下用量和首字时间；只适合关流时剩得不多的调用（讲题决策、
        答疑、板书）。被取消、出错仍当场断开。"""
        if scope := current_execution():
            scope.skill(skill.name)
            scope.charge(model_calls=1, output_tokens=skill.max_tokens)
        trace = trace or Trace(skill.name)
        model = self._model(skill, trace)
        request = ChatRequest(
            messages=_structured_messages(skill, data),
            temperature=skill.temperature,
            max_tokens=skill.max_tokens,
            json_mode=True,
            reasoning_effort=skill.reasoning_effort,
        )
        parser = ObjectStreamParser(stream_strings, stream_items)
        closed = False
        upstream = model.stream(request)
        settling = False
        try:
            with activity(skill.name, "model"), trace.span("model", model.name) as span:
                try:
                    while True:
                        token = skill_name.set(skill.name)
                        try:
                            chunk = await anext(upstream)
                        except StopAsyncIteration:
                            break
                        finally:
                            skill_name.reset(token)
                        if isinstance(chunk, TextDelta):
                            try:
                                events = parser.feed(chunk.text)
                            except ValueError as error:
                                raise SkillError(
                                    f"{skill.name}: invalid output ({error})"
                                ) from error
                            for event in events:
                                yield event
                        elif isinstance(chunk, Usage):
                            record_usage(span, chunk)
                except GeneratorExit:
                    # 调用方不要后面的字段了（例如只差一个记账用的字段，等得太久）：不是失败，
                    # 只是不再读下去；模型那一头当场断开，或者（settle_usage）在后台读完再断开
                    closed = True
                    settling = settle_usage and _settle_in_background(upstream, skill.name)
            trace.finish("closed" if closed else "ok")
        except BaseException as error:
            trace.finish(f"error: {error!r}")
            raise
        finally:
            if not settling:
                await upstream.aclose()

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
                    record_usage(span, chunk)
            span.attrs["model"] = model.name
        return "".join(parts), calls


def _settle_in_background(upstream: Any, skill: str) -> bool:
    """调用方不再读了：把模型的流交给后台任务读完，再断开。返回是否已经交出去。"""
    try:
        task = asyncio.get_running_loop().create_task(_settle(upstream, skill))
    except RuntimeError:
        return False
    _settling.add(task)
    task.add_done_callback(_settling.discard)
    return True


async def _settle(upstream: Any, skill: str) -> None:
    """读完剩下的片段（只为让模型路由在流正常结束时记下用量）；读不完就断开，和不读一样不记。"""
    token = skill_name.set(skill)
    try:
        async with asyncio.timeout(SETTLE_USAGE_S):
            async for _ in upstream:
                pass
    except Exception as error:
        log.debug("usage of %s not settled: %r", skill, error)
    finally:
        skill_name.reset(token)
        await upstream.aclose()


def _structured_messages(skill: Skill, data: object) -> list[ChatMessage]:
    """结构化输出的提示：技能的指令 + 输出结构（JSON Schema）+ 技能自己组织的消息。"""
    schema = json.dumps(skill.output.model_json_schema(), ensure_ascii=False)
    return [
        ChatMessage.system(
            f"{skill.system_prompt()}\n\n只输出一个 JSON 对象，符合以下 JSON Schema：\n{schema}"
        ),
        *skill.build_messages(data),
    ]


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


_POSITION = re.compile(r"line (\d+) column (\d+)")


def _repair_request(error: ValidationError) -> str:
    """带着错误让模型改。JSON 语法错误只给出错位置附近的一小段，不把整份输出再贴一遍：pydantic 的错误里
    `input` 是整份文本，模型照着重抄，常把同一处错误原样抄回来（2026-10-17 一次备课三次都错在同一处）。
    位置是按 UTF-8 字节数的（一个汉字 3 个字节），要换算成字符。"""
    problems: list[object] = []
    for item in error.errors(include_url=False):
        if item.get("type") != "json_invalid":
            problems.append(item)
            continue
        text, message = str(item.get("input", "")), str(item.get("msg", ""))
        found = _POSITION.search(message)
        if found is None:
            problems.append(message)
            continue
        lines = text.encode("utf-8").split(b"\n")
        line, column = int(found.group(1)), int(found.group(2))
        offset = sum(len(b) + 1 for b in lines[: line - 1]) + column - 1
        at = len(text.encode("utf-8")[:offset].decode("utf-8", errors="ignore"))
        problems.append(
            f"{message}；出错的地方在这里：「{text[max(0, at - 80) : at]}⟨这里⟩{text[at : at + 40]}」"
        )
    return f"上面的输出不符合要求：{problems}。请只输出修正后的完整 JSON。"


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
