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
from aigateway.tutor.authoring import LessonPlan
from aigateway.tutor.planning import (
    PlanCache,
    PlanService,
    PreparedPlan,
    answers_agree,
    final_answer_of,
    plan_key,
)

PLAN = {
    "final_answer": "售价是 160 元",
    "answers": [{"kind": "number", "value": "160", "unit": "元"}],
    "misconceptions": [],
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
        }
    ],
    "final_hints": ["用原价乘以 0.8。", "$200 \\times 0.8$ 等于多少？"],
    "summary_title": "打折问题",
    "method_points": ["打几折就是乘以零点几"],
}

# 选择题：答案是正确选项的字母
CHOICE_PLAN = copy.deepcopy(PLAN)
CHOICE_PLAN["answers"] = [{"kind": "choice", "value": "b"}]

SHIRT = Problem(id="prb_1", stem="一件衣服原价 200 元，打八折后售价是多少元？")
SHIRT_CHOICE = Problem(
    id="prb_2",
    stem="一件衣服原价 200 元，打八折后售价是（　　）元",
    options=[ProblemOption(key="a", text="$120$"), ProblemOption(key="b", text="$160$")],
)


def build(tmp_path, plans=(PLAN,), solve_value="160", cache=None, figures=None, **options):
    model = ScriptedModel(
        {
            "教研分析": [json.dumps(p, ensure_ascii=False) for p in plans],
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
    assert prepared.plan.answers[0].value == "160" and not prepared.uncertain
    assert (asked(model, "教研分析"), asked(model, "独立解出")) == (1, 1)


async def test_finished_plan_is_served_from_the_cache(tmp_path):
    service, model, _ = build(tmp_path)
    await service.ensure(SHIRT, "grade7")
    again = service.ensure(SHIRT, "grade7")
    assert again.done()  # 不用再等
    assert (await again).plan.summary_title == "打折问题"
    assert asked(model, "教研分析") == 1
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
    assert asked(model, "教研分析") == 1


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
    service, review = build_with_slow_verifier(
        tmp_path, verify_value="150", delay_s=0.3, grace_s=0.01
    )
    # 有界宽限期后先交付参考状态；不能把未完成核验当作可信答案。
    started = asyncio.get_running_loop().time()
    prepared = await service.ensure(SHIRT, "grade7", Reference("number", "160"))
    assert asyncio.get_running_loop().time() - started < 0.25
    assert prepared.assessment.status == "reference" and prepared.uncertain
    assert review.recent() == []
    assert service.stats()["reference_checks"] == {}  # 还没回来
    await service.settle()
    assert service.stats()["reference_checks"] == {"checked": 1, "suspect": 1}


async def test_disputed_reference_is_flagged_and_loses_evidence_eligibility(tmp_path):
    service, _, review = build(tmp_path, solve_value="150")
    prepared = await service.ensure(SHIRT, "grade7", Reference("number", "160"), session_id="s9")
    await service.settle()
    assert prepared.uncertain and service.peek(SHIRT, "grade7").uncertain
    assert prepared.assessment.status == "conflict"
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
        {"教研分析": [json.dumps(PLAN, ensure_ascii=False)], "独立解出": []}, name="test:reasoning"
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
    assert prepared.uncertain and review.recent() == []
    assert prepared.assessment.status == "reference"
    assert service.stats()["reference_checks"] == {"no_result": 1}


async def test_each_bank_problem_is_checked_once_because_plans_are_cached(tmp_path):
    service, model, _ = build(tmp_path)
    await service.ensure(SHIRT, "grade7", Reference("number", "160"))
    await service.settle()
    await service.ensure(SHIRT, "grade7", Reference("number", "160"))
    await service.settle()
    assert (asked(model, "教研分析"), asked(model, "独立解出")) == (1, 1)


async def test_the_check_can_be_switched_off(tmp_path):
    service, model, _ = build(tmp_path, verify_reference=False)
    await service.ensure(SHIRT, "grade7", Reference("number", "160"))
    await service.settle()
    assert asked(model, "独立解出") == 0 and service.stats()["reference_checks"] == {}


async def test_plan_that_contradicts_the_reference_is_flagged(tmp_path):
    service, _, review = build(tmp_path, plans=(CHOICE_PLAN,))
    prepared = await service.ensure(SHIRT_CHOICE, "grade7", Reference("choice", "a"))
    assert prepared.uncertain
    item = next(i for i in review.recent() if i["kind"] == "reference_mismatch")
    assert item["kind"] == "reference_mismatch" and item["plan"] == "b" and item["reference"] == "a"


async def test_numeric_reference_accepts_equivalent_writings(tmp_path):
    service, _, review = build(tmp_path)
    prepared = await service.ensure(SHIRT, "grade7", Reference("number", "x=160"))
    assert not prepared.uncertain and review.recent() == []


FILL = Problem(
    id="prb_fill", stem="5 张卡片编号 2，3，4，5，6，随机抽一张，编号是奇数的概率是 ____"
)


async def test_a_plan_that_does_not_fit_the_problem_is_sent_back_once_with_the_reason(tmp_path):
    # 填空题却写成了选择题的答案：程序生成检查点时发现，带着原因让模型改一次
    as_choice = copy.deepcopy(PLAN)
    as_choice["answers"] = [{"kind": "choice", "value": "a"}]
    fixed = copy.deepcopy(PLAN)
    fixed["answers"] = [{"kind": "number", "value": "2/5"}]
    fixed["final_answer"] = "概率是 $\\frac{2}{5}$"
    service, model, _review = build(tmp_path, plans=(as_choice, fixed), solve_value="2/5")
    prepared = await service.ensure(FILL, "grade9")
    assert prepared.plan.answers[0].value == "2/5" and not prepared.uncertain
    assert asked(model, "教研分析") == 2
    retry = [r for r in model.requests if "教研分析" in r.messages[0].content][1]
    assert "上一版教研分析有问题" in str(retry.messages[1].content)
    assert "没有选项" in str(retry.messages[1].content)


async def test_a_plan_that_still_does_not_fit_is_not_delivered(tmp_path):
    as_choice = copy.deepcopy(PLAN)
    as_choice["answers"] = [{"kind": "choice", "value": "a"}]
    service, _, review = build(tmp_path, plans=(as_choice, as_choice))
    with pytest.raises(ValueError, match="没有选项"):
        await service.ensure(FILL, "grade9")
    assert review.recent()[0]["kind"] == "plan_failed"
    assert service.peek(FILL, "grade9") is None


GOOD_VARIANT = {
    "answer": {"kind": "number", "value": "135", "unit": "元"},
    "options": [],
    "stem": "一双鞋原价 150 元，打九折后卖多少元？",
    "question": "打九折后卖多少元？",
    "solution_steps": ["九折就是乘以 0.9", "$150 \\times 0.9 = 135$", "所以售价是 135 元"],
}
# 存档里真实出现过的两种毛病：讲解里边算边改口、讲解的结论和 answer 相反
CORRECTS_ITSELF = {
    **GOOD_VARIANT,
    "solution_steps": [
        "九折就是乘以 0.9",
        "$150 \\times 0.9 = 125$？不对——重新算：$150\\times0.9=135$",
        "所以售价是 135 元",
    ],
}
CONTRADICTS_ITSELF = {
    **GOOD_VARIANT,
    "solution_steps": ["九折就是乘以 0.9", "所以售价是 125 元"],
}


def with_variant(variant, base=PLAN):
    data = copy.deepcopy(base)
    data["variant"] = variant
    return data


async def test_a_variant_that_corrects_itself_is_sent_back_once_with_the_reason(tmp_path):
    service, model, review = build(
        tmp_path, plans=(with_variant(CORRECTS_ITSELF), with_variant(GOOD_VARIANT))
    )
    prepared = await service.ensure(SHIRT, "grade7")
    assert asked(model, "教研分析") == 2
    retry = [r for r in model.requests if "教研分析" in r.messages[0].content][1]
    assert "上一版教研分析有问题" in str(retry.messages[1].content)
    assert "自我纠正" in str(retry.messages[1].content)
    assert prepared.plan.variant.solution_steps == GOOD_VARIANT["solution_steps"]
    assert review.recent() == []


async def test_a_clean_variant_costs_no_second_plan(tmp_path):
    service, model, review = build(tmp_path, plans=(with_variant(GOOD_VARIANT),))
    prepared = await service.ensure(SHIRT, "grade7")
    assert asked(model, "教研分析") == 1 and prepared.plan.variant is not None
    assert review.recent() == []


async def test_a_variant_that_still_contradicts_its_answer_is_left_out_and_flagged(tmp_path):
    # 答案可能就是错的：学生做对了也会被判错，宁可没有同类题；原题的讲题照常
    bad = with_variant(CONTRADICTS_ITSELF)
    service, model, review = build(tmp_path, plans=(bad, bad))
    prepared = await service.ensure(SHIRT, "grade7")
    assert asked(model, "教研分析") == 2
    assert prepared.plan.variant is None and prepared.plan.answers[0].value == "160"
    assert service.peek(SHIRT, "grade7") is not None
    [item] = review.recent()
    assert item["kind"] == "variant_dropped" and "125" in item["reason"]


async def test_a_rewrite_that_breaks_the_plan_is_not_used_for_a_variant_fix(tmp_path):
    # 为了改同类题把别处弄坏了（这里是填空题写成选择题的答案）：用第一版，只是不出同类题
    broken = with_variant(GOOD_VARIANT)
    broken["answers"] = [{"kind": "choice", "value": "a"}]
    service, model, review = build(tmp_path, plans=(with_variant(CONTRADICTS_ITSELF), broken))
    prepared = await service.ensure(SHIRT, "grade7")
    assert asked(model, "教研分析") == 2
    assert prepared.plan.variant is None and prepared.plan.answers[0].kind == "number"
    assert [i["kind"] for i in review.recent()] == ["variant_dropped"]


async def test_a_plan_already_sent_back_for_its_structure_is_not_sent_back_for_its_variant(
    tmp_path,
):
    # 备课最多重写一次：结构问题已经用掉了这一次，同类题有毛病就只是不出
    as_choice = with_variant(CONTRADICTS_ITSELF)
    as_choice["answers"] = [{"kind": "choice", "value": "a"}]
    service, model, review = build(tmp_path, plans=(as_choice, with_variant(CONTRADICTS_ITSELF)))
    prepared = await service.ensure(SHIRT, "grade7")
    assert asked(model, "教研分析") == 2
    assert prepared.plan.variant is None
    assert [i["kind"] for i in review.recent()] == ["variant_dropped"]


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
        {"教研分析": [json.dumps(PLAN, ensure_ascii=False)]}, name="test:plan"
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
    assert prepared.uncertain and prepared.assessment.status == "unverified"
    assert review.recent() == [] and service.peek(SHIRT, "grade7").uncertain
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
    assert prepared.uncertain and prepared.assessment.status == "unverified"
    assert service.peek(SHIRT, "grade7").assessment.status == "verified"
    assert not service.peek(SHIRT, "grade7").uncertain and review.recent() == []


async def test_a_checkpoint_that_gives_the_answer_away_is_flagged_not_rewritten(tmp_path):
    # 提问里写出了答案的检查点：程序不用它（plan_to_script），记入复核队列；不为它整份重写（多等 30 秒）
    leaky = copy.deepcopy(PLAN)
    leaky["steps"].append(
        {
            "phase": "solve",
            "question": "打八折后是 160 元吧？乘以多少得到它？",
            "answer": {"kind": "number", "value": "0.8"},
            "hints": ["想想八折", "0.8"],
            "on_correct": "对",
        }
    )
    service, model, review = build(tmp_path, plans=(leaky,))
    await service.ensure(SHIRT, "grade7")
    assert asked(model, "教研分析") == 1
    item = next(item for item in review.recent() if item["kind"] == "question_leaks_answer")
    assert item["steps"] == [2] and "160" in item["numbers"]


async def test_plan_with_no_leak_leaves_no_review_item(tmp_path):
    service, model, review = build(tmp_path)
    await service.ensure(SHIRT, "grade7")
    assert asked(model, "教研分析") == 1 and review.recent() == []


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


async def test_one_preparation_serves_every_student_of_the_same_grade_and_textbook(tmp_path):
    """教研分析写的是这道题：学情不进备课、不进缓存键（它进每一轮的决策）。以前按学情分别备课，
    每个学生每道题都要等一次 30～60 秒。教材不同才分开备。"""
    from aigateway.protocol.tutor import KnowledgeState, TutorContext

    weak = TutorContext(
        weak_knowledge_point_ids=["m7a-rational"],
        knowledge_states=[
            KnowledgeState(knowledge_point_id="m7a-rational", mastery=0.2, evidence_count=4),
        ],
        recent_error_causes=["concept"],
    )
    solid = TutorContext(
        knowledge_states=[
            KnowledgeState(knowledge_point_id="m7a-rational", mastery=0.9, evidence_count=4),
        ]
    )
    assert plan_key(SHIRT, "grade7", weak) == plan_key(SHIRT, "grade7", solid)
    other_book = solid.model_copy(update={"textbook": "bnu"})
    assert plan_key(SHIRT, "grade7", other_book) != plan_key(SHIRT, "grade7", solid)
    service, model, _ = build(tmp_path, plans=(PLAN, PLAN))
    await service.ensure(SHIRT, "grade7", context=weak)
    await service.ensure(SHIRT, "grade7", context=solid)
    assert asked(model, "教研分析") == 1
    prompt = next(
        str(r.messages[1].content) for r in model.requests if "教研分析" in r.messages[0].content
    )
    assert "掌握" not in prompt and "教材：pep" in prompt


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
    from aigateway.tutor.authoring import SolveResult
    from aigateway.tutor.planning import solutions_disagree

    plan = LessonPlan.model_validate(
        {
            **PLAN,
            "answers": [{"kind": "number", "value": "20"}, {"kind": "number", "value": "21"}],
            "final_answer": "Perimeter 20; area 21",
        }
    )
    assert not solutions_disagree(
        plan, SolveResult(final_answer="different labels", final_values=["20.0", "42/2"])
    )
    assert solutions_disagree(plan, SolveResult(final_answer="last part only", final_value="21"))
    assert solutions_disagree(plan, SolveResult(final_answer="swapped", final_values=["21", "20"]))
    assert solutions_disagree(plan, RuntimeError("verification unavailable"))


def test_numbered_statements_in_choice_problem_are_not_separate_final_answers():
    from aigateway.tutor.authoring import subquestion_count

    problem = Problem(
        id="statements", type="choice", stem="Which statements are true? (1) A; (2) B"
    )
    assert subquestion_count(problem) == 1
    numbered = Problem(id="parts", stem="Rectangle 7 by 3. (1) Find perimeter; (2) Find area.")
    assert subquestion_count(numbered) == 2
    assert subquestion_count(Problem(id="single", stem="Compute f(1)+f(2)")) == 1


def test_numeric_equation_result_is_not_the_zero_difference():
    from aigateway.tutor.authoring import PlannedAnswer, _accept
    from aigateway.tutor.planning import answers_agree

    answer = _accept(PlannedAnswer(kind="number", value="12*13=156"))
    assert answer.value == 156
    assert answers_agree("12*13=156", "156")
    assert not answers_agree("12*13=156", "0")
