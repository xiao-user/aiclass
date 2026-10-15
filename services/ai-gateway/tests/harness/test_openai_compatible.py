"""OpenAI 兼容模型的请求参数：light、vision 档关闭深度思考（docs/tech/ai-gateway.md 4.2）。"""

from typing import Any

from aigateway.config import Settings
from aigateway.harness.models import ChatMessage, ChatRequest, ModelRouter, Tier
from aigateway.harness.models.openai_compatible import OpenAICompatibleModel


class _EmptyStream:
    def __aiter__(self):
        return self

    async def __anext__(self):
        raise StopAsyncIteration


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
