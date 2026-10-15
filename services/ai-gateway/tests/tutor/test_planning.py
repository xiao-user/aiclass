"""备课服务：缓存、共用同一次备课、核对标准答案、复核队列。"""

import asyncio
import copy
import io
import json

import pytest
from PIL import Image

from aigateway.bank import Reference
from aigateway.figures import FigureLibrary
from aigateway.harness import Harness
from aigateway.harness.models import ModelRouter, ScriptedModel, Tier
from aigateway.harness.tools import MATH_TOOLS, ToolRegistry
from aigateway.ops import ReviewLog
from aigateway.protocol.problem import Problem, ProblemFigure, ProblemOption
from aigateway.tutor.planning import (
    PlanCache,
    PlanService,
    PreparedPlan,
    answers_agree,
    final_answer_of,
    plan_key,
)
from aigateway.tutor.skills import LessonPlan

PLAN = {
    "steps": [
        {
            "phase": "strategy",
            "question": "打八折，就是把原价乘以多少？",
            "answer": {
                "kind": "choice",
                "value": "a",
                "choices": [{"key": "a", "text": "0.8"}, {"key": "b", "text": "0.2"}],
            },
            "hints": ["想想「八折」是原价的几成。", "八折就是原价的 80%。"],
            "on_correct": "对，八折就是乘以 0.8。",
        },
        {
            "phase": "answer",
            "question": "那么售价是多少元？",
            "answer": {"kind": "number", "value": "160", "unit": "元"},
            "hints": ["用原价乘以 0.8。", "$200 \\times 0.8$ 等于多少？"],
            "on_correct": "完全正确！",
        },
    ],
    "final_answer": "售价是 160 元",
    "final_value": "160",
    "summary_title": "打折问题",
    "method_points": ["打几折就是乘以零点几"],
}

# 选择题：最后一步是选项，final_value 是选项 key
CHOICE_PLAN = copy.deepcopy(PLAN)
CHOICE_PLAN["steps"][1]["answer"] = {
    "kind": "choice",
    "value": "b",
    "choices": [{"key": "a", "text": "$120$"}, {"key": "b", "text": "$160$"}],
}
CHOICE_PLAN["final_value"] = "b"

SHIRT = Problem(id="prb_1", stem="一件衣服原价 200 元，打八折后售价是多少元？")
SHIRT_CHOICE = Problem(
    id="prb_2",
    stem="一件衣服原价 200 元，打八折后售价是（　　）元",
    options=[ProblemOption(key="a", text="$120$"), ProblemOption(key="b", text="$160$")],
)


def build(tmp_path, plans=(PLAN,), solve_value="160", cache=None, figures=None, **options):
    model = ScriptedModel(
        {
            "讲题脚本": [json.dumps(p, ensure_ascii=False) for p in plans],
            "独立解出": [
                json.dumps({"final_answer": "答案", "final_value": solve_value}, ensure_ascii=False)
                for _ in plans
            ],
        },
        name="test:reasoning",
    )
    harness = Harness(ModelRouter({Tier.reasoning: [model]}), ToolRegistry(MATH_TOOLS))
    review = ReviewLog(tmp_path / "review.jsonl")
    service = PlanService(
        harness=harness,
        catalog="",
        cache=cache or PlanCache(tmp_path / "plans"),
        review=review,
        figures=figures,
        **options,
    )
    return service, model, review


def asked(model: ScriptedModel, keyword: str) -> int:
    def system(request) -> str:
        return next(m.content for m in request.messages if m.role == "system")

    return sum(keyword in system(r) for r in model.requests)


async def test_two_requests_for_the_same_problem_share_one_plan(tmp_path):
    service, model, _ = build(tmp_path)
    first = service.ensure(SHIRT, "grade7")
    second = service.ensure(SHIRT.model_copy(update={"id": "other-id"}), "grade7")
    assert first is second
    prepared = await first
    assert prepared.plan.final_value == "160" and not prepared.uncertain
    assert (asked(model, "讲题脚本"), asked(model, "独立解出")) == (1, 1)


async def test_finished_plan_is_served_from_the_cache(tmp_path):
    service, model, _ = build(tmp_path)
    await service.ensure(SHIRT, "grade7")
    again = service.ensure(SHIRT, "grade7")
    assert again.done()  # 不用再等
    assert (await again).plan.summary_title == "打折问题"
    assert asked(model, "讲题脚本") == 1
    assert service.stats()["hits"] == 1


async def test_cache_survives_a_restart(tmp_path):
    service, _, _ = build(tmp_path)
    await service.ensure(SHIRT, "grade7")
    restarted, model, _ = build(tmp_path, plans=())
    prepared = await restarted.ensure(SHIRT, "grade7")
    assert prepared.plan.summary_title == "打折问题"
    assert model.requests == []


async def test_different_grade_or_digits_are_different_problems(tmp_path):
    other_price = SHIRT.model_copy(update={"stem": SHIRT.stem.replace("200", "250")})
    assert plan_key(SHIRT, "grade7") != plan_key(SHIRT, "grade8")
    assert plan_key(SHIRT, "grade7") != plan_key(other_price, "grade7")
    changed_option = SHIRT_CHOICE.model_copy(
        update={
            "options": [ProblemOption(key="a", text="$120$"), ProblemOption(key="b", text="$150$")]
        }
    )
    assert plan_key(SHIRT_CHOICE, "grade7") != plan_key(changed_option, "grade7")


async def test_prepare_in_advance_then_session_finds_it_ready(tmp_path):
    service, model, _ = build(tmp_path)
    service.prepare(SHIRT, "grade7")
    await asyncio.gather(*service._inflight.values())
    assert service.ensure(SHIRT, "grade7").done()
    assert asked(model, "讲题脚本") == 1


async def test_disagreeing_solutions_are_flagged_and_reviewed(tmp_path):
    service, _, review = build(tmp_path, solve_value="150")
    prepared = await service.ensure(SHIRT, "grade7", session_id="s1")
    assert prepared.uncertain
    item = review.recent()[0]
    assert item["kind"] == "solutions_disagree" and item["plan"] == "160" and item["solve"] == "150"
    assert item["session"] == "s1" and "原价 200 元" in item["stem"]


async def test_reference_plan_gets_an_independent_check_that_never_sees_the_reference(tmp_path):
    service, model, review = build(tmp_path, plans=(CHOICE_PLAN,))
    reference = Reference("choice", "b", "八折即 0.8，$200\\times0.8=160$。")
    prepared = await service.ensure(SHIRT_CHOICE, "grade7", reference)
    assert not prepared.uncertain and review.recent() == []
    # 标准答案和解析交给备课模型，但提示它不能原样抄给学生
    prompt = " ".join(str(m.content) for m in model.requests[0].messages)
    assert "参考答案：B" in prompt and "参考解析：八折即 0.8" in prompt

    # 备课交出去之后，后台另起一次独立求解：提示里没有标准答案，不然就不独立了
    await service.settle()
    assert asked(model, "独立解出") == 1
    solve = next(r for r in model.requests if "独立解出" in r.messages[0].content)
    seen = " ".join(str(m.content) for m in solve.messages)
    assert "参考答案" not in seen and "参考解析" not in seen and "参考解答" not in seen
    assert "八折即 0.8" not in seen and "一件衣服原价 200 元" in seen  # 题目本身当然在
    # 答案一致（160 就是选项 b）：复核队列里没有记录，核对了一道
    assert review.recent() == [] and service.stats()["reference_checks"] == {"checked": 1}


async def test_the_independent_check_does_not_hold_up_the_lesson(tmp_path):
    service, review = build_with_slow_verifier(tmp_path, verify_value="150", delay_s=0.3, grace_s=5)
    # grace_s=5：没有标准答案的题会等第二意见；有标准答案的题不等，核对和学生看到的讲题无关
    started = asyncio.get_running_loop().time()
    prepared = await service.ensure(SHIRT, "grade7", Reference("number", "160"))
    assert asyncio.get_running_loop().time() - started < 0.25
    assert not prepared.uncertain and review.recent() == []
    assert service.stats()["reference_checks"] == {}  # 还没回来
    await service.settle()
    assert service.stats()["reference_checks"] == {"checked": 1, "suspect": 1}


async def test_disputed_reference_goes_to_review_but_the_student_is_not_warned(tmp_path):
    service, _, review = build(tmp_path, solve_value="150")
    prepared = await service.ensure(SHIRT, "grade7", Reference("number", "160"), session_id="s9")
    await service.settle()
    # 备课被要求和标准答案一致，所以没有提醒；单次独立求解自己也会错（约 10%），直接提醒虚惊太多
    assert not prepared.uncertain and not service.peek(SHIRT, "grade7").uncertain
    item = review.recent()[0]
    assert item["kind"] == "reference_suspect" and item["session"] == "s9"
    assert (item["reference"], item["solve"], item["plan"]) == ("160", "150", "160")
    assert "原价 200 元" in item["stem"]


async def test_reference_that_the_check_agrees_with_leaves_no_trace(tmp_path):
    service, _, review = build(tmp_path, solve_value="160 元")
    await service.ensure(SHIRT, "grade7", Reference("number", "160"))
    await service.settle()
    assert review.recent() == []


async def test_check_that_gets_no_answer_is_not_an_error(tmp_path):
    model = ScriptedModel(
        {"讲题脚本": [json.dumps(PLAN, ensure_ascii=False)], "独立解出": []}, name="test:reasoning"
    )
    review = ReviewLog(tmp_path / "review.jsonl")
    service = PlanService(
        harness=Harness(ModelRouter({Tier.reasoning: [model]}), ToolRegistry(MATH_TOOLS)),
        catalog="",
        cache=PlanCache(tmp_path / "plans"),
        review=review,
    )
    prepared = await service.ensure(SHIRT, "grade7", Reference("number", "160"))
    await service.settle()
    assert not prepared.uncertain and review.recent() == []
    assert service.stats()["reference_checks"] == {"no_result": 1}


async def test_each_bank_problem_is_checked_once_because_plans_are_cached(tmp_path):
    service, model, _ = build(tmp_path)
    await service.ensure(SHIRT, "grade7", Reference("number", "160"))
    await service.settle()
    await service.ensure(SHIRT, "grade7", Reference("number", "160"))
    await service.settle()
    assert (asked(model, "讲题脚本"), asked(model, "独立解出")) == (1, 1)


async def test_the_check_can_be_switched_off(tmp_path):
    service, model, _ = build(tmp_path, verify_reference=False)
    await service.ensure(SHIRT, "grade7", Reference("number", "160"))
    await service.settle()
    assert asked(model, "独立解出") == 0 and service.stats()["reference_checks"] == {}


async def test_plan_that_contradicts_the_reference_is_flagged(tmp_path):
    service, _, review = build(tmp_path, plans=(CHOICE_PLAN,))
    prepared = await service.ensure(SHIRT_CHOICE, "grade7", Reference("choice", "a"))
    assert prepared.uncertain
    item = review.recent()[0]
    assert item["kind"] == "reference_mismatch" and item["plan"] == "b" and item["reference"] == "a"


async def test_numeric_reference_accepts_equivalent_writings(tmp_path):
    service, _, review = build(tmp_path)
    prepared = await service.ensure(SHIRT, "grade7", Reference("number", "x=160"))
    assert not prepared.uncertain and review.recent() == []


FILL_STEM = (
    "有 5 张仅有编号不同的卡片，编号分别是 2，3，4，5，6。从中随机抽取一张，编号是奇数的概率是 ____"
)
FILL = Problem(id="prb_fill", stem=FILL_STEM)


def fraction_choice_plan(final_value: str) -> dict:
    """填空题，备课把最后一步做成了"在几个分数里选一个"（a 是 2/5），final_value 由调用方指定。"""
    plan = copy.deepcopy(PLAN)
    plan["steps"][1]["question"] = "编号是奇数的概率是多少？"
    plan["steps"][1]["answer"] = {
        "kind": "choice",
        "value": "a",
        "choices": [
            {"key": "a", "text": "$\\frac{2}{5}$"},
            {"key": "b", "text": "$\\frac{3}{5}$"},
            {"key": "c", "text": "$\\frac{2}{3}$"},
        ],
    }
    plan["final_answer"] = "概率是 $\\frac{2}{5}$"
    plan["final_value"] = final_value
    return plan


@pytest.mark.parametrize("written", ["a", "A", "2/5"])
async def test_fill_in_plan_whose_final_value_is_the_option_letter_still_matches(tmp_path, written):
    # 填空题的最终答案被写成选中的选项字母（a），而不是答案本身（2/5）：按选中的选项内容去比
    service, _, review = build(tmp_path, plans=(fraction_choice_plan(written),), solve_value="2/5")
    prepared = await service.ensure(FILL, "grade9", Reference("number", "2/5"))
    await service.settle()
    assert not prepared.uncertain and review.recent() == []
    assert service.stats()["reference_checks"] == {"checked": 1}


async def test_fill_in_plan_that_picked_the_wrong_option_is_still_flagged(tmp_path):
    wrong = fraction_choice_plan("b")  # b 是 3/5，不是标准答案
    service, _, review = build(tmp_path, plans=(wrong,), solve_value="2/5")
    prepared = await service.ensure(FILL, "grade9", Reference("number", "2/5"))
    assert prepared.uncertain
    item = review.recent()[0]
    assert (
        item["kind"] == "reference_mismatch" and "3" in item["plan"] and item["reference"] == "2/5"
    )


async def test_second_opinion_compares_the_chosen_option_not_its_letter(tmp_path):
    service, _, review = build(tmp_path, plans=(fraction_choice_plan("c"),), solve_value="2/3")
    prepared = await service.ensure(FILL, "grade9")  # 没有标准答案：和独立求解比
    assert not prepared.uncertain and review.recent() == []  # c 是 2/3，和独立求解一致


def test_a_choice_problems_final_value_stays_the_option_key():
    plan = LessonPlan.model_validate(CHOICE_PLAN)
    # 题目有选项时不翻译：选项 key 本来就是选择题的答案写法
    assert final_answer_of(plan, SHIRT_CHOICE.options) == "b"


async def test_failed_plan_is_reviewed_and_not_cached(tmp_path):
    service, _, review = build(tmp_path, plans=("不是 JSON", "还是不是 JSON", "依然不是 JSON"))
    with pytest.raises(Exception, match="invalid output"):
        await service.ensure(SHIRT, "grade7")
    assert review.recent()[0]["kind"] == "plan_failed"
    assert service.stats()["memory"] == 0 and service.stats()["in_flight"] == 0


async def test_plan_nobody_waits_for_does_not_leave_unretrieved_errors(tmp_path):
    service, _, _ = build(tmp_path, plans=("不是 JSON", "还是不是 JSON", "依然不是 JSON"))
    service.prepare(SHIRT, "grade7")  # 预热失败，没有人在等结果
    await asyncio.sleep(0.05)
    assert service.stats()["in_flight"] == 0


def test_uncertain_plans_expire_after_a_day_but_good_ones_last(tmp_path):
    now = [0.0]
    cache = PlanCache(tmp_path / "plans", ttl_days=30, now=lambda: now[0])
    plan = LessonPlan.model_validate(PLAN)
    cache.put("good", PreparedPlan(plan, uncertain=False))
    cache.put("doubtful", PreparedPlan(plan, uncertain=True))
    now[0] = 2 * 86400
    assert cache.get("good") is not None
    assert cache.get("doubtful") is None
    now[0] = 31 * 86400
    assert cache.get("good") is None


def test_cache_drops_old_versions_and_corrupt_files(tmp_path):
    directory = tmp_path / "plans"
    directory.mkdir()
    (directory / "abc.json").write_text('{"v": "0", "t": 0, "uncertain": false, "plan": {}}')
    (directory / "bad.json").write_text("不是 JSON")
    cache = PlanCache(directory)
    assert cache.get("abc") is None and cache.get("bad") is None
    assert list(directory.glob("*.json")) == []  # 启动时清掉了


def test_memory_cache_keeps_only_the_most_recent_items(tmp_path):
    cache = PlanCache(None, memory_items=2)
    plan = LessonPlan.model_validate(PLAN)
    for key in "abc":
        cache.put(key, PreparedPlan(plan))
    assert cache.get("a") is None and cache.get("b") is not None and cache.get("c") is not None


OPTIONS = [ProblemOption(key="a", text="$120$"), ProblemOption(key="b", text="$160$")]


@pytest.mark.parametrize(
    ("a", "b", "options", "expected"),
    [
        ("b", "B", OPTIONS, True),
        ("a", "b", OPTIONS, False),
        ("160", "b", OPTIONS, True),  # 一个写了字母，一个写了选项的数值
        ("120", "b", OPTIONS, False),
        ("x=2", "2", (), True),
        ("160 元", "160", (), True),
        ("50°", "50", (), True),  # 角度的单位：模型写度数符号，标准答案只有数
        ("$50^{\\circ}$", "50", (), True),
        ("50^\\circ", "50度", (), True),
        ("50°", "40", (), False),
        ("$\\frac{1}{2}$", "0.5", (), True),
        ("5", "6", (), False),
        ("几乎一样", "几乎一样", (), True),  # 算不出来的，原样比较
    ],
)
def test_answers_agree(a, b, options, expected):
    assert answers_agree(a, b, options) is expected


class Slow:
    """让一个模型慢下来：先等一会儿，再按原样回复。"""

    def __init__(self, inner: ScriptedModel, delay_s: float) -> None:
        self._inner = inner
        self._delay_s = delay_s
        self.name = inner.name

    async def stream(self, request):
        await asyncio.sleep(self._delay_s)
        async for chunk in self._inner.stream(request):
            yield chunk


def build_with_slow_verifier(tmp_path, *, verify_value: str, delay_s: float, grace_s: float):
    plan_model = ScriptedModel(
        {"讲题脚本": [json.dumps(PLAN, ensure_ascii=False)]}, name="test:plan"
    )
    verify_model = Slow(
        ScriptedModel(
            {"独立解出": [json.dumps({"final_answer": "答案", "final_value": verify_value})]},
            name="test:verify",
        ),
        delay_s,
    )
    router = ModelRouter({Tier.reasoning: [plan_model], Tier.verify: [verify_model]})
    review = ReviewLog(tmp_path / "review.jsonl")
    service = PlanService(
        harness=Harness(router, ToolRegistry(MATH_TOOLS)),
        catalog="",
        cache=PlanCache(tmp_path / "plans"),
        review=review,
        verify_grace_s=grace_s,
    )
    return service, review


async def test_second_opinion_comes_from_the_verify_tier(tmp_path):
    service, review = build_with_slow_verifier(tmp_path, verify_value="150", delay_s=0, grace_s=5)
    prepared = await service.ensure(SHIRT, "grade7")
    assert prepared.uncertain  # verify 档的答案（150）和备课（160）对不上
    assert review.recent()[0]["solve"] == "150"


async def test_a_slow_second_opinion_does_not_hold_up_the_lesson(tmp_path):
    service, review = build_with_slow_verifier(
        tmp_path, verify_value="150", delay_s=0.3, grace_s=0.05
    )
    prepared = await service.ensure(SHIRT, "grade7")
    # 备课先交出去：学生不能干等第二意见
    assert not prepared.uncertain and review.recent() == []
    assert not service.peek(SHIRT, "grade7").uncertain
    # 第二意见晚到，对不上：缓存里这份补标"没把握"，后面的学生会看到提醒，复核队列有记录
    await service.settle()
    assert service.peek(SHIRT, "grade7").uncertain
    item = review.recent()[0]
    assert item["kind"] == "solutions_disagree" and item["late"] is True


async def test_a_slow_second_opinion_that_agrees_changes_nothing(tmp_path):
    service, review = build_with_slow_verifier(
        tmp_path, verify_value="160", delay_s=0.2, grace_s=0.05
    )
    prepared = await service.ensure(SHIRT, "grade7")
    await service.settle()
    assert not prepared.uncertain and not service.peek(SHIRT, "grade7").uncertain
    assert review.recent() == []


def leaky(question: str = "先想想，打八折后是 160 元吧？八折就是乘以多少？") -> dict:
    plan = copy.deepcopy(PLAN)
    plan["steps"][0]["question"] = question
    return plan


async def test_question_that_gives_the_answer_away_is_rewritten_once(tmp_path):
    clean = copy.deepcopy(PLAN)
    service, model, review = build(tmp_path, plans=(leaky(), clean))
    prepared = await service.ensure(SHIRT, "grade7")
    assert prepared.plan.steps[0].question == "打八折，就是把原价乘以多少？"
    assert review.recent() == []
    plan_requests = [
        r
        for r in model.requests
        if "讲题脚本" in next(m.content for m in r.messages if m.role == "system")
    ]
    assert len(plan_requests) == 2
    # 第二次备课带着具体的问题：哪一步、写出了什么数
    retry_prompt = " ".join(str(m.content) for m in plan_requests[1].messages)
    assert (
        "上一版备课有问题" in retry_prompt and "第 1 步" in retry_prompt and "160" in retry_prompt
    )


async def test_plan_that_still_leaks_after_the_rewrite_is_rejected_and_reviewed(tmp_path):
    service, _, review = build(
        tmp_path, plans=(leaky(), leaky("还是说一下：打八折后是 160 元。乘以多少？"))
    )
    with pytest.raises(ValueError, match="仍泄露答案"):
        await service.ensure(SHIRT, "grade7")
    assert service.peek(SHIRT, "grade7") is None
    item = next(item for item in review.recent() if item["kind"] == "question_leaks_answer")
    assert (
        item["kind"] == "question_leaks_answer"
        and item["steps"] == [1]
        and "160" in item["numbers"]
    )


async def test_plan_with_no_leak_is_not_rewritten(tmp_path):
    service, model, _ = build(tmp_path)
    await service.ensure(SHIRT, "grade7")
    assert asked(model, "讲题脚本") == 1


async def test_reference_plans_are_checked_for_leaks_too(tmp_path):
    choice_leaky = copy.deepcopy(CHOICE_PLAN)
    # 160 在选项里，学生看得见，不算说漏；128 才是
    choice_leaky["steps"][0]["answer"] = {"kind": "number", "value": "128"}
    choice_leaky["steps"][0]["question"] = "答案其实是 128，对吗？"
    service, model, _ = build(tmp_path, plans=(choice_leaky, CHOICE_PLAN))
    prepared = await service.ensure(SHIRT_CHOICE, "grade7", Reference("choice", "b"))
    assert prepared.plan.steps[0].question == "打八折，就是把原价乘以多少？"
    assert asked(model, "讲题脚本") == 2


# ---------------------------------------------------------------- 题目配图

FIGURE_STEM = "如图，在 $\\triangle ABC$ 中，$\\angle C=90^{\\circ}$，求 $\\angle A$ 的度数"


def with_figure(url: str = "/v1/problems/figures/cmm-1.jpg", pid: str = "cmm-1") -> Problem:
    return Problem(id=pid, stem=FIGURE_STEM, figures=[ProblemFigure(id="fig1", url=url)])


def figure_library(tmp_path) -> FigureLibrary:
    bank = tmp_path / "figures"
    bank.mkdir(exist_ok=True)
    out = io.BytesIO()
    Image.new("RGB", (120, 90), "white").save(out, "JPEG")
    (bank / "cmm-1.jpg").write_bytes(out.getvalue())
    return FigureLibrary(None, bank)


def user_message(request):
    return next(m for m in request.messages if m.role == "user")


def test_the_same_words_with_a_different_figure_is_a_different_problem():
    a = with_figure("/v1/problems/figures/cmm-1.jpg")
    b = with_figure("/v1/problems/figures/cmm-2.jpg", pid="cmm-2")
    plain = Problem(id="x", stem=FIGURE_STEM)
    keys = {plan_key(a, "grade8"), plan_key(b, "grade8"), plan_key(plain, "grade8")}
    assert len(keys) == 3
    # 同一张图（换了题号）仍是同一道题；没有配图的题缓存键和以前一样
    assert plan_key(a, "grade8") == plan_key(a.model_copy(update={"id": "z"}), "grade8")
    assert plan_key(plain, "grade8") == plan_key(Problem(id="y", stem=FIGURE_STEM), "grade8")


async def test_figures_are_sent_to_the_plan_and_to_the_second_opinion(tmp_path):
    service, model, _ = build(tmp_path, figures=figure_library(tmp_path))
    await service.ensure(with_figure(), "grade8")
    requests = list(model.requests)
    assert len(requests) == 2 and all(user_message(r).has_images for r in requests)
    text = next(p["text"] for p in user_message(requests[0]).content if p["type"] == "text")
    assert "已附在消息前面" in text and "图中标出的点" in text


async def test_figures_that_cannot_be_read_are_admitted_not_invented(tmp_path):
    # 图片文件丢了：不发图，并明确告诉模型"看不到图"，免得它编造图里的内容
    service, model, _ = build(tmp_path, figures=FigureLibrary(None, tmp_path / "nowhere"))
    await service.ensure(with_figure(), "grade8")
    message = user_message(model.requests[0])
    assert not message.has_images
    assert "图片没能提供给你" in message.content and "不要编造图中的内容" in message.content


async def test_problems_without_figures_are_sent_as_plain_text(tmp_path):
    service, model, _ = build(tmp_path, figures=figure_library(tmp_path))
    await service.ensure(SHIRT, "grade7")
    assert all(not user_message(r).has_images for r in model.requests)
    assert all("配有" not in user_message(r).content for r in model.requests)


async def test_learning_background_changes_cache_and_reaches_planning_model(tmp_path):
    from aigateway.protocol.tutor import KnowledgeState, TutorContext

    weak = TutorContext(
        weak_knowledge_point_ids=["m7a-rational"],
        knowledge_states=[
            KnowledgeState(knowledge_point_id="m7a-rational", mastery=0.2, evidence_count=4),
        ],
    )
    solid = TutorContext(
        knowledge_states=[
            KnowledgeState(knowledge_point_id="m7a-rational", mastery=0.9, evidence_count=4),
        ]
    )
    assert plan_key(SHIRT, "grade7", weak) != plan_key(SHIRT, "grade7", solid)
    service, model, _ = build(tmp_path, plans=(PLAN, PLAN))
    await service.ensure(SHIRT, "grade7", context=weak)
    await service.ensure(SHIRT, "grade7", context=solid)
    assert asked(model, "讲题脚本") == 2
    prompts = [
        str(r.messages[1].content) for r in model.requests if "讲题脚本" in r.messages[0].content
    ]
    assert "掌握 20%" in prompts[0] and "掌握 90%" in prompts[1]


def test_entry_attempt_is_decision_context_not_shared_preparation_cache_key():
    from aigateway.protocol.tutor import InitialAttempt, TutorContext

    problem = Problem(id="p", stem="一件衣服200元打八折，售价多少？")
    base = TutorContext()
    adaptive = base.model_copy(
        update={
            "teaching_policy_version": 1,
            "initial_attempt": InitialAttempt(kind="number", value="40"),
        }
    )
    assert plan_key(problem, "grade7", base) == plan_key(problem, "grade7", adaptive)


def test_multipart_comparison_requires_all_ordered_values_not_display_format():
    from aigateway.tutor.planning import solutions_disagree
    from aigateway.tutor.skills import SolveResult

    plan = LessonPlan.model_validate(
        {**PLAN, "final_values": ["20", "21"], "final_answer": "Perimeter 20; area 21"}
    )
    assert not solutions_disagree(
        plan, SolveResult(final_answer="different labels", final_values=["20.0", "42/2"])
    )
    assert solutions_disagree(plan, SolveResult(final_answer="last part only", final_value="21"))
    assert solutions_disagree(plan, SolveResult(final_answer="swapped", final_values=["21", "20"]))
    assert solutions_disagree(plan, RuntimeError("verification unavailable"))


def test_numbered_original_requires_whole_text_verification_and_rejects_missing_part():
    from aigateway.tutor.answers import TextAnswer
    from aigateway.tutor.skills import PlanError, plan_to_script, subquestion_count

    problem = Problem(id="parts", stem="Rectangle 7 by 3. (1) Find perimeter; (2) Find area.")
    assert subquestion_count(problem) == 2
    with pytest.raises(PlanError, match="subquestion"):
        plan_to_script(LessonPlan.model_validate(PLAN), problem)
    plan = LessonPlan.model_validate(
        {**PLAN, "final_values": ["20", "21"], "final_answer": "Perimeter 20; area 21"}
    )
    script = plan_to_script(plan, problem)
    assert script.steps[-1].phase == "answer"
    assert isinstance(script.steps[-1].accept, TextAnswer)
    assert script.steps[-1].accept.accepted == (plan.final_answer,)
    assert script.steps[-1].awaiting.kind == "text"
    assert subquestion_count(Problem(id="single", stem="Compute f(1)+f(2)")) == 1


def test_numbered_statements_in_choice_problem_are_not_separate_final_answers():
    from aigateway.tutor.skills import subquestion_count

    problem = Problem(
        id="statements", type="choice", stem="Which statements are true? (1) A; (2) B"
    )
    assert subquestion_count(problem) == 1


def test_final_verification_prompt_never_supplies_single_digit_answer():
    from aigateway.tutor.skills import plan_to_script

    raw = copy.deepcopy(PLAN)
    raw["final_value"] = "7"
    raw["steps"][-1]["question"] = "Substitute x=7 into the original equation and confirm."
    raw["steps"][-1]["answer"] = {"kind": "text", "value": "x=7"}
    script = plan_to_script(LessonPlan.model_validate(raw), Problem(id="eq", stem="Solve 3x+5=26"))
    assert "7" not in script.steps[-1].ask[0]["markdown"]
    assert script.steps[-1].accept.accepted == ("x=7",)


def test_numeric_equation_result_is_not_the_zero_difference():
    from aigateway.tutor.planning import answers_agree
    from aigateway.tutor.skills import PlannedAnswer, _accept

    answer = _accept(PlannedAnswer(kind="number", value="12*13=156"))
    assert answer.value == 156
    assert answers_agree("12*13=156", "156")
    assert not answers_agree("12*13=156", "0")


def test_private_learning_overlay_does_not_change_shared_preparation_key():
    from aigateway.protocol.problem import Problem
    from aigateway.protocol.tutor import TutorContext
    from aigateway.tutor.context import TeachingContext
    from aigateway.tutor.planning import plan_key

    base = TutorContext()
    private = TeachingContext.attach(
        base, [{"source": {"task": "private"}, "expiresAt": 9999999999}]
    )
    problem = Problem(id="q", stem="计算 1+1")
    assert plan_key(problem, "grade7", base) == plan_key(problem, "grade7", private)
