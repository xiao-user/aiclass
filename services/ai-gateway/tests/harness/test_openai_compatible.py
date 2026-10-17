"""OpenAI 兼容模型的请求参数：light、vision 档关闭深度思考（docs/tech/ai-gateway.md 4.2）。"""

import asyncio
from types import SimpleNamespace
from typing import Any

from aigateway.config import Settings
from aigateway.harness.models import ChatMessage, ChatRequest, ModelRouter, TextDelta, Tier, Usage
from aigateway.harness.models.openai_compatible import OpenAICompatibleModel


class _EmptyStream:
    def __aiter__(self):
        return self

    async def __anext__(self):
        raise StopAsyncIteration

    async def close(self):
        pass


async def _request_kwargs(
    model: OpenAICompatibleModel, request: ChatRequest | None = None
) -> dict[str, Any]:
    """发一次请求，拿到传给 chat.completions.create 的参数（不联网）。"""
    captured: dict[str, Any] = {}

    async def create(**kwargs: Any) -> _EmptyStream:
        captured.update(kwargs)
        return _EmptyStream()

    model._client.chat.completions.create = create  # type: ignore[method-assign]
    async for _ in model.stream(request or ChatRequest([ChatMessage.user("你好")])):
        pass
    return captured


def _router(monkeypatch, provider: str, **models: str) -> ModelRouter:
    monkeypatch.setenv(f"LLM_{provider.upper()}_API_KEY", "test-key")
    return ModelRouter.from_settings(Settings(_env_file=None, **models))


async def test_light_tier_turns_off_thinking_on_zhipu(monkeypatch):
    router = _router(
        monkeypatch,
        "zhipu",
        model_light="zhipu:glm-4.7-flash",
        model_reasoning="zhipu:glm-5.3",
    )
    light = await _request_kwargs(router._tiers[Tier.light][0])
    assert light["extra_body"] == {"thinking": {"type": "disabled"}}
    # 备课、解题要想清楚：按模型默认（开着）
    reasoning = await _request_kwargs(router._tiers[Tier.reasoning][0])
    assert "extra_body" not in reasoning


async def test_reasoning_effort_only_for_reasoning_tier_on_zhipu(monkeypatch):
    router = _router(
        monkeypatch,
        "zhipu",
        model_light="zhipu:glm-4.7-flashx",
        model_reasoning="zhipu:glm-5.3",
        model_vision="zhipu:glm-4.6v",
        model_reasoning_effort="low",
    )
    reasoning = await _request_kwargs(router._tiers[Tier.reasoning][0])
    assert reasoning["extra_body"] == {"reasoning_effort": "low"}
    light = await _request_kwargs(router._tiers[Tier.light][0])
    assert light["extra_body"] == {"thinking": {"type": "disabled"}}
    # 读图照着抄，不用想：关掉思考（GLM-4.6V 读一页从 38 秒变成 7 秒），推理程度不传
    vision = await _request_kwargs(router._tiers[Tier.vision][0])
    assert vision["extra_body"] == {"thinking": {"type": "disabled"}}
    # 别的服务商没有这个参数
    deepseek = _router(
        monkeypatch,
        "deepseek",
        model_reasoning="deepseek:deepseek-reasoner",
        model_reasoning_effort="low",
    )
    assert "extra_body" not in await _request_kwargs(deepseek._tiers[Tier.reasoning][0])


async def test_models_that_always_think_get_the_lowest_effort(monkeypatch):
    # GLM-5.3 系列关不掉思考，传 thinking.type=disabled 会报错：改为推理程度最低
    router = _router(
        monkeypatch,
        "zhipu",
        model_light="zhipu:glm-5.3-flash,zhipu:GLM-5.3-FlashX,zhipu:glm-5.2",
        model_reasoning="zhipu:glm-5.3-flash",
        model_vision="zhipu:glm-5.3-flash",
        model_reasoning_effort="high",
    )
    flash, flashx, glm52 = [await _request_kwargs(m) for m in router._tiers[Tier.light]]
    assert flash["extra_body"] == {"reasoning_effort": "low"}
    assert flashx["extra_body"] == {"reasoning_effort": "low"}
    # GLM-5.2 关得掉，照常关
    assert glm52["extra_body"] == {"thinking": {"type": "disabled"}}
    vision = await _request_kwargs(router._tiers[Tier.vision][0])
    assert vision["extra_body"] == {"reasoning_effort": "low"}
    # reasoning 档按配置
    reasoning = await _request_kwargs(router._tiers[Tier.reasoning][0])
    assert reasoning["extra_body"] == {"reasoning_effort": "high"}


async def test_each_provider_has_its_own_switch(monkeypatch):
    dashscope = _router(monkeypatch, "dashscope", model_light="dashscope:qwen-plus")
    kwargs = await _request_kwargs(dashscope._tiers[Tier.light][0])
    assert kwargs["extra_body"] == {"enable_thinking": False}
    # 没有这个开关的服务商不传，免得请求被拒
    deepseek = _router(monkeypatch, "deepseek", model_light="deepseek:deepseek-chat")
    assert "extra_body" not in await _request_kwargs(deepseek._tiers[Tier.light][0])


async def test_request_effort_override_is_isolated_and_unsupported_provider_ignores_it(monkeypatch):
    router = _router(
        monkeypatch, "zhipu", model_verify="zhipu:glm-5.3-flash", model_verify_effort="high"
    )
    model = router._tiers[Tier.verify][0]
    request = ChatRequest([ChatMessage.user("核验一个微问题")], reasoning_effort="low")
    assert (await _request_kwargs(model, request))["extra_body"]["reasoning_effort"] == "low"
    # 后续整题复核仍使用 high；请求去图后的备用路径也保留当前请求策略。
    assert (await _request_kwargs(model))["extra_body"]["reasoning_effort"] == "high"
    assert request.without_images("无图").reasoning_effort == "low"
    other = _router(monkeypatch, "deepseek", model_verify="deepseek:deepseek-reasoner")
    assert "extra_body" not in await _request_kwargs(other._tiers[Tier.verify][0], request)


def _chunk(content=None, thinking=None, finish=None, usage=None, empty=False):
    delta = SimpleNamespace(content=content, tool_calls=None, reasoning_content=thinking)
    choices = [] if empty else [SimpleNamespace(delta=delta, finish_reason=finish)]
    return SimpleNamespace(choices=choices, usage=usage)


class _Chunks:
    """按顺序吐出片段，每个片段前等一小会儿（模拟排队、思考、输出的先后）。"""

    def __init__(self, steps: list[tuple[float, Any]]) -> None:
        self._steps = iter(steps)
        self.closed = False

    def __aiter__(self):
        return self

    async def close(self):
        self.closed = True

    async def __anext__(self):
        try:
            wait, chunk = next(self._steps)
        except StopIteration:
            raise StopAsyncIteration from None
        await asyncio.sleep(wait)
        return chunk


async def _run(model: OpenAICompatibleModel, steps: list[tuple[float, Any]]) -> list[Any]:
    async def create(**kwargs: Any) -> _Chunks:
        return _Chunks(steps)

    model._client.chat.completions.create = create  # type: ignore[method-assign]
    return [c async for c in model.stream(ChatRequest([ChatMessage.user("你好")]))]


async def test_usage_reports_thinking_cache_and_when_the_first_chunk_came(monkeypatch):
    model = _router(monkeypatch, "zhipu", model_light="zhipu:glm-5.3-flash")._tiers[Tier.light][0]
    usage = SimpleNamespace(
        prompt_tokens=2900,
        completion_tokens=160,
        completion_tokens_details=SimpleNamespace(reasoning_tokens=120),
        prompt_tokens_details=SimpleNamespace(cached_tokens=0),
    )
    chunks = await _run(
        model,
        [
            (0.05, _chunk(thinking="先想一想")),  # 先想（不展示）
            (0.10, _chunk(content="好")),  # 再写
            (0.0, _chunk(finish="stop")),
            (0.0, _chunk(usage=usage, empty=True)),
        ],
    )
    assert [c.text for c in chunks if isinstance(c, TextDelta)] == ["好"]
    reported = next(c for c in chunks if isinstance(c, Usage))
    assert (reported.prompt_tokens, reported.completion_tokens) == (2900, 160)
    # 思考 token 和缓存命中单独列出来（0 = 服务商报告了、但没命中）
    assert (reported.reasoning_tokens, reported.cached_tokens) == (120, 0)
    # 思考片段就算"收到第一个片段"；正文片段更晚：等待里有多少是在想，靠这两个数看出来
    assert reported.first_chunk_ms is not None and reported.first_content_ms is not None
    assert reported.first_chunk_ms >= 40
    assert reported.first_content_ms - reported.first_chunk_ms >= 80


async def test_usage_without_details_leaves_them_unknown(monkeypatch):
    # 别的服务商（或旧接口）不报告思考 / 缓存：是 None，不是 0——"没报告"和"报告了 0"不能混
    model = _router(monkeypatch, "deepseek", model_light="deepseek:deepseek-chat")._tiers[
        Tier.light
    ][0]
    usage = SimpleNamespace(prompt_tokens=50, completion_tokens=5)
    chunks = await _run(
        model, [(0.0, _chunk(content="好")), (0.0, _chunk(finish="stop", usage=usage))]
    )
    reported = next(c for c in chunks if isinstance(c, Usage))
    assert (reported.reasoning_tokens, reported.cached_tokens) == (None, None)
    assert reported.first_content_ms is not None


async def test_the_response_is_closed_when_the_caller_stops_reading_early(monkeypatch):
    """只差一个记账用的字段时，调用方不再读下去：响应要当场关掉，不能留给垃圾回收
    （事件循环收尾时并发关闭 SDK 和 httpx 的几层生成器，会报 aclose() already running）。"""
    model = _router(monkeypatch, "zhipu", model_light="zhipu:glm-5.3-flash")._tiers[Tier.light][0]
    chunks = _Chunks([(0.0, _chunk(content="好")), (0.0, _chunk(content="还有")), (5.0, None)])

    async def create(**kwargs: Any) -> _Chunks:
        return chunks

    model._client.chat.completions.create = create  # type: ignore[method-assign]
    stream = model.stream(ChatRequest([ChatMessage.user("你好")]))
    first = await anext(stream)
    assert isinstance(first, TextDelta) and not chunks.closed
    await stream.aclose()
    assert chunks.closed
