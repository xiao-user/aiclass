"""按档位选择模型。

主模型在输出第一个片段之前失败或迟迟没有输出时，自动换备用模型；连续失败的模型先歇一会儿（熔断）。
每次成功的调用记到用量统计里。
"""

from __future__ import annotations

import asyncio
import logging
import time
from collections.abc import AsyncIterator, Callable, Mapping, Sequence
from datetime import UTC, datetime

from ...config import Settings
from ...ops import UsageMeter
from .base import ChatModel, ChatRequest, ModelChunk, ModelUnavailableError, Tier, Usage
from .openai_compatible import OpenAICompatibleModel

log = logging.getLogger(__name__)


# 服务商说"没钱了"的报错（智谱 429 code 1113「余额不足或无可用资源包」等）：不是偶发故障，不充值不会好
_BILLING_MARKERS = ("余额不足", "无可用资源包", "insufficient balance", "insufficient_quota")
_BILLING_LOG_EVERY_S = 600.0


def is_billing_problem(error: object) -> bool:
    text = str(error).lower()
    return any(marker in text for marker in _BILLING_MARKERS)


class ModelHealth:
    """熔断：一个模型连续失败达到次数，冷却期内先不用它，免得每个请求都先等一遍超时。

    所有模型都在冷却时照旧全试一遍：总比直接拒绝学生强。

    也记下每个模型最近一次的报错（`/v1/admin/status`、开发环境的 `/healthz` 能看到）：
    账户余额用完这类问题，学生那边只是"AI 暂时不可用"，不查就不知道原因。
    """

    def __init__(
        self,
        failures: int = 3,
        cooldown_s: float = 30.0,
        clock: Callable[[], float] = time.monotonic,
    ) -> None:
        self._failures = failures
        self._cooldown_s = cooldown_s
        self._clock = clock
        self._streak: dict[str, int] = {}
        self._resume_at: dict[str, float] = {}
        self._last_error: dict[str, tuple[float, str]] = {}
        self._billing_logged_at = -_BILLING_LOG_EVERY_S

    def usable(self, name: str) -> bool:
        return self._clock() >= self._resume_at.get(name, 0.0)

    def report(self) -> dict[str, dict[str, object]]:
        """现在有问题的模型：连续失败次数、是不是在冷却、最近一次报错。"""
        return {
            name: {
                "failures_in_a_row": streak,
                "resting": not self.usable(name),
                "billing": is_billing_problem(self._last_error.get(name, (0, ""))[1]),
                "last_error": self._last_error.get(name, (0, ""))[1],
                "last_error_at": datetime.fromtimestamp(
                    self._last_error[name][0], tz=UTC
                ).isoformat(timespec="seconds")
                if name in self._last_error
                else None,
            }
            for name, streak in self._streak.items()
        }

    def succeeded(self, name: str) -> None:
        self._streak.pop(name, None)
        self._resume_at.pop(name, None)
        self._last_error.pop(name, None)

    def failed(self, name: str, error: object = None) -> None:
        streak = self._streak.get(name, 0) + 1
        self._streak[name] = streak
        if error is not None:
            self._last_error[name] = (time.time(), str(error)[:300])
            now = self._clock()
            if is_billing_problem(error) and now - self._billing_logged_at >= _BILLING_LOG_EVERY_S:
                self._billing_logged_at = now
                log.error(
                    "model provider says the account has no balance or resource package (%s): "
                    "top it up — until then every call to this provider fails",
                    name,
                )
        if self._failures and streak >= self._failures:
            self._resume_at[name] = self._clock() + self._cooldown_s
            log.warning(
                "model %s failed %d times in a row: resting %.0fs", name, streak, self._cooldown_s
            )


NO_IMAGE_NOTE = "（这道题带有配图，但你看不到图片：不要对图中的内容做没有依据的断言。）"


def _sees_images(model: ChatModel) -> bool:
    # 没有声明的模型（测试用的脚本模型等）按"能看图"处理
    return getattr(model, "accepts_images", True)


class FallbackModel:
    """依次尝试多个模型。已经开始输出之后出错，不再切换（学生已经看到了内容）。

    请求里带图片时：能看图的模型排在前面；排到不能看图的模型时，把图片去掉、只发文字（总比没有回答强）。"""

    def __init__(
        self,
        models: Sequence[ChatModel],
        *,
        tier: Tier | None = None,
        first_chunk_s: float = 0.0,
        health: ModelHealth | None = None,
        meter: UsageMeter | None = None,
    ) -> None:
        if not models:
            raise ValueError("FallbackModel 至少需要一个模型")
        self._models = list(models)
        self._tier = tier
        self._first_chunk_s = first_chunk_s
        self._health = health or ModelHealth(failures=0)
        self._meter = meter
        self.name = self._models[0].name

    async def stream(self, request: ChatRequest) -> AsyncIterator[ModelChunk]:
        candidates = [m for m in self._models if self._health.usable(m.name)] or self._models
        if request.has_images:
            candidates = sorted(candidates, key=lambda m: not _sees_images(m))  # 稳定排序
        last_error: Exception | None = None
        for model in candidates:
            started = False
            usage: Usage | None = None
            began = time.perf_counter()
            sent = request
            if request.has_images and not _sees_images(model):
                sent = request.without_images(NO_IMAGE_NOTE)
            iterator = model.stream(sent).__aiter__()
            try:
                while True:
                    try:
                        if started or not self._first_chunk_s:
                            chunk = await anext(iterator)
                        else:
                            async with asyncio.timeout(self._first_chunk_s):
                                chunk = await anext(iterator)
                    except StopAsyncIteration:
                        break
                    started = True
                    self.name = model.name
                    if isinstance(chunk, Usage):
                        usage = chunk
                    yield chunk
                self._health.succeeded(model.name)
                self._record(model, usage, began)
                return
            except Exception as error:
                self._health.failed(model.name, error)
                if started:
                    raise
                last_error = error
                reason = "no first chunk in time" if isinstance(error, TimeoutError) else error
                log.warning("model %s failed before first chunk: %s", model.name, reason)
            finally:
                aclose = getattr(iterator, "aclose", None)
                if aclose is not None:
                    await aclose()
        raise ModelUnavailableError(f"all models failed: {last_error}") from last_error

    def _record(self, model: ChatModel, usage: Usage | None, began: float) -> None:
        if self._meter is None or usage is None:
            return
        self._meter.record(
            tier=self._tier.value if self._tier else "-",
            model=model.name,
            prompt=usage.prompt_tokens,
            completion=usage.completion_tokens,
            ms=(time.perf_counter() - began) * 1000,
            first_chunk_ms=usage.first_chunk_ms,
        )


def _specs(text: str) -> set[str]:
    return {s.strip().lower() for s in text.split(",") if s.strip()}


def _effort(settings: Settings, tier: Tier) -> str | None:
    """reasoning、verify、solve 档要想，但不能想太久；其他档不传（关闭思考，或最低推理程度）。"""
    if tier is Tier.reasoning:
        return settings.model_reasoning_effort or None
    if tier is Tier.verify:
        return settings.model_verify_effort or settings.model_reasoning_effort or None
    if tier is Tier.solve:
        return (
            settings.model_solve_effort
            or settings.model_verify_effort
            or settings.model_reasoning_effort
            or None
        )
    return None


class ModelRouter:
    def __init__(
        self,
        tiers: Mapping[Tier, Sequence[ChatModel]],
        *,
        first_chunk_s: Mapping[Tier, float] | None = None,
        health: ModelHealth | None = None,
        meter: UsageMeter | None = None,
    ) -> None:
        self._tiers = {tier: list(models) for tier, models in tiers.items() if models}
        self._first_chunk_s = dict(first_chunk_s or {})
        self.health = health or ModelHealth()
        # 用量统计：create_app 会接上；没接时不统计
        self.meter = meter

    @classmethod
    def from_settings(cls, settings: Settings, meter: UsageMeter | None = None) -> ModelRouter:
        providers = settings.providers
        tiers: dict[Tier, list[ChatModel]] = {}
        specs = _specs(settings.model_vision) | _specs(settings.model_image_capable)
        for tier, spec in (
            (Tier.light, settings.model_light),
            (Tier.reasoning, settings.model_reasoning),
            (Tier.vision, settings.model_vision),
            (Tier.verify, settings.model_verify),
            (Tier.solve, settings.model_solve),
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
                        # light 档回应学生要快，vision 档照着抄题想了也不更准：都关闭深度思考
                        thinking=tier in (Tier.reasoning, Tier.verify, Tier.solve),
                        effort=_effort(settings, tier),
                        accepts_images=tier is Tier.vision or item.lower() in specs,
                    )
                )
        return cls(
            tiers,
            first_chunk_s={
                Tier.light: settings.model_first_chunk_light_s,
                Tier.vision: settings.model_first_chunk_vision_s,
                Tier.reasoning: settings.model_first_chunk_reasoning_s,
                Tier.verify: settings.model_first_chunk_verify_s,
                Tier.solve: settings.model_first_chunk_solve_s,
            },
            health=ModelHealth(settings.model_breaker_failures, settings.model_breaker_cooldown_s),
            meter=meter,
        )

    def _models(self, tier: Tier) -> list[ChatModel]:
        models = self._tiers.get(tier)
        if not models and tier is Tier.solve:
            models = self._tiers.get(Tier.verify)  # 没单独配出题核验的模型：用 verify 档
            tier = Tier.verify
        if not models and tier is Tier.verify:
            models = self._tiers.get(Tier.reasoning)  # 没单独配第二意见的模型：用 reasoning 档
        return models or []

    def available(self, tier: Tier) -> bool:
        return bool(self._models(tier))

    def get(self, tier: Tier, *, first_chunk_s: float | None = None) -> ChatModel:
        models = self._models(tier)
        if not models:
            raise ModelUnavailableError(f"no model configured for tier {tier}")
        return FallbackModel(
            models,
            tier=tier,
            first_chunk_s=self._first_chunk_s.get(tier, 0.0)
            if first_chunk_s is None
            else first_chunk_s,
            health=self.health,
            meter=self.meter,
        )

    def describe(self) -> dict[str, list[str]]:
        return {tier.value: [m.name for m in models] for tier, models in self._tiers.items()}
