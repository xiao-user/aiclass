"""练习里的提示：从模型来、缓存、不漏答案、各种出岔子时给通用提示、每日上限、并发只调一次。"""

import asyncio
import re
from datetime import date, timedelta

import pytest

from aigateway.content import load_knowledge_points
from aigateway.harness import Harness
from aigateway.harness.models import ModelRouter
from aigateway.harness.models.base import Tier
from aigateway.harness.models.scripted import ScriptedModel, ScriptedReply
from aigateway.harness.tools import MATH_TOOLS, ToolRegistry
from aigateway.main import build_container
from aigateway.practice import UnknownProblem
from aigateway.practice.hint import HintService, fallback_hint, leaks_answer


@pytest.fixture
def container(settings):
    return build_container(settings, router=ModelRouter({}))


@pytest.fixture
def points(settings):
    return load_knowledge_points(settings.content_dir)


def make_service(container, points, replies, **kwargs):
    model = ScriptedModel(replies)
    harness = Harness(ModelRouter({Tier.light: [model]}), ToolRegistry(MATH_TOOLS))
    return HintService(container.practice, harness, points, **kwargs), model


def pick(container, predicate):
    return next(
        e for e in container.practice._entries.values() if e.reference is not None and predicate(e)
    )


def choice_entry(container):
    return pick(container, lambda e: e.reference.kind == "choice" and len(e.problem.options) == 4)


def number_entry(container):
    """答案是一个两位以上的整数，并且题干里没出现过：写进提示就是漏了。"""
    return pick(
        container,
        lambda e: (
            e.reference.kind == "number"
            and re.fullmatch(r"\d{2,3}", e.reference.value) is not None
            and e.reference.value not in e.problem.stem
        ),
    )


def reply(text):
    return f'{{"hint": "{text}"}}'


async def test_the_hint_comes_from_the_model_and_is_cached(container, points):
    entry = choice_entry(container)
    service, model = make_service(container, points, [reply("想想这道题用到的定理。")])

    first = await service.hint(entry.problem.id, 1, client="a")
    second = await service.hint(entry.problem.id, 1, client="b")

    assert (first.level, first.hint, first.ai) == (1, "想想这道题用到的定理。", True)
    assert second == first
    assert len(model.requests) == 1, "同一道题同一级的提示，谁来要都一样，只生成一次"
    assert service.stats()["generated"] == 1
    assert service.stats()["cache_hits"] == 1


async def test_each_level_is_its_own_hint(container, points):
    entry = choice_entry(container)
    service, model = make_service(
        container, points, [reply("先看方向。"), reply("先求出一个中间量。")]
    )
    one = await service.hint(entry.problem.id, 1)
    two = await service.hint(entry.problem.id, 2)
    assert (one.hint, two.hint) == ("先看方向。", "先求出一个中间量。")
    assert len(model.requests) == 2
    prompts = [r.messages[-1].content for r in model.requests]
    assert "L1 方向" in prompts[0] and "L2 关键一步" in prompts[1]


async def test_the_model_is_shown_the_reference_but_the_response_never_has_it(container, points):
    entry = number_entry(container)
    service, model = make_service(container, points, [reply("想想这里用到的关系。")])
    response = await service.hint(entry.problem.id, 1)

    prompt = model.requests[0].messages[-1].content
    assert "参考答案" in prompt and entry.reference.value in prompt, (
        "要让提示是对的，模型得看得到答案"
    )
    assert entry.problem.stem in prompt
    assert set(response.to_wire()) == {"level", "hint", "ai"}
    assert entry.reference.value not in response.hint


async def test_a_hint_that_names_the_option_is_rewritten(container, points):
    entry = choice_entry(container)
    key = entry.reference.value.upper()
    service, model = make_service(
        container,
        points,
        [reply(f"这一题应选 {key}。"), reply("先看看哪个说法和图像的特征对不上。")],
    )
    response = await service.hint(entry.problem.id, 1)

    assert response.hint == "先看看哪个说法和图像的特征对不上。" and response.ai
    assert len(model.requests) == 2
    assert "上一条提示里写出了答案" in model.requests[1].messages[-1].content
    assert service.stats()["leaks_blocked"] == 1


async def test_a_hint_that_writes_the_numeric_answer_is_rewritten(container, points):
    entry = number_entry(container)
    answer = entry.reference.value
    service, _ = make_service(
        container,
        points,
        [reply(f"算出来是 {answer}。"), reply("先列出题目里的等量关系。")],
    )
    response = await service.hint(entry.problem.id, 2)
    assert response.hint == "先列出题目里的等量关系。" and response.ai


async def test_two_leaks_in_a_row_give_the_generic_hint(container, points):
    entry = choice_entry(container)
    key = entry.reference.value.upper()
    service, model = make_service(
        container, points, [reply(f"答案是 {key}。"), reply(f"应选 {key}。")]
    )
    response = await service.hint(entry.problem.id, 1)

    assert response.ai is False
    assert response.hint == fallback_hint(
        1, [p.name for p in points if p.id in entry.problem.knowledge_point_ids]
    )
    assert len(model.requests) == 2
    assert service.stats()["fallback"] == 1
    # 通用提示不进缓存：下次还会再试着生成
    again = await service.hint(entry.problem.id, 1)
    assert again.ai is False


async def test_a_model_error_gives_the_generic_hint(container, points):
    entry = choice_entry(container)
    service, _ = make_service(
        container,
        points,
        [ScriptedReply(fail=RuntimeError("boom")), ScriptedReply(fail=RuntimeError("boom"))],
    )
    response = await service.hint(entry.problem.id, 1)
    assert response.ai is False and response.hint
    assert service.stats()["errors"] == 1


async def test_output_that_is_not_json_is_repaired_once_then_falls_back(container, points):
    entry = choice_entry(container)
    service, model = make_service(container, points, ["随便说两句", "还是不是 JSON"])
    response = await service.hint(entry.problem.id, 1)
    assert response.ai is False
    assert len(model.requests) == 2, "改一次，改完还不行就放弃"


async def test_without_a_model_it_gives_the_generic_hint(container, points):
    entry = choice_entry(container)
    service = HintService(container.practice, container.harness, points)  # 没有任何模型
    response = await service.hint(entry.problem.id, 2)
    assert response.ai is False and response.level == 2


async def test_a_slow_model_gives_the_generic_hint(container, points):
    class Slow:
        name = "slow:model"

        async def stream(self, request):
            await asyncio.sleep(5)
            yield  # pragma: no cover

    entry = choice_entry(container)
    harness = Harness(ModelRouter({Tier.light: [Slow()]}), ToolRegistry(MATH_TOOLS))
    service = HintService(container.practice, harness, points, timeout_s=0.05)
    response = await asyncio.wait_for(service.hint(entry.problem.id, 1), timeout=3)
    assert response.ai is False


async def test_the_daily_cap_switches_to_generic_hints_and_resets_tomorrow(container, points):
    day = [date(2026, 10, 9)]
    a, b, c = list(container.practice._entries)[:3]
    service, _ = make_service(
        container,
        points,
        [reply("第一条。"), reply("第二条。"), reply("第三条。"), reply("第四条。")],
        daily_cap=2,
        today=lambda: day[0],
    )
    assert (await service.hint(a, 1, client="x")).ai
    assert (await service.hint(b, 1, client="x")).ai
    over = await service.hint(c, 1, client="x")
    assert over.ai is False, "今天这个客户端生成两条了，不再调模型，但不报错"
    assert (await service.hint(a, 1, client="x")).ai, "命中缓存的不占次数，也不受上限影响"
    assert (await service.hint(c, 1, client="y")).hint == "第三条。", "别的客户端不受影响"

    day[0] += timedelta(days=1)
    service._cache.clear()
    tomorrow = await service.hint(b, 1, client="x")
    assert (tomorrow.ai, tomorrow.hint) == (True, "第四条。"), "第二天重新计数"


async def test_concurrent_requests_for_the_same_hint_call_the_model_once(container, points):
    entry = choice_entry(container)
    service, model = make_service(container, points, [reply("只生成一次。")])
    results = await asyncio.gather(
        *(service.hint(entry.problem.id, 1, client=f"c{i}") for i in range(5))
    )
    assert {r.hint for r in results} == {"只生成一次。"}
    assert len(model.requests) == 1


async def test_a_caller_that_goes_away_does_not_kill_the_generation(container, points):
    entry = choice_entry(container)
    service, model = make_service(container, points, [reply("没被取消。")])
    first = asyncio.ensure_future(service.hint(entry.problem.id, 1))
    await asyncio.sleep(0)
    first.cancel()
    with pytest.raises(asyncio.CancelledError):
        await first
    second = await service.hint(entry.problem.id, 1)
    assert second.hint == "没被取消。"
    assert len(model.requests) == 1


async def test_unknown_problems_are_refused(container, points):
    service, model = make_service(container, points, [])
    with pytest.raises(UnknownProblem):
        await service.hint("no-such-problem", 1)
    assert not model.requests


class TestLeakCheck:
    def test_option_letters_written_out_are_leaks(self, container):
        entry = choice_entry(container)
        for text in ("应选 B", "选C", "选择 d", "答案是 A", "答案：B", "正确选项是 B", "答案为 C"):
            assert leaks_answer(text, entry), text

    def test_talking_about_options_without_naming_one_is_fine(self, container):
        entry = choice_entry(container)
        for text in (
            "先看选项 A 和 B 哪个和题干矛盾。",
            "排除一个明显不对的，再比较剩下的。",
            "想想对称轴怎么求。",
        ):
            assert not leaks_answer(text, entry), text

    def test_the_text_of_the_right_option_is_a_leak(self, container):
        entry = pick(
            container,
            lambda e: (
                e.reference.kind == "choice"
                and len(
                    next(
                        o.text
                        for o in e.problem.options
                        if o.key.lower() == e.reference.value.lower()
                    )
                )
                >= 8
            ),
        )
        right = next(
            o.text for o in entry.problem.options if o.key.lower() == entry.reference.value.lower()
        )
        assert leaks_answer(f"其实就是：{right}", entry)

    def test_a_number_already_in_the_stem_is_not_a_leak(self, container):
        entry = pick(
            container,
            lambda e: (
                e.reference.kind == "number"
                and re.fullmatch(r"\d{2,3}", e.reference.value) is not None
                and re.search(rf"(?<![\d.]){e.reference.value}(?![\d.])", e.problem.stem)
                is not None
            ),
        )
        assert not leaks_answer(f"题目里的 {entry.reference.value} 先别急着用。", entry)

    def test_the_numeric_answer_is_a_leak(self, container):
        entry = number_entry(container)
        assert leaks_answer(f"所以结果是 {entry.reference.value}", entry)
        assert not leaks_answer("先把等量关系列出来。", entry)


class TestFallback:
    def test_it_names_the_topic_and_never_the_answer(self):
        one = fallback_hint(1, ["圆", "相似"])
        two = fallback_hint(2, ["圆"])
        assert "「圆」" in one and "「相似」" in one
        assert "「圆」" in two

    def test_without_a_known_topic_it_is_still_a_hint(self):
        assert fallback_hint(1, [])
        assert fallback_hint(2, [])
        assert fallback_hint(1, []) != fallback_hint(2, [])
