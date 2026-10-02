"""OpenAI 兼容模型的请求参数：light 档关闭深度思考（docs/tech/ai-gateway.md 4.2）。"""

from typing import Any

from aigateway.config import Settings
from aigateway.harness.models import ChatMessage, ChatRequest, ModelRouter, Tier
from aigateway.harness.models.openai_compatible import OpenAICompatibleModel


class _EmptyStream:
    def __aiter__(self):
        return self

    async def __anext__(self):
        raise StopAsyncIteration


async def _request_kwargs(model: OpenAICompatibleModel) -> dict[str, Any]:
    """发一次请求，拿到传给 chat.completions.create 的参数（不联网）。"""
    captured: dict[str, Any] = {}

    async def create(**kwargs: Any) -> _EmptyStream:
        captured.update(kwargs)
        return _EmptyStream()

    model._client.chat.completions.create = create  # type: ignore[method-assign]
    async for _ in model.stream(ChatRequest([ChatMessage.user("你好")])):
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


async def test_each_provider_has_its_own_switch(monkeypatch):
    dashscope = _router(monkeypatch, "dashscope", model_light="dashscope:qwen-plus")
    kwargs = await _request_kwargs(dashscope._tiers[Tier.light][0])
    assert kwargs["extra_body"] == {"enable_thinking": False}
    # 没有这个开关的服务商不传，免得请求被拒
    deepseek = _router(monkeypatch, "deepseek", model_light="deepseek:deepseek-chat")
    assert "extra_body" not in await _request_kwargs(deepseek._tiers[Tier.light][0])
