"""按档位选择模型；主模型在输出第一个片段之前失败时，自动换备用模型。"""

from __future__ import annotations

import logging
from collections.abc import AsyncIterator, Mapping, Sequence

from ...config import Settings
from .base import ChatModel, ChatRequest, ModelChunk, ModelUnavailableError, Tier
from .openai_compatible import OpenAICompatibleModel

log = logging.getLogger(__name__)


class FallbackModel:
    """依次尝试多个模型。已经开始输出之后出错，不再切换（学生已经看到了内容）。"""

    def __init__(self, models: Sequence[ChatModel]) -> None:
        if not models:
            raise ValueError("FallbackModel 至少需要一个模型")
        self._models = list(models)
        self.name = self._models[0].name

    async def stream(self, request: ChatRequest) -> AsyncIterator[ModelChunk]:
        last_error: Exception | None = None
        for model in self._models:
            started = False
            try:
                async for chunk in model.stream(request):
                    started = True
                    self.name = model.name
                    yield chunk
                return
            except Exception as error:
                if started:
                    raise
                last_error = error
                log.warning("model %s failed before first chunk: %s", model.name, error)
        raise ModelUnavailableError(f"all models failed: {last_error}") from last_error


class ModelRouter:
    def __init__(self, tiers: Mapping[Tier, Sequence[ChatModel]]) -> None:
        self._tiers = {tier: list(models) for tier, models in tiers.items() if models}

    @classmethod
    def from_settings(cls, settings: Settings) -> ModelRouter:
        providers = settings.providers
        tiers: dict[Tier, list[ChatModel]] = {}
        for tier, spec in (
            (Tier.light, settings.model_light),
            (Tier.reasoning, settings.model_reasoning),
            (Tier.vision, settings.model_vision),
        ):
            for item in (s.strip() for s in spec.split(",") if s.strip()):
                provider_name, _, model_name = item.partition(":")
                provider = providers.get(provider_name.lower())
                if provider is None or not model_name:
                    log.warning("skip model %r: provider not configured", item)
                    continue
                tiers.setdefault(tier, []).append(
                    OpenAICompatibleModel(
                        provider,
                        model_name,
                        timeout_s=settings.model_timeout_s,
                        # light 档回应学生，要快：关闭深度思考
                        thinking=tier is not Tier.light,
                        effort=(
                            settings.model_reasoning_effort or None
                            if tier is Tier.reasoning
                            else None
                        ),
                    )
                )
        return cls(tiers)

    def available(self, tier: Tier) -> bool:
        return tier in self._tiers

    def get(self, tier: Tier) -> ChatModel:
        models = self._tiers.get(tier)
        if not models:
            raise ModelUnavailableError(f"no model configured for tier {tier}")
        return FallbackModel(models)

    def describe(self) -> dict[str, list[str]]:
        return {tier.value: [m.name for m in models] for tier, models in self._tiers.items()}
