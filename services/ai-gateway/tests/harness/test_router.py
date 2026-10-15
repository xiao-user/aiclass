"""模型路由：首字超时换备用模型、熔断、用量统计。"""

import asyncio

import pytest

from aigateway.harness.models import ModelRouter, ScriptedModel, Tier
from aigateway.harness.models.base import (
    ChatMessage,
    ChatRequest,
    ModelUnavailableError,
    TextDelta,
)
from aigateway.harness.models.router import ModelHealth
from aigateway.ops import UsageMeter, client_label

REQUEST = ChatRequest(messages=[ChatMessage.user("你好")])


async def text_of(model) -> str:
    return "".join([c.text async for c in model.stream(REQUEST) if isinstance(c, TextDelta)])


class StuckModel:
    """连接上了，却迟迟不出第一个字。"""

    def __init__(self, name: str = "slow:model") -> None:
        self.name = name
        self.calls = 0

    async def stream(self, request):
        self.calls += 1
        await asyncio.sleep(30)
        yield TextDelta("太晚了")


class BrokenModel:
    def __init__(self, name: str = "bad:model") -> None:
        self.name = name
        self.calls = 0

    async def stream(self, request):
        self.calls += 1
        raise ConnectionError("boom")
        yield  # pragma: no cover


class DiesMidwayModel:
    name = "flaky:model"

    async def stream(self, request):
        yield TextDelta("你好，")
        raise ConnectionError("断了")


async def test_primary_that_stays_silent_is_replaced_by_the_backup():
    router = ModelRouter(
        {Tier.light: [StuckModel(), ScriptedModel(["备用回答"], name="ok:model")]},
        first_chunk_s={Tier.light: 0.05},
    )
    model = router.get(Tier.light)
    assert await text_of(model) == "备用回答"
    assert model.name == "ok:model"


async def test_no_first_chunk_timeout_means_waiting_for_the_model():
    router = ModelRouter({Tier.reasoning: [ScriptedModel(["想了很久"], name="slow:ok")]})
    assert await text_of(router.get(Tier.reasoning)) == "想了很久"


async def test_model_that_already_started_is_not_replaced():
    router = ModelRouter(
        {Tier.light: [DiesMidwayModel(), ScriptedModel(["备用"], name="ok:model")]}
    )
    seen = []
    with pytest.raises(ConnectionError):
        async for chunk in router.get(Tier.light).stream(REQUEST):
            seen.append(chunk)
    assert [c.text for c in seen] == ["你好，"]  # 学生已经看到的内容，不能再换一个模型接着说


async def test_all_models_failing_is_reported():
    router = ModelRouter({Tier.light: [BrokenModel("a:m"), BrokenModel("b:m")]})
    with pytest.raises(ModelUnavailableError):
        await text_of(router.get(Tier.light))


async def test_model_failing_repeatedly_rests_for_a_while():
    now = [0.0]
    bad = BrokenModel()
    router = ModelRouter(
        {Tier.light: [bad, ScriptedModel(["a", "b", "c", "d"], name="ok:model")]},
        health=ModelHealth(failures=2, cooldown_s=30, clock=lambda: now[0]),
    )
    for _ in range(2):
        await text_of(router.get(Tier.light))
    assert bad.calls == 2
    await text_of(router.get(Tier.light))
    assert bad.calls == 2  # 在歇着：不再先等它出错
    now[0] = 31
    await text_of(router.get(Tier.light))
    assert bad.calls == 3  # 冷却结束，再给它一次机会


async def test_when_every_model_is_resting_they_are_all_tried_anyway():
    now = [0.0]
    only = BrokenModel()
    router = ModelRouter(
        {Tier.light: [only]},
        health=ModelHealth(failures=1, cooldown_s=30, clock=lambda: now[0]),
    )
    for _ in range(2):
        with pytest.raises(ModelUnavailableError):
            await text_of(router.get(Tier.light))
    assert only.calls == 2


async def test_success_resets_the_failure_streak():
    now = [0.0]
    health = ModelHealth(failures=2, cooldown_s=30, clock=lambda: now[0])
    health.failed("m")
    health.succeeded("m")
    health.failed("m")
    assert health.usable("m")


async def test_calls_are_recorded_under_the_calling_client():
    meter = UsageMeter()
    router = ModelRouter({Tier.light: [ScriptedModel(["你好"], name="test:light")]}, meter=meter)
    token = client_label.set("ipad-liu")
    try:
        await text_of(router.get(Tier.light))
    finally:
        client_label.reset(token)
    snapshot = meter.snapshot()
    assert snapshot["clients"]["ipad-liu"]["calls"] == 1
    assert snapshot["models"]["test:light"]["calls"] == 1


async def test_verify_tier_uses_its_own_models_or_falls_back_to_reasoning():
    reasoning = ScriptedModel(["推理档"], name="test:reasoning")
    verify = ScriptedModel(["第二意见"], name="test:verify")
    both = ModelRouter({Tier.reasoning: [reasoning], Tier.verify: [verify]})
    assert await text_of(both.get(Tier.verify)) == "第二意见"
    assert await text_of(both.get(Tier.reasoning)) == "推理档"

    only_reasoning = ModelRouter(
        {Tier.reasoning: [ScriptedModel(["推理档"], name="test:reasoning")]}
    )
    assert only_reasoning.available(Tier.verify)  # 没单独配：用 reasoning 档
    assert await text_of(only_reasoning.get(Tier.verify)) == "推理档"

    nothing = ModelRouter({Tier.light: [ScriptedModel([], name="test:light")]})
    assert not nothing.available(Tier.verify)
    with pytest.raises(ModelUnavailableError):
        nothing.get(Tier.verify)


# ---------------------------------------------------------------- 题目配图：只有能看图的模型才收到图片

IMAGE = "data:image/jpeg;base64,AAAA"


class RecordingModel:
    def __init__(self, name: str, *, accepts_images: bool) -> None:
        self.name = name
        self.accepts_images = accepts_images
        self.requests: list[ChatRequest] = []

    async def stream(self, request):
        self.requests.append(request)
        yield TextDelta(f"{self.name} 的回答")


def figure_request() -> ChatRequest:
    return ChatRequest(messages=[ChatMessage.user_with_images("如图，求角 1", [IMAGE, IMAGE])])


async def drain(model, request) -> str:
    return "".join([c.text async for c in model.stream(request) if isinstance(c, TextDelta)])


async def test_requests_with_figures_try_the_models_that_can_see_them_first():
    blind = RecordingModel("text:only", accepts_images=False)
    seeing = RecordingModel("vision:ok", accepts_images=True)
    router = ModelRouter({Tier.reasoning: [blind, seeing]})  # 配置里文字模型排在前面
    assert await drain(router.get(Tier.reasoning), figure_request()) == "vision:ok 的回答"
    assert blind.requests == [] and seeing.requests[0].has_images


async def test_a_model_that_cannot_see_gets_the_text_and_a_note_not_the_images():
    blind = RecordingModel("text:only", accepts_images=False)
    router = ModelRouter({Tier.reasoning: [blind]})
    await drain(router.get(Tier.reasoning), figure_request())
    sent = blind.requests[0]
    assert not sent.has_images
    content = sent.messages[0].content
    assert isinstance(content, str) and "如图，求角 1" in content and "看不到图片" in content


async def test_requests_without_figures_keep_the_configured_order():
    blind = RecordingModel("text:only", accepts_images=False)
    seeing = RecordingModel("vision:ok", accepts_images=True)
    router = ModelRouter({Tier.reasoning: [blind, seeing]})
    assert await drain(router.get(Tier.reasoning), REQUEST) == "text:only 的回答"


def test_models_in_the_vision_tier_or_listed_as_image_capable_can_see(monkeypatch):
    from aigateway.config import Settings

    monkeypatch.setenv("LLM_ZHIPU_API_KEY", "test-key")
    router = ModelRouter.from_settings(
        Settings(
            _env_file=None,
            model_reasoning="zhipu:glm-5.3-flash,zhipu:glm-5.3,zhipu:glm-x",
            model_vision="zhipu:glm-5.3-flash,zhipu:glm-4.6v",
            model_image_capable="zhipu:glm-x",
        )
    )
    sees = {m.name: m.accepts_images for m in router._tiers[Tier.reasoning]}
    # glm-5.3-flash 在 vision 档里配过 → 能看图；glm-5.3 没配 → 当文字模型用；glm-x 手动声明
    assert sees == {
        "zhipu:glm-5.3-flash": True,
        "zhipu:glm-5.3": False,
        "zhipu:glm-x": True,
    }
    assert all(m.accepts_images for m in router._tiers[Tier.vision])


# ---------------------------------------------------------------- 模型报错的记录：余额用完要看得出来

BILLING = (
    "Error code: 429 - {'error': {'code': '1113', 'message': '余额不足或无可用资源包,请充值。'}}"
)


class BrokeModel:
    def __init__(self, name: str = "zhipu:glm-5.3-flash") -> None:
        self.name = name

    async def stream(self, request):
        raise RuntimeError(BILLING)
        yield  # pragma: no cover


async def test_an_exhausted_account_is_logged_loudly_and_reported(caplog):
    router = ModelRouter({Tier.light: [BrokeModel()]})
    for _ in range(2):
        with pytest.raises(ModelUnavailableError):
            await drain(router.get(Tier.light), REQUEST)
    errors = [r for r in caplog.records if r.levelname == "ERROR"]
    assert len(errors) == 1 and "zhipu:glm-5.3-flash" in errors[0].getMessage()  # 不刷屏
    problem = router.health.report()["zhipu:glm-5.3-flash"]
    assert problem["billing"] is True and "余额不足" in problem["last_error"]
    assert problem["failures_in_a_row"] == 2 and problem["last_error_at"]


async def test_ordinary_failures_are_reported_too_but_not_as_billing(caplog):
    router = ModelRouter({Tier.light: [BrokenModel("bad:model")]})
    with pytest.raises(ModelUnavailableError):
        await drain(router.get(Tier.light), REQUEST)
    problem = router.health.report()["bad:model"]
    assert problem["billing"] is False and "boom" in problem["last_error"]
    assert not [r for r in caplog.records if r.levelname == "ERROR"]


async def test_a_model_that_recovers_leaves_the_report():
    flaky = ScriptedModel(["好了"], name="ok:model")
    router = ModelRouter({Tier.light: [BrokenModel("bad:model"), flaky]})
    assert await drain(router.get(Tier.light), REQUEST) == "好了"
    assert "bad:model" in router.health.report()
    router2 = ModelRouter({Tier.light: [flaky.__class__(["再来"], name="ok:model")]})
    await drain(router2.get(Tier.light), REQUEST)
    assert router2.health.report() == {}


async def test_first_chunk_override_is_per_request_and_does_not_relax_other_calls():
    class Delayed:
        name = "slow:valid"

        async def stream(self, request):
            await asyncio.sleep(0.04)
            yield TextDelta("primary")

    router = ModelRouter(
        {Tier.light: [Delayed(), ScriptedModel(["backup"])]}, first_chunk_s={Tier.light: 0.01}
    )
    assert await text_of(router.get(Tier.light, first_chunk_s=0.2)) == "primary"
    assert await text_of(router.get(Tier.light)) == "backup"
