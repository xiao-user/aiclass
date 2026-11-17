"""别的科目没题时按需出题（docs/tech/multi-subject.md 6.3）：进度怎么答、出题 → 程序检查 → 3 遍独立求解 →
收进题池马上能推；跟着薄弱点出和推（6.5）；丢题的各层、冷却、去重、做题的模型限流（排队、重试、不算丢题）、
每天的上限和重启后重新数；别的科目不摸底；接口；求解档位回退；别的科目的提示。只用脚本假模型，不调真实模型。"""

import asyncio
import json
import random
from dataclasses import replace

import pytest

from aigateway.bank.search import LocalQuestionBank
from aigateway.content import KnowledgePoint, load_knowledge_points, load_subject_catalogs
from aigateway.harness import Harness
from aigateway.harness.models import ModelRouter
from aigateway.harness.models.base import ModelUnavailableError, Tier
from aigateway.harness.models.scripted import ScriptedModel, ScriptedReply
from aigateway.harness.tools import MATH_TOOLS, ToolRegistry
from aigateway.main import create_app
from aigateway.practice import (
    GENERATE_LOG_FILE,
    RUNTIME_POOL_FILE,
    GeneratedRecord,
    ItemGenerator,
    PracticeService,
    ondemand,
)
from aigateway.practice.hint import HINT_SKILL, HintService, fallback_hint, hint_skill
from aigateway.practice.ondemand import Draft, answer_key, check_structure, dedupe_key
from aigateway.practice.policy import Graph, Item, Recommender, Student
from aigateway.practice.pool import (
    MODEL_LAYERS,
    POOL_DATASET,
    REQUIRED_LAYERS,
    PoolLookup,
    append_pool,
    load_pool,
    pool_id,
)
from aigateway.protocol.base import Grade, Subject
from aigateway.protocol.practice import (
    Answer,
    CheckRequest,
    GenerateRequest,
    MasteryItem,
    RecommendRequest,
)

from ..api.helpers import client_for

# 《春》（七上第一单元第一课）的六道题：题干各不相同（去掉数字和标点也不同），正确答案都是 B
SPRING = [
    (
        "朱自清《春》中“小草偷偷地从土里钻出来”一句，主要运用了哪种修辞手法？",
        ["比喻", "拟人", "夸张", "排比"],
        "“偷偷地”“钻”把小草当作人来写，是拟人；句子里没有打比方，也没有夸大或排列。",
    ),
    (
        "《春》的作者是哪一位现代作家？",
        ["鲁迅", "朱自清", "老舍", "冰心"],
        "《春》是朱自清写的散文；鲁迅、老舍、冰心都不是这篇文章的作者。",
    ),
    (
        "《春》结尾用三个比喻赞美春天，下列哪一项不在这三个比喻之中？",
        ["刚落地的娃娃", "温柔的母亲", "花枝招展的小姑娘", "健壮的青年"],
        "结尾把春天比作刚落地的娃娃、花枝招展的小姑娘、健壮的青年，没有比作温柔的母亲。",
    ),
    (
        "《春》开头连用两个“盼望着”，表达了作者怎样的心情？",
        ["失落", "急切盼望春天到来", "平静", "忧伤"],
        "反复写“盼望着”，写出盼春的急切；文中没有失落、忧伤的意思，也不是平静。",
    ),
    (
        "《春》全文的思路是怎样安排的？",
        ["由远及近", "盼春、绘春、赞春", "由高到低", "先议论后叙述"],
        "文章先盼春，再描绘春草、春花、春风、春雨，最后赞美春天；不是按方位或先议论后叙述来写。",
    ),
    (
        "《春》里写春雨，说春雨像什么？",
        ["像瀑布", "像牛毛、像花针、像细丝", "像珍珠", "像烟雾"],
        "原文写春雨“像牛毛，像花针，像细丝”，写出春雨细密；没有比作瀑布、珍珠、烟雾。",
    ),
]


# 《济南的冬天》（第一单元第二课）里学生做错过的题：题干、选项、解析、考点；正确答案都是 B
JINAN = [
    (
        "《济南的冬天》开头拿济南和北平、伦敦、热带作比较，是为了突出济南的冬天怎么样？",
        ["寒冷", "温晴", "多风", "多雨"],
        "和北平的风声、伦敦的雾、热带的毒日相比，突出济南冬天温晴；不是寒冷、多风、多雨。",
        "用对比突出济南冬天温晴",
    ),
    (
        "《济南的冬天》说小山把济南“放在一个小摇篮里”，用的是哪种修辞？",
        ["夸张", "比喻", "对偶", "设问"],
        "把小山环抱的济南比作摇篮里的孩子，是比喻；不是夸张、对偶、设问。",
        "比喻句的辨析",
    ),
    (
        "《济南的冬天》的作者是谁？",
        ["朱自清", "老舍", "鲁迅", "冰心"],
        "《济南的冬天》是老舍写的散文。",
        "作者",
    ),
]


def item(stem, options, solution, answer="B", difficulty=2, point="《春》的内容和写法"):
    return {
        "point": point,
        "difficulty": difficulty,
        "stem": stem,
        "options": options,
        "solution": solution,
        "answer": answer,
    }


def written(*items):
    return json.dumps({"items": list(items)}, ensure_ascii=False)


def said(letter):
    return json.dumps({"answer": letter})


DOWN = ScriptedReply(fail=ModelUnavailableError("down"))


def make(settings, writes=(), answers=(), *, daily=200, now=None, tiers=None, naps=None):
    """按需出题器 + 只有别的科目的练习服务（题库是空的）；题池和出题记录从数据目录读（模拟重启）。
    重试前的等待不真等，等了多久记进 naps。"""
    catalogs = load_subject_catalogs(settings.content_dir)
    records = load_pool(settings.data_dir / RUNTIME_POOL_FILE)
    practice = PracticeService(
        LocalQuestionBank([]),
        load_knowledge_points(settings.content_dir),
        subjects=catalogs,
        generated=records,
    )
    writer = ScriptedModel(list(writes), name="scripted:write")
    solver = ScriptedModel(list(answers), name="scripted:solve")
    router = ModelRouter(
        {Tier.reasoning: [writer], Tier.solve: [solver]} if tiers is None else tiers
    )
    kwargs = {"now": now} if now is not None else {}

    async def nap(seconds):
        if naps is not None:
            naps.append(seconds)

    generator = ItemGenerator(
        Harness(router, ToolRegistry(MATH_TOOLS)),
        practice,
        catalogs,
        pool_path=settings.data_dir / RUNTIME_POOL_FILE,
        log_path=settings.data_dir / GENERATE_LOG_FILE,
        records=records,
        daily=daily,
        rng=random.Random(0),
        sleep=nap,
        **kwargs,
    )
    return generator, practice, writer, solver


def ask(
    kp="cn7a-1",
    skill="cn7a-1.1",
    subject=Subject.chinese,
    grade=Grade.grade7,
    seen=(),
    wrong=(),
    mastery=(),
):
    return GenerateRequest(
        subject=subject,
        grade=grade,
        kp=kp,
        skill=skill,
        seen=list(seen),
        wrong=list(wrong),
        mastery=list(mastery),
    )


def stored(stem, options, solution, point="", skill="cn7a-1.2"):
    """题池里已经有的一道题（学生做过的）：直接写进运行时题池文件。"""
    keys = ("a", "b", "c", "d")
    record = GeneratedRecord.model_validate(
        model_record(
            id=pool_id(stem, list(zip(keys, options, strict=True)), "choice", "b"),
            stem=stem,
            options=[{"key": k, "text": t} for k, t in zip(keys, options, strict=True)],
            analysis=solution,
            skill=skill,
            source={"dataset": POOL_DATASET, "license": "internal", "id": skill},
            point=point,
        )
    )
    return record


def lesson_of(request):
    return user_text(request).split("这一课 / 这一节：")[1].split("（")[0]


def user_text(request):
    return "\n".join(
        m.content for m in request.messages if m.role == "user" and isinstance(m.content, str)
    )


def system_text(request):
    return "\n".join(
        m.content for m in request.messages if m.role == "system" and isinstance(m.content, str)
    )


def log_rows(settings):
    path = settings.data_dir / GENERATE_LOG_FILE
    return (
        [json.loads(line) for line in path.read_text("utf-8").splitlines()] if path.exists() else []
    )


# ---------------------------------------------------------------- 进度怎么答


async def test_requests_it_cannot_serve_are_unknown(settings):
    generator, *_ = make(settings)
    cases = [
        ask(kp="m7a-rational", skill=None, subject=Subject.math),  # 数学不按需出题
        ask(kp="cn7a-1", skill=None, subject=Subject.history),  # 科目和章对不上
        ask(kp="cn7a-1", skill="cn7a-2.1"),  # 细则不在这一章
        ask(kp="cn7a-1", skill="cn7a-1.99"),  # 没有这个细则
        ask(kp="cn7a-99", skill=None),  # 没有这一章
    ]
    for request in cases:
        response = generator.status(request)
        assert (response.state, response.reason, response.ready) == ("unavailable", "unknown", 0)
    assert generator.stats()["pending"] == 0


async def test_display_only_lessons_have_nothing_to_generate(settings):
    generator, _, writer, _ = make(settings)
    # 「热爱写作，学会观察」是写作栏目：只显示、不出题
    response = generator.status(ask(skill="cn7a-1.6"))
    assert (response.state, response.reason) == ("unavailable", "none")
    await generator.drain()
    assert writer.requests == []


@pytest.mark.parametrize("setup", ["no model", "daily zero"])
async def test_without_a_model_or_budget_it_says_so_and_queues_nothing(settings, setup):
    if setup == "no model":
        generator, *_ = make(settings, tiers={})
    else:
        generator, *_ = make(settings, daily=0)
    assert not generator.enabled
    response = generator.status(ask())
    assert (response.state, response.reason, response.need) == ("unavailable", "model", 3)
    assert generator.stats()["pending"] == 0


# ---------------------------------------------------------------- 主流程


async def test_generates_verifies_stores_and_serves_a_lesson(settings):
    first, second = SPRING[:3], SPRING[3:]
    generator, practice, writer, solver = make(
        settings,
        writes=[written(*(item(*q) for q in first)), written(*(item(*q) for q in second))],
        answers=[said("B")] * 18,
    )

    started = generator.status(ask())
    assert (started.state, started.ready, started.need) == ("generating", 0, 3)
    assert generator.stats()["pending"] == 1
    await generator.drain()

    done = generator.status(ask())
    assert (done.state, done.ready) == ("ready", 6)
    assert generator.stats() == {"accepted_today": 6, "attempts_today": 6, "pending": 0}

    # 出题：一次写三道，第二次看得到第一次收下的题；先定考点再出题（2026-11-15 用户补充的出题原则）
    assert len(writer.requests) == 2
    rules = system_text(writer.requests[0])
    assert "先定考点再出题" in rules and "考点 → 题干 → 选项 → 解析 → 答案" in rules
    prompt = user_text(writer.requests[0])
    for line in (
        "科目：语文（统编版）",
        "教材：初中语文统编版七年级上册",
        "章：七上 第一单元 春、济南的冬天等",
        "这一课 / 这一节：春（栏目：阅读）",
        "要出 3 道",
    ):
        assert line in prompt, line
    assert "已有的题" not in prompt
    again = user_text(writer.requests[1])
    assert "已有的题" in again and all(q[0] in again for q in first)

    # 求解：每道独立做 3 遍，只看题干和选项，看不到解析和答案
    assert len(solver.requests) == 18
    for request in solver.requests:
        text = user_text(request)
        assert "题目：" in text and "A. " in text and "D. " in text
        assert not any(q[2] in text for q in SPRING)

    # 题池：一行一道，核验记录齐全；出题记录每道一行
    records = load_pool(settings.data_dir / RUNTIME_POOL_FILE)
    assert len(records) == 6
    for record in records:
        assert record.subject is Subject.chinese and record.grade is Grade.grade7
        assert (record.template, record.skill, record.kp) == ("model", "cn7a-1.1", ["cn7a-1"])
        assert record.answer.value == "b" and record.id.startswith("ai-")
        assert record.verification.layers == list(MODEL_LAYERS)
        assert record.verification.solver_models == ["scripted:solve"]
        assert (record.verification.solver_agree, record.verification.solver_runs) == (3, 3)
    rows = log_rows(settings)
    assert [r["result"] for r in rows] == ["accepted"] * 6
    assert {r["point"] for r in rows} == {"《春》的内容和写法"}, "考点记进出题记录"
    assert {r["skill"] for r in rows} == {"cn7a-1.1"} and all(
        r["subject"] == "chinese" for r in rows
    )
    assert not any("student" in r or "client" in r for r in rows)

    # 马上能推、能取、能判分；判分之后才有答案和解析
    plan = practice.recommend(
        RecommendRequest(
            grade=Grade.grade7,
            subject=Subject.chinese,
            kinds=["chapter"],
            kp="cn7a-1",
            skill="cn7a-1.1",
        )
    )[0]
    assert plan.focus_kp == "cn7a-1" and plan.skill == "cn7a-1.1"
    assert len(plan.problems) == 6 and plan.skill_matched == 6
    problems = practice.get_problems([p.id for p in plan.problems])
    assert all(p.subject is Subject.chinese and len(p.options) == 4 for p in problems)
    by_stem = {r.stem: r for r in records}
    record = by_stem[SPRING[0][0]]
    wrong = practice.check(
        CheckRequest(problem_id=record.id, answer=Answer(kind="choice", value="a"))
    )
    assert not wrong.correct
    right = practice.check(
        CheckRequest(problem_id=record.id, answer=Answer(kind="choice", value="b"))
    )
    assert right.correct and right.solution == SPRING[0][2]
    assert (right.kp, right.origin) == (["cn7a-1"], "ai")

    # 做过的题不算：这一课六道都做过了，又要出
    seen = [r.id for r in records]
    assert practice.unseen(Subject.chinese, "cn7a-1", "cn7a-1.1", frozenset(seen)) == 0

    # 一点作答证据都没有也不摸底（客户端进别的科目要的是混合 + 挑战）
    first_sets = practice.recommend(
        RecommendRequest(grade=Grade.grade7, subject=Subject.chinese, kinds=["mixed", "challenge"])
    )
    assert first_sets and first_sets[0].kind == "mixed"
    assert all(s.kind != "diagnostic" for s in first_sets)


async def test_a_restart_keeps_the_pool_and_the_tutor_finds_runtime_items(settings):
    generator, *_ = make(
        settings,
        writes=[
            written(*(item(*q) for q in SPRING[:3])),
            written(*(item(*q) for q in SPRING[3:])),
        ],
        answers=[said("B")] * 18,
    )
    generator.status(ask())
    await generator.drain()

    # 重启：没配模型也照样推已经出好的题
    restarted, practice, *_ = make(settings, tiers={})
    response = restarted.status(ask())
    assert (response.state, response.ready) == ("ready", 6)
    assert practice.unseen(Subject.chinese, "cn7a-1", None, frozenset()) == 6

    # 讲题按题号找题：题库里没有，找运行时出的题（拿得到核验过的答案）
    record = load_pool(settings.data_dir / RUNTIME_POOL_FILE)[0]
    lookup = PoolLookup(LocalQuestionBank([]), (), practice.entry)
    found = lookup.by_id(record.id)
    assert found is not None and found.reference.value == "b"
    assert found.problem.subject is Subject.chinese
    assert lookup.by_id("ai-000000000000") is None


# ---------------------------------------------------------------- 跟着薄弱点出（6.5）


async def test_a_chapter_starts_with_the_lesson_the_student_got_wrong(settings, monkeypatch):
    path = settings.data_dir / RUNTIME_POOL_FILE
    old = [stored(*q) for q in JINAN]  # 济南的冬天的三道题，学生都做错了；第三道后来下架了
    for record in old:
        append_pool(record, path)
    generator, practice, writer, _ = make(settings, writes=[DOWN] * 4)
    monkeypatch.setattr(practice, "is_suspended", lambda problem_id: problem_id == old[2].id)
    request = ask(
        skill=None,
        seen=[r.id for r in old],
        # 最新的在前；不认识的、别的章的、下架的都不算
        wrong=[old[1].id, "ai-000000000000", old[2].id, old[0].id],
        mastery=[MasteryItem(kp="cn7a-2", theta=2, n=9), MasteryItem(kp="cn7a-1", theta=-1.5, n=4)],
    )

    response = generator.status(request)
    assert (response.state, response.focus) == ("generating", [old[1].id, old[0].id])
    await generator.drain()

    # 错题所在的课先出，四课都排了；只有它带着错题
    lessons = [lesson_of(r) for r in writer.requests]
    assert lessons[0] == "济南的冬天"
    assert sorted(lessons) == sorted(["春", "济南的冬天", "雨的四季", "古代诗歌四首"])
    weak = user_text(writer.requests[0])
    mistakes = weak.split("学生答错过的题")[1]
    assert mistakes.index(JINAN[1][0]) < mistakes.index(JINAN[0][0])  # 最新的错题在前
    assert "考点：比喻句的辨析" in mistakes and "正确答案：B" in mistakes and "B. 比喻" in mistakes
    assert JINAN[2][0] not in mistakes, "下架的题不拿来照着出"
    assert all("学生答错过的题" not in user_text(r) for r in writer.requests[1:])
    assert "跟着学生的薄弱点出" in system_text(writer.requests[0])
    # 这一章掌握度低（目标难度是 1）：两道在这一档、一道在相邻一档
    for line in ("第 1 道：难度 1", "第 2 道：难度 1", "第 3 道：难度 2"):
        assert line in weak, line

    # 出不成就不再说"照着错题出"：focus 只列正在出的
    after = generator.status(request)
    assert (after.reason, after.focus) == ("model", None)


async def test_a_lesson_with_mistakes_gets_more_items_written_after_them(settings):
    path = settings.data_dir / RUNTIME_POOL_FILE
    old = [stored(*q) for q in JINAN[:2]]  # 学生做过的两道
    extra = stored(*JINAN[2])  # 这一课还有一道没做过的（难度 1）
    for record in (*old, extra):
        append_pool(record, path)
    topics = ["阳光", "小山", "薄雪", "水藻", "树尖", "山坡", "村庄", "河水", "天空"]
    batches = [
        written(
            *(
                item(
                    f"《济南的冬天》写{topic}的那一段，主要想表现济南冬天的哪个特点？",
                    ["寒冷", "温晴", "荒凉", "喧闹"],
                    f"写{topic}是为了表现济南冬天温晴，不是寒冷、荒凉、喧闹。",
                    point="用对比突出济南冬天温晴",
                )
                for topic in topics[i : i + 3]
            )
        )
        for i in (0, 3, 6)
    ]
    generator, practice, writer, _ = make(settings, writes=batches, answers=[said("B")] * 27)
    seen = [r.id for r in old]

    response = generator.status(ask(skill="cn7a-1.2", seen=seen, wrong=[old[0].id]))
    assert (response.state, response.focus) == ("generating", [old[0].id])
    await generator.drain()

    # 没做过的补到 9 道（没有错题的课补到 6 道），新题都记着照着哪道错题出的和考点
    assert len(writer.requests) == 3
    new = [r for r in load_pool(path) if r.id not in {*seen, extra.id}]
    assert len(new) == 8
    assert all(r.targets == [old[0].id] for r in new)
    assert {r.point for r in new} == {"用对比突出济南冬天温晴"}
    assert practice.unseen(Subject.chinese, "cn7a-1", "cn7a-1.2", frozenset(seen)) == 9
    rows = [r for r in log_rows(settings) if r["result"] == "accepted"]
    assert len(rows) == 8 and all(r["targets"] == [old[0].id] for r in rows)
    # 没带掌握度：一批三道还是 1、2、3 各一道
    plan = [line for line in user_text(writer.requests[0]).splitlines() if line.startswith("第 ")]
    assert sorted(int(line.split("难度 ")[1][0]) for line in plan) == [1, 2, 3]

    # 推题：照着错题出的题马上能推，排在这一课别的题前面（那道难度 1 的更贴近他的目标难度，也排在后面）
    request = RecommendRequest(
        grade=Grade.grade7,
        subject=Subject.chinese,
        kinds=["chapter"],
        kp="cn7a-1",
        seen=seen,
        size=9,
        wrong=[old[0].id],
    )
    ids = [p.id for p in practice.recommend(request)[0].problems]
    assert set(ids[:8]) == {r.id for r in new} and ids[8:] == [extra.id]


def subject_item(number, core="cn7a-1.1", difficulty=2, targets=()):
    return Item(
        id=f"ai-{number:012d}",
        kps=("cn7a-1",),
        difficulty=difficulty,
        type="choice",
        figures=False,
        stem_key=f"ai-{number:012d}",
        grade="grade7",
        core=core,
        origin="ai",
        targets=targets,
    )


def test_the_recommender_gives_items_written_after_mistakes_first():
    graph = Graph([KnowledgePoint("cn7a-1", "第一单元", "grade7", "七上 第一单元")])
    missed = subject_item(0, core="cn7a-1.2")  # 学生做错的题
    targeted = [
        subject_item(n, core="cn7a-1.2", difficulty=d, targets=(missed.id,))
        for n, d in ((1, 3), (2, 1), (3, 2))
    ]
    same_lesson = [subject_item(n, core="cn7a-1.2") for n in (4, 5)]
    others = [subject_item(n) for n in range(6, 14)]
    items = [missed, *targeted, *same_lesson, *others]
    recommender = Recommender(graph, items, diagnostic=False)
    mastery = {"cn7a-1": (0.85, 4.0)}  # 目标难度正好是 2
    student = Student(
        grade="grade7",
        mastery=mastery,
        seen=frozenset({missed.id}),
        wrong=frozenset({missed.id}),
    )

    chapter = recommender.recommend(student, ["chapter"], kp="cn7a-1", size=8)[0]
    ids = [p.id for p in chapter.problems]
    assert set(ids[:3]) == {it.id for it in targeted}
    assert set(ids[3:5]) == {it.id for it in same_lesson}
    assert ids[0] == targeted[2].id, "同一层里仍按目标难度挑"
    assert missed.id not in ids
    # 混合组里这一章的题也是照着错题出的在前
    mixed = recommender.recommend(student, ["mixed"], size=6)[0]
    assert {p.id for p in mixed.problems[:3]} == {it.id for it in targeted}

    # 没带错题：targets 不起作用，和没有这个字段时完全一样
    plain = Student(grade="grade7", mastery=mastery, seen=frozenset({missed.id}))
    bare = Recommender(graph, [replace(it, targets=()) for it in items], diagnostic=False)
    for kinds in (["chapter"], ["mixed", "challenge"]):
        assert recommender.recommend(plain, kinds, kp="cn7a-1") == bare.recommend(
            plain, kinds, kp="cn7a-1"
        )


async def test_only_other_subjects_follow_mistakes(settings, monkeypatch):
    _, practice, *_ = make(settings, tiers={})
    students = []

    def spy(student, *args, **kwargs):
        students.append(student)
        return []

    monkeypatch.setattr(practice._recommender, "recommend", spy)
    monkeypatch.setattr(practice._subject_recommenders[Subject.chinese], "recommend", spy)
    for subject in (Subject.math, Subject.chinese):
        practice.recommend(
            RecommendRequest(grade=Grade.grade7, subject=subject, wrong=["ai-000000000001"])
        )
    assert [s.wrong for s in students] == [frozenset(), frozenset({"ai-000000000001"})]


# ---------------------------------------------------------------- 丢题


async def test_bad_items_are_dropped_with_reasons_and_the_lesson_cools_down(
    settings, clock, monkeypatch
):
    monkeypatch.setattr(ondemand, "ATTEMPTS", 3)
    three_options = item(SPRING[0][0], SPRING[0][1][:3], SPRING[0][2])
    needs_figure = item("如图所示，" + SPRING[1][0], SPRING[1][1], SPRING[1][2])
    disputed = item(*SPRING[2])
    generator, practice, writer, solver = make(
        settings,
        writes=[written(three_options, needs_figure, disputed), DOWN],
        answers=[said("B"), said("B"), said("C")],
        now=clock,
    )

    generator.status(ask())
    await generator.drain()

    assert practice.unseen(Subject.chinese, "cn7a-1", "cn7a-1.1", frozenset()) == 0
    assert len(solver.requests) == 3, "结构不过的题不送去求解"
    rows = log_rows(settings)
    assert [(r["result"], r["layer"]) for r in rows[:2]] == [
        ("rejected", "structure"),
        ("rejected", "structure"),
    ]
    reasons = [r["reasons"] for r in rows[:2]]
    assert all(r["point"] == "《春》的内容和写法" and r["stem"] for r in rows)
    assert ["要四个不重复的选项"] in reasons and ["题干要用到图、表或录音"] in reasons
    assert rows[2]["layer"] == "solver" and rows[2]["reasons"] == ["2/3 次和答案一样"]
    assert sorted(rows[2]["answers"]) == ["b", "b", "c"]
    assert not (settings.data_dir / RUNTIME_POOL_FILE).exists()

    # 这一课一道也没出成：歇一会儿，这段时间里说"出不了"，不再排队
    cooling = generator.status(ask())
    assert (cooling.state, cooling.reason) == ("unavailable", "model")
    assert generator.stats()["pending"] == 0

    clock.advance(31 * 60)
    retry = generator.status(ask())
    assert retry.state == "generating"
    await generator.drain()
    assert len(writer.requests) == 2
    assert log_rows(settings)[-1]["result"] == "error"


async def test_duplicates_are_dropped_before_and_after_solving(settings, clock, monkeypatch):
    monkeypatch.setattr(ondemand, "ATTEMPTS", 3)
    # 同一批里两道只差数字：都做了题，先做完的收下，另一道再查一次时丢掉
    twin_a = item("《春》第3段写了什么景物？", ["春花", "春草", "春雨", "春风"], "第三段写春草。")
    twin_b = item("《春》第4段写了什么景物？", ["春花", "春草", "春雨", "春风"], "第四段写春草。")
    generator, practice, _, solver = make(
        settings,
        writes=[written(twin_a, twin_b, item(*SPRING[0]))],
        answers=[said("B")] * 9,
        now=clock,
    )
    generator.status(ask())
    await generator.drain()
    assert practice.unseen(Subject.chinese, "cn7a-1", "cn7a-1.1", frozenset()) == 2
    dropped = [r for r in log_rows(settings) if r["result"] == "rejected"]
    assert [(r["layer"], r["reasons"]) for r in dropped] == [("dedupe", ["和这个细则已有的题重复"])]

    # 下一次写出来的和已经收下的只差数字：不用做题就丢掉
    clock.advance(31 * 60)
    twin_c = item("《春》第5段写了什么景物？", ["春风", "春雨", "春草", "春花"], "第五段写春草。")
    again, _, _, solver = make(settings, writes=[written(twin_c)], now=clock)
    monkeypatch.setattr(ondemand, "BATCH", 1)
    monkeypatch.setattr(ondemand, "ATTEMPTS", 1)
    again.status(ask())
    await again.drain()
    assert solver.requests == []
    last = log_rows(settings)[-1]
    assert (last["result"], last["layer"]) == ("rejected", "dedupe")


# ---------------------------------------------------------------- 做题的模型限流


class Counting(ScriptedModel):
    """记同时有几个调用在做：每个调用回答前先让出几次事件循环，好让别的调用插进来。"""

    def __init__(self, replies, name):
        super().__init__(replies, name=name)
        self.running = self.peak = 0

    async def stream(self, request):
        self.running += 1
        self.peak = max(self.peak, self.running)
        try:
            for _ in range(3):
                await asyncio.sleep(0)
            async for chunk in super().stream(request):
                yield chunk
        finally:
            self.running -= 1


async def test_solving_is_paced_across_lessons_generating_at_once(settings, monkeypatch):
    # 2026-11-15：一批 3 道的 9 个求解同时发出，被智谱限流（429 / 1302）。现在一章几课一起出，
    # 整个网关同时在做的求解也不超过 SOLVE_CALLS 个；一道题的 3 遍一起做
    monkeypatch.setattr(ondemand, "ATTEMPTS", 3)
    reworded = [item("读课文后回答：" + q[0], q[1], q[2]) for q in SPRING[:3]]
    writer = ScriptedModel(
        [
            written(*(item(*q) for q in SPRING[:3])),
            written(*(item(*q) for q in SPRING[3:])),
            written(*reworded),
            DOWN,
        ],
        name="scripted:write",
    )
    solver = Counting([said("B")] * 27, name="scripted:solve")
    generator, practice, *_ = make(settings, tiers={Tier.reasoning: [writer], Tier.solve: [solver]})
    generator.status(ask(skill=None))
    await generator.drain()
    assert len(solver.requests) == 27
    assert solver.peak == ondemand.SOLVE_CALLS
    assert practice.unseen(Subject.chinese, "cn7a-1", None, frozenset()) == 9


async def test_a_rate_limited_solve_is_retried_and_the_item_still_counts(settings, monkeypatch):
    # 被限流的那一遍隔一会儿重做，不当成"没做对"把题丢掉
    monkeypatch.setattr(ondemand, "ATTEMPTS", 3)
    naps = []
    generator, practice, _, solver = make(
        settings,
        writes=[written(*(item(*q) for q in SPRING[:3]))],
        answers=[DOWN, DOWN] + [said("B")] * 9,
        naps=naps,
    )
    generator.status(ask())
    await generator.drain()
    assert len(solver.requests) == 11
    assert len(naps) == 2 and set(naps) <= set(ondemand.RETRY_DELAYS)
    assert [r["result"] for r in log_rows(settings)] == ["accepted"] * 3
    assert practice.unseen(Subject.chinese, "cn7a-1", "cn7a-1.1", frozenset()) == 3
    records = load_pool(settings.data_dir / RUNTIME_POOL_FILE)
    assert {(r.verification.solver_agree, r.verification.solver_runs) for r in records} == {(3, 3)}


async def test_a_solver_that_stays_down_is_an_error_not_a_dropped_item(settings, clock):
    # 重试过了还是不可用：这几道记出错（不是题的问题），这一课这次停下、不再写，一道没收下就歇一会儿
    naps = []
    generator, practice, writer, solver = make(
        settings,
        writes=[written(*(item(*q) for q in SPRING[:3])), written(*(item(*q) for q in SPRING[3:]))],
        answers=[DOWN] * 27,
        now=clock,
        naps=naps,
    )
    generator.status(ask())
    await generator.drain()
    assert len(writer.requests) == 1, "做题的模型不可用：别再写了"
    assert len(solver.requests) == 27
    assert sorted(naps) == sorted(ondemand.RETRY_DELAYS * 9)
    rows = log_rows(settings)
    assert [(r["result"], r["layer"], r["reasons"]) for r in rows] == [
        ("error", "solver", ["做题的模型暂时不可用"])
    ] * 3
    assert not any("answers" in r for r in rows)
    assert practice.unseen(Subject.chinese, "cn7a-1", "cn7a-1.1", frozenset()) == 0
    assert generator.stats() == {"accepted_today": 0, "attempts_today": 3, "pending": 0}
    cooling = generator.status(ask())
    assert (cooling.state, cooling.reason) == ("unavailable", "model")
    restarted, *_ = make(settings, now=clock)
    assert restarted.stats()["attempts_today"] == 3


# ---------------------------------------------------------------- 排队和每天的上限


async def test_a_chapter_queues_every_lesson_that_can_have_items(settings):
    generator, _, writer, _ = make(settings, writes=[DOWN] * 4)
    response = generator.status(ask(skill=None))
    assert response.state == "generating"
    assert generator.stats()["pending"] == 4
    await generator.drain()

    lessons = sorted(
        user_text(r).split("这一课 / 这一节：")[1].split("（")[0] for r in writer.requests
    )
    assert lessons == sorted(["春", "济南的冬天", "雨的四季", "古代诗歌四首"])
    rows = log_rows(settings)
    assert [(r["result"], r["count"]) for r in rows] == [("error", 3)] * 4
    # 模型出不来：每课这次只试一次，写了的道数照样算进今天
    assert generator.stats() == {"accepted_today": 0, "attempts_today": 12, "pending": 0}
    assert generator.status(ask(skill=None)).reason == "model"


async def test_the_daily_accept_cap_holds_across_restarts_and_resets_tomorrow(settings, clock):
    generator, practice, writer, _ = make(
        settings,
        writes=[written(item(*SPRING[0]), item(*SPRING[1]))],
        answers=[said("B")] * 6,
        daily=2,
        now=clock,
    )
    generator.status(ask())
    await generator.drain()
    assert "要出 2 道" in user_text(writer.requests[0]), "不多写超过今天还能收的"
    assert practice.unseen(Subject.chinese, "cn7a-1", "cn7a-1.1", frozenset()) == 2
    capped = generator.status(ask())
    assert (capped.state, capped.ready, capped.reason) == ("unavailable", 2, "cap")

    restarted, *_ = make(settings, daily=2, now=clock)
    assert restarted.status(ask()).reason == "cap"
    assert restarted.stats()["accepted_today"] == 2

    clock.advance(24 * 3600)
    tomorrow, _, writer, _ = make(settings, writes=[DOWN], daily=2, now=clock)
    assert tomorrow.status(ask()).state == "generating"
    await tomorrow.drain()
    assert len(writer.requests) == 1


async def test_the_daily_write_cap_bounds_cost_even_when_nothing_passes(settings, clock):
    # 每天收 1 道、写 2 道：两道都没过，就不再写了（重启后从出题记录数回来）
    generator, _, writer, _ = make(
        settings,
        writes=[written(item(*SPRING[0])), written(item(*SPRING[1]))],
        answers=[said("B"), said("B"), said("C"), said("B"), said("C"), said("C")],
        daily=1,
        now=clock,
    )
    generator.status(ask())
    await generator.drain()
    assert len(writer.requests) == 2
    assert generator.stats() == {"accepted_today": 0, "attempts_today": 2, "pending": 0}
    clock.advance(31 * 60)  # 冷却过了也不行：今天写满了
    assert generator.status(ask()).reason == "cap"

    restarted, *_ = make(settings, daily=1, now=clock)
    assert restarted.stats()["attempts_today"] == 2
    assert restarted.status(ask()).reason == "cap"


async def test_lessons_generating_at_once_never_accept_past_the_daily_cap(settings):
    # 每天收 2 道：一章四课一起排，前两课各写 2 道（写满今天的 4 道），后两课不写；
    # 四道都做对了，也只收 2 道，另外两道因为今天收满了丢掉
    generator, practice, writer, _ = make(
        settings,
        writes=[
            written(item(*SPRING[0]), item(*SPRING[1])),
            written(item(*SPRING[2]), item(*SPRING[3])),
        ],
        answers=[said("B")] * 12,
        daily=2,
    )
    generator.status(ask(skill=None))
    await generator.drain()
    assert len(writer.requests) == 2
    assert practice.unseen(Subject.chinese, "cn7a-1", None, frozenset()) == 2
    rows = log_rows(settings)
    assert sorted(r["result"] for r in rows) == ["accepted", "accepted", "rejected", "rejected"]
    assert {r.get("layer") for r in rows if r["result"] == "rejected"} == {"cap"}
    assert generator.stats() == {"accepted_today": 2, "attempts_today": 4, "pending": 0}


# ---------------------------------------------------------------- 推题：别的科目不摸底


def test_subjects_skip_the_diagnostic_quiz():
    graph = Graph([KnowledgePoint("cn7a-1", "第一单元", "grade7", "七上 第一单元")])
    items = [
        Item(
            id=f"ai-{i:012d}",
            kps=("cn7a-1",),
            difficulty=2,
            type="choice",
            figures=False,
            stem_key=f"ai-{i:012d}",
            grade="grade7",
            core="cn7a-1.1",
            origin="ai",
        )
        for i in range(8)
    ]
    student = Student(grade="grade7", mastery={}, due=frozenset(), seen=frozenset())
    subject = Recommender(graph, items, diagnostic=False).recommend(student, ["mixed", "challenge"])
    assert [s.kind for s in subject][:1] == ["mixed"]
    assert all(s.kind != "diagnostic" for s in subject)
    assert len(subject[0].problems) >= 3
    math = Recommender(graph, items).recommend(student, ["mixed"])
    assert [s.kind for s in math] == ["diagnostic"]
    assert Recommender(graph, items, diagnostic=False).recommend(student, ["diagnostic"]) == []


async def test_subjects_without_items_recommend_nothing(settings):
    _, practice, *_ = make(settings, tiers={})
    for subject in (Subject.history, Subject.chinese):
        assert practice.recommend(RecommendRequest(grade=Grade.grade8, subject=subject)) == []
    assert practice.subject_graph(Subject.math) is None
    assert "his8a-1" in practice.subject_graph(Subject.history)


# ---------------------------------------------------------------- 题池记录


def model_record(**changes):
    stem, options, solution = SPRING[0]
    keys = ("a", "b", "c", "d")
    data = {
        "id": pool_id(stem, list(zip(keys, options, strict=True)), "choice", "b"),
        "grade": "grade7",
        "type": "choice",
        "stem": stem,
        "options": [{"key": k, "text": t} for k, t in zip(keys, options, strict=True)],
        "answer": {"kind": "choice", "value": "b"},
        "analysis": solution,
        "kp": ["cn7a-1"],
        "difficulty": 1,
        "source": {"dataset": POOL_DATASET, "license": "internal", "id": "cn7a-1.1"},
        "template": "model",
        "skill": "cn7a-1.1",
        "verification": {
            "layers": list(MODEL_LAYERS),
            "solver_models": ["scripted:solve"],
            "solver_agree": 3,
            "solver_runs": 3,
            "run": "ondemand-2026-09-29",
            "at": "2026-09-29T20:00:00",
        },
        "subject": "chinese",
    }
    data.update(changes)
    return data


def test_model_records_need_their_own_layers_and_carry_the_subject():
    record = GeneratedRecord.model_validate(model_record())
    entry = record.to_entry()
    assert entry.problem.subject is Subject.chinese
    assert entry.reference.value == "b"
    assert (record.point, record.targets) == ("", []), "旧记录没有考点和错题也照样能读"
    # 考点、照着哪些错题出的：不进题号（题号还是那个），也不进发给客户端的题目
    rich = GeneratedRecord.model_validate(model_record(point="拟人", targets=["ai-000000000001"]))
    assert rich.id == record.id and rich.targets == ["ai-000000000001"]
    shown = rich.to_entry().problem.model_dump()
    assert "point" not in shown and "targets" not in shown
    # 模板题（数学）还是要全部六层
    with pytest.raises(ValueError, match="not verified"):
        GeneratedRecord.model_validate(model_record(template="linear-equation"))
    assert set(MODEL_LAYERS) < set(REQUIRED_LAYERS)
    with pytest.raises(ValueError, match="not verified"):
        GeneratedRecord.model_validate(
            model_record(verification={**model_record()["verification"], "layers": ["structure"]})
        )


# ---------------------------------------------------------------- 程序检查


def draft(stem="《春》的作者是谁？", options=("鲁迅", "朱自清", "老舍", "冰心"), key="b", **kw):
    return Draft(
        stem=stem,
        options=tuple(options),
        solution=kw.get("solution", "《春》是朱自清写的散文。"),
        key=key,
        difficulty=2,
    )


@pytest.mark.parametrize(
    ("text", "key"),
    [
        ("B", "b"),
        ("b", "b"),
        ("B.", "b"),
        ("（B）", "b"),
        ("(c)", "c"),
        (" d ", "d"),
        ("A、", "a"),
        ("X", None),
        ("", None),
        ("Both", None),
        ("BC", None),
        ("答案是B", None),
    ],
)
def test_answer_letters(text, key):
    assert answer_key(text) == key


@pytest.mark.parametrize(
    ("changed", "reason"),
    [
        ({"options": ("鲁迅", "朱自清", "老舍")}, "要四个不重复的选项"),
        ({"options": ("鲁迅", "朱自清", "鲁迅", "冰心")}, "要四个不重复的选项"),
        ({"options": ("鲁迅", "朱自清", "老舍", "以上都对")}, "有「以上都对」这类选项"),
        ({"key": None}, "答案不是 A～D 之一"),
        ({"stem": "如图，《春》的作者是谁？"}, "题干要用到图、表或录音"),
        ({"stem": "下表中《春》的作者是谁？"}, "题干要用到图、表或录音"),
        ({"stem": "朱自清写的《春》，作者是谁？"}, "题干里写出了答案"),
        ({"stem": "春"}, "题干太短或太长"),
        ({"solution": "对"}, "解析太短或太长"),
    ],
)
def test_structure_checks(changed, reason):
    assert check_structure(draft()) == []
    assert reason in check_structure(draft(**changed))


def test_dedupe_ignores_digits_punctuation_spacing_and_option_order():
    a = dedupe_key("《春》第 3 段写了什么？", ["甲", "乙", "丙", "丁"])
    b = dedupe_key("《春》第4段，写了什么", ["丁", "丙", "乙", "甲"])
    assert a == b
    assert a != dedupe_key("《春》第3段写了谁？", ["甲", "乙", "丙", "丁"])


# ---------------------------------------------------------------- 接口


async def test_the_generate_endpoint(settings):
    app = create_app(settings, router=ModelRouter({}))
    async with client_for(app) as client:
        math = await client.post(
            "/v1/practice/generate",
            json={"subject": "math", "grade": "grade7", "kp": "m7a-rational"},
        )
        chinese = await client.post(
            "/v1/practice/generate",
            json={"subject": "chinese", "grade": "grade7", "kp": "cn7a-1", "skill": "cn7a-1.1"},
        )
        bad = await client.post(
            "/v1/practice/generate", json={"subject": "art", "grade": "grade7", "kp": "x"}
        )
        sets = await client.post(
            "/v1/practice/recommend", json={"grade": "grade8", "subject": "history"}
        )
        weak = {"subject": "chinese", "grade": "grade7", "kp": "cn7a-1"}
        mistakes = await client.post(
            "/v1/practice/generate",
            json={
                **weak,
                "wrong": ["ai-000000000001"],
                "mastery": [{"kp": "cn7a-1", "theta": -0.4, "n": 3}],
            },
        )
        too_many = await client.post(
            "/v1/practice/generate",
            json={**weak, "wrong": [f"ai-{i:012d}" for i in range(31)]},
        )
        weak_sets = await client.post(
            "/v1/practice/recommend",
            json={"grade": "grade8", "subject": "history", "wrong": ["ai-000000000001"]},
        )
    assert math.json() == {"state": "unavailable", "ready": 0, "need": 3, "reason": "unknown"}
    # 没配模型：说出不了题，不排队
    assert chinese.json() == {"state": "unavailable", "ready": 0, "need": 3, "reason": "model"}
    assert bad.status_code == 422
    assert sets.json() == {"sets": []}
    # 带错题和掌握度（6.5）：没有在出的就没有 focus
    assert mistakes.json() == {"state": "unavailable", "ready": 0, "need": 3, "reason": "model"}
    assert too_many.status_code == 422
    assert weak_sets.json() == {"sets": []}


# ---------------------------------------------------------------- 求解档位


def test_the_solve_tier_falls_back_to_verify_then_reasoning():
    solve, verify, reasoning = (ScriptedModel([], name=n) for n in ("s", "v", "r"))
    both = ModelRouter({Tier.solve: [solve], Tier.verify: [verify], Tier.reasoning: [reasoning]})
    assert both.get(Tier.solve).name == "s"
    assert (
        ModelRouter({Tier.verify: [verify], Tier.reasoning: [reasoning]}).get(Tier.solve).name
        == "v"
    )
    assert ModelRouter({Tier.reasoning: [reasoning]}).get(Tier.solve).name == "r"
    nothing = ModelRouter({Tier.light: [ScriptedModel([], name="l")]})
    assert not nothing.available(Tier.solve)
    with pytest.raises(ModelUnavailableError):
        nothing.get(Tier.solve)


def test_the_solve_tier_comes_from_settings(monkeypatch):
    from aigateway.config import Settings

    monkeypatch.setenv("LLM_ZHIPU_API_KEY", "test-key")
    router = ModelRouter.from_settings(
        Settings(
            _env_file=None,
            model_reasoning="zhipu:glm-5.3-flash",
            model_solve="zhipu:glm-5.3",
        )
    )
    assert router.get(Tier.solve).name != router.get(Tier.reasoning).name
    assert "glm-5.3" in router.get(Tier.solve).name
    assert "flash" not in router.get(Tier.solve).name


# ---------------------------------------------------------------- 别的科目的提示


def test_hints_name_the_subject_teacher_and_math_is_unchanged():
    assert hint_skill(Subject.math) is HINT_SKILL
    chinese = hint_skill(Subject.chinese)
    assert "初中语文老师" in chinese.instructions and "初中数学老师" not in chinese.instructions
    assert "初中道德与法治老师" in hint_skill(Subject.morality).instructions
    assert fallback_hint(1, ["有理数"]) == fallback_hint(1, ["有理数"], Subject.math)
    first = fallback_hint(1, [], Subject.chinese)
    second = fallback_hint(2, [], Subject.history)
    assert first != second and "选项" in first and "选项" in second


async def test_a_subject_item_gets_a_subject_hint(settings):
    generator, practice, *_ = make(
        settings, writes=[written(*(item(*q) for q in SPRING[:3]))], answers=[said("B")] * 9
    )
    generator.status(ask())
    await generator.drain()
    record = load_pool(settings.data_dir / RUNTIME_POOL_FILE)[0]
    tutor = ScriptedModel(['{"hint": "先想想这一句把小草当成了什么来写。"}'], name="scripted:hint")
    hints = HintService(
        practice,
        Harness(ModelRouter({Tier.light: [tutor]}), ToolRegistry(MATH_TOOLS)),
        load_knowledge_points(settings.content_dir),
    )
    response = await hints.hint(record.id, 1, client="a")
    assert response.ai
    assert "初中语文老师" in system_text(tutor.requests[0])
