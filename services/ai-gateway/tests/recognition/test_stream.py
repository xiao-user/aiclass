"""逐题识别的顺序、并行、终态与请求资源。"""

import asyncio
import json
from contextlib import aclosing

import numpy as np
import pytest

from aigateway.bank import LocalQuestionBank
from aigateway.harness import Harness, SkillError
from aigateway.harness.models import (
    ModelRouter,
    ModelUnavailableError,
    ScriptedModel,
    TextDelta,
    Tier,
)
from aigateway.harness.objects import ItemDone, ObjectDone
from aigateway.harness.tools import ToolRegistry
from aigateway.protocol.base import Grade, TextbookEdition
from aigateway.recognition.engines import FakeLineEngine
from aigateway.recognition.engines.base import EngineUnavailableError
from aigateway.recognition.files import FileStore
from aigateway.recognition.imaging import decode
from aigateway.recognition.layout import Extraction, QuestionDraft
from aigateway.recognition.service import (
    CLASSIFY_SKILL,
    AutoExtractor,
    ClassifyResult,
    RecognitionService,
    VlmExtractor,
)

from .samples import HEIGHT, LINES, MODEL_READ, WIDTH
from .test_service import (
    BANK_STEM,
    FIRST_STEM,
    KNOWLEDGE,
    SECOND_STEM,
    Extractor,
    photo,
    service_for,
)


@pytest.mark.parametrize("count", [0, 1, 4])
async def test_event_order_seq_regions_and_no_provisional_regions(tmp_path, count):
    service = service_for(
        tmp_path, [QuestionDraft(FIRST_STEM, bbox=(10, 20, 180, 50)) for _ in range(count)]
    )
    events = [e async for e in service.recognize_stream(decode(photo()), grade=Grade.grade8)]
    assert [e.event for e in events] == ["page", *(["problem"] * count), "regions", "done"]
    assert [e.seq for e in events] == list(range(1, count + 4))
    recognition_id = events[0].recognition_id
    assert recognition_id.startswith("rec_") and len(recognition_id) == 16
    assert all(e.recognition_id == recognition_id for e in events)
    for index, event in enumerate(events[1:-2]):
        assert event.index == index and event.item_id == f"{recognition_id}:{index}"
        assert event.page_revision == events[0].page_revision == 1
        assert event.problem.recognition.region is None
    assert [item.index for item in events[-2].items] == list(range(count))
    assert all(item.region is not None for item in events[-2].items)
    assert events[-1].count == count


def question(index=0, **updates):
    return {
        "type": "solve",
        "stem": f"{FIRST_STEM} 第{index}项",
        "box": [50, 100, 950, 200],
        "confidence": 0.9,
        **updates,
    }


class ReadGate:
    name = "test:vision"

    def __init__(self, questions, tail="]}"):
        self.questions = questions
        self.tail = tail
        self.waiting = asyncio.Event()
        self.release = asyncio.Event()
        self.closed = asyncio.Event()

    async def stream(self, request):
        try:
            yield TextDelta('{"questions":[')
            for index, value in enumerate(self.questions):
                yield TextDelta(("," if index else "") + json.dumps(value, ensure_ascii=False))
            self.waiting.set()
            await self.release.wait()
            if isinstance(self.tail, Exception):
                raise self.tail
            yield TextDelta(self.tail)
        finally:
            self.closed.set()


class ClassifyGate:
    def __init__(self, reader):
        self.reader = reader
        self.calls = asyncio.Queue()
        self.releases = {}
        self.completed = {}
        self.cancelled = set()
        self.active = self.maximum = 0

    def available(self, tier):
        return True

    def stream_object(self, *args, **kwargs):
        return self.reader.stream_object(*args, **kwargs)

    async def run(self, skill, data):
        assert skill is CLASSIFY_SKILL and len(data.stems) == 1
        stem = data.stems[0]
        self.releases[stem] = asyncio.Event()
        self.completed[stem] = asyncio.Event()
        self.active += 1
        self.maximum = max(self.maximum, self.active)
        self.calls.put_nowait(stem)
        try:
            await self.releases[stem].wait()
            return ClassifyResult(items=[["triangle"]])
        except asyncio.CancelledError:
            self.cancelled.add(stem)
            raise
        finally:
            self.active -= 1
            self.completed[stem].set()


class LinesGate:
    name = "test:lines"

    def __init__(self):
        self.started = asyncio.Event()
        self.release = asyncio.Event()
        self.closed = asyncio.Event()

    async def read_lines(self, image):
        self.started.set()
        try:
            await self.release.wait()
            return LINES
        finally:
            self.closed.set()


def vlm_service(
    tmp_path,
    model,
    *,
    lines=None,
    prefetch=None,
    concurrency=3,
    harness=None,
    deadline=90,
    fallback=None,
    auto=False,
    orientation=None,
    lines_wait_s=15,
):
    reader = Harness(ModelRouter({Tier.vision: [model]}), ToolRegistry())
    harness = harness or reader
    primary = VlmExtractor(harness, lines, orientation=orientation, lines_wait_s=lines_wait_s)
    service = RecognitionService(
        extractor=AutoExtractor(primary, fallback) if auto else primary,
        bank=LocalQuestionBank([]),
        files=FileStore(tmp_path / "files"),
        harness=harness,
        knowledge=KNOWLEDGE,
        prefetch=prefetch,
        classify_concurrency=concurrency,
        deadline_s=deadline,
    )
    return service


async def collect(service, output, **kwargs):
    async with aclosing(service.recognize_stream(decode(photo()), **kwargs)) as stream:
        async for event in stream:
            output.put_nowait(event)


async def take(queue):
    return await asyncio.wait_for(queue.get(), 2)


async def test_read_classification_prefetch_and_order_are_independently_gated(tmp_path):
    qs = [question(i) for i in range(5)]
    model, lines = ReadGate(qs), LinesGate()
    reader = Harness(ModelRouter({Tier.vision: [model]}), ToolRegistry())
    gate = ClassifyGate(reader)
    prefetched, background = [], []
    prepared = asyncio.Event()

    async def prepare():
        await prepared.wait()

    def prefetch(problem, grade, textbook):
        assert not gate.releases  # 第一题分类还没开始
        prefetched.append((problem, grade, textbook))
        background.append(asyncio.create_task(prepare()))

    service = vlm_service(
        tmp_path, model, lines=lines, prefetch=prefetch, concurrency=2, harness=gate
    )
    output = asyncio.Queue()
    runner = asyncio.create_task(
        collect(service, output, grade=Grade.grade8, textbook=TextbookEdition.bnu)
    )
    try:
        assert (await take(output)).event == "page"
        first, second = await take(gate.calls), await take(gate.calls)
        await asyncio.wait_for(model.waiting.wait(), 2)
        assert len(prefetched) == 1 and prefetched[0][1:] == (Grade.grade8, TextbookEdition.bnu)
        assert gate.maximum == 2 and output.empty() and not lines.closed.is_set()
        gate.releases[second].set()
        third = await take(gate.calls)
        gate.releases[third].set()
        fourth = await take(gate.calls)
        gate.releases[fourth].set()
        fifth = await take(gate.calls)
        gate.releases[fifth].set()
        await asyncio.wait_for(gate.completed[fifth].wait(), 2)
        assert output.empty()  # 后四题完成也不能越过第一题
        gate.releases[first].set()
        problems = [await take(output) for _ in qs]
        assert [p.index for p in problems] == list(range(5))
        assert [p.problem.stem for p in problems] == [q["stem"] for q in qs]
        assert all(p.problem.knowledge_point_ids == ["triangle"] for p in problems)
        assert not model.release.is_set() and not lines.closed.is_set()
        assert gate.maximum == 2 and gate.calls.empty()
        model.release.set()
        await asyncio.wait_for(model.closed.wait(), 2)
        assert output.empty()  # 文字行没完成，只能等 regions
        lines.release.set()
        assert (await take(output)).event == "regions"
        assert (await take(output)).event == "done"
        await asyncio.wait_for(runner, 2)
        assert not background[0].done()  # done 也不能取消共享预热
        prepared.set()
        await background[0]
    finally:
        runner.cancel()
        for task in background:
            task.cancel()
        await asyncio.gather(runner, *background, return_exceptions=True)


@pytest.mark.parametrize("bad", [None, 42, {"stem": "缺字段"}, question(confidence=2)])
async def test_bad_item_immediately_errors_after_a_valid_problem(tmp_path, bad):
    model = ReadGate([question()], tail="," + json.dumps(bad) + "]}")
    service = vlm_service(tmp_path, model)
    output = asyncio.Queue()
    runner = asyncio.create_task(collect(service, output))
    assert (await take(output)).event == "page"
    assert (await take(output)).event == "problem"
    model.release.set()
    error = await take(output)
    await runner
    assert error.event == "error" and error.code == "invalid_output" and error.count == 1
    assert error.stage == "read" and error.retryable and error.seq == 3
    assert output.empty() and model.closed.is_set()


async def test_a_later_problem_finishing_classification_first_never_overtakes(tmp_path):
    qs = [question(0), question(1)]
    model = ReadGate(qs)
    reader = Harness(ModelRouter({Tier.vision: [model]}), ToolRegistry())
    gate = ClassifyGate(reader)
    service = vlm_service(tmp_path, model, harness=gate, concurrency=2)
    output = asyncio.Queue()
    runner = asyncio.create_task(collect(service, output))
    try:
        assert (await take(output)).event == "page"
        first, second = await take(gate.calls), await take(gate.calls)
        await asyncio.wait_for(model.waiting.wait(), 2)
        gate.releases[second].set()
        await asyncio.wait_for(gate.completed[second].wait(), 2)
        model.release.set()  # 读题流还有后续片段：每个片段都会让主循环再检查一次能发哪几题
        await asyncio.wait_for(model.closed.wait(), 2)
        for _ in range(10):
            await asyncio.sleep(0)
        assert output.empty()  # 第二题先分类完，也要等第一题
        gate.releases[first].set()
        events = [await take(output) for _ in range(4)]
        assert [e.event for e in events] == ["problem", "problem", "regions", "done"]
        assert [e.problem.stem for e in events[:2]] == [q["stem"] for q in qs]
    finally:
        runner.cancel()
        await asyncio.gather(runner, return_exceptions=True)


@pytest.mark.parametrize("concurrency", [0, -1])
async def test_non_positive_classification_concurrency_still_classifies(tmp_path, concurrency):
    model = ReadGate([question()])
    model.release.set()
    service = vlm_service(tmp_path, model, concurrency=concurrency)

    async def run():
        return [e async for e in service.recognize_stream(decode(photo()))]

    events = await asyncio.wait_for(run(), 5)  # 并发数 0 若直接给信号量，分类会永远排不上
    assert [e.event for e in events] == ["page", "problem", "regions", "done"]


class StagedReadGate(ReadGate):
    """第一项给出后先停住，等测试确认它的 problem 已发出，再给第二项（坏项），之后不收尾。"""

    def __init__(self, first, second):
        super().__init__([first, second])
        self.after_first = asyncio.Event()

    async def stream(self, request):
        try:
            yield TextDelta('{"questions":[' + json.dumps(self.questions[0], ensure_ascii=False))
            await self.after_first.wait()
            # 末尾的逗号让 null / 数字这类标量项也能在这里判定完成（对象项闭合就判定了）
            yield TextDelta("," + json.dumps(self.questions[1], ensure_ascii=False) + ",")
            self.waiting.set()
            await self.release.wait()
            yield TextDelta(self.tail)
        finally:
            self.closed.set()


@pytest.mark.parametrize("bad", [None, 42, {"stem": "缺字段"}, question(confidence=2)])
async def test_bad_item_errors_without_waiting_for_the_rest_of_the_model_output(tmp_path, bad):
    model = StagedReadGate(question(), bad)
    service = vlm_service(tmp_path, model)
    output = asyncio.Queue()
    runner = asyncio.create_task(collect(service, output))
    try:
        assert (await take(output)).event == "page"
        assert (await take(output)).event == "problem"
        model.after_first.set()
        error = await take(output)  # 模型还没收尾（release 没放行）：坏项一到就报错，不跳过它继续等
        assert error.event == "error" and error.code == "invalid_output" and error.count == 1
        await asyncio.wait_for(runner, 2)
        assert model.closed.is_set() and not model.release.is_set() and output.empty()
    finally:
        runner.cancel()
        await asyncio.gather(runner, return_exceptions=True)


@pytest.mark.parametrize("tail", ["", "]", '] , "other": 1'])
async def test_unclosed_top_level_preserves_previously_sent_problem(tmp_path, tail):
    model = ReadGate([question()], tail=tail)
    output = asyncio.Queue()
    runner = asyncio.create_task(collect(vlm_service(tmp_path, model), output))
    await take(output)
    assert (await take(output)).event == "problem"
    model.release.set()
    assert (await take(output)).code == "invalid_output"
    await runner
    assert output.empty()


async def test_final_count_detects_missing_incremental_items(tmp_path):
    class MissingHarness:
        def available(self, tier):
            return False

        async def stream_object(self, *args, **kwargs):
            assert kwargs["stream_items"] == {"questions"}
            yield ItemDone("questions", 0, question())
            yield ObjectDone({"questions": [question(), question(1)]})

    service = vlm_service(tmp_path, ScriptedModel([]), harness=MissingHarness())
    events = [e async for e in service.recognize_stream(decode(photo()))]
    assert events[-1].event == "error" and events[-1].code == "invalid_output"
    assert not any(e.event == "done" for e in events)


@pytest.mark.parametrize(
    "questions", [[], [question(stem="  ")], [question(stem="1. "), question(1)]]
)
async def test_empty_stems_are_skipped_without_breaking_final_count(tmp_path, questions):
    service = vlm_service(tmp_path, ScriptedModel([json.dumps({"questions": questions})]))
    events = [e async for e in service.recognize_stream(decode(photo()))]
    expected = int(len(questions) == 2)
    assert events[-1].event == "done" and events[-1].count == expected
    assert len(events[-2].items) == expected
    assert [e.index for e in events if e.event == "problem"] == list(range(expected))


@pytest.mark.parametrize("failure", ["timeout", "skill", "unavailable", "count", "offline", "ids"])
async def test_stream_classification_uses_existing_fallback_and_catalog_filter(
    tmp_path, monkeypatch, failure
):
    started = asyncio.Event()
    calls = []
    cancelled = asyncio.Event()

    class FailingHarness:
        def available(self, tier):
            return failure != "offline"

        async def run(self, skill, data):
            calls.append(data.stems)
            started.set()
            if failure == "timeout":
                try:
                    await asyncio.Event().wait()
                finally:
                    cancelled.set()
            if failure == "skill":
                raise SkillError("bad")
            if failure == "unavailable":
                raise ModelUnavailableError("no")
            if failure == "ids":
                return ClassifyResult(
                    items=[["illegal", "triangle", "equation", "triangle", "equation"]]
                )
            return ClassifyResult(items=[])

    if failure == "timeout":
        # 等待任务已启动后取消，精确验证传入的 10 秒，不实际等 10 秒。
        async def expire_started(awaitable, *, timeout):  # noqa: ASYNC109
            assert timeout == 10
            task = asyncio.create_task(awaitable)
            await started.wait()
            task.cancel()
            await asyncio.gather(task, return_exceptions=True)
            raise TimeoutError

        monkeypatch.setattr("aigateway.recognition.service.asyncio.wait_for", expire_started)
    service = service_for(
        tmp_path, [QuestionDraft(BANK_STEM), QuestionDraft(FIRST_STEM)], harness=FailingHarness()
    )
    events = [e async for e in service.recognize_stream(decode(photo()))]
    problems = [e.problem for e in events if e.event == "problem"]
    assert problems[0].bank_hit and problems[0].knowledge_point_ids == ["bank-kp"]
    assert problems[1].knowledge_point_ids == (
        ["triangle", "equation", "triangle"] if failure == "ids" else ["equation"]
    )
    assert calls == ([] if failure == "offline" else [[FIRST_STEM]])
    if failure == "timeout":
        assert cancelled.is_set()


async def test_stream_all_bank_hits_never_classify(tmp_path):
    model = ScriptedModel([])
    service = service_for(
        tmp_path,
        [QuestionDraft(BANK_STEM)] * 3,
        harness=Harness(ModelRouter({Tier.light: [model]}), ToolRegistry()),
    )
    events = [e async for e in service.recognize_stream(decode(photo()))]
    assert events[-1].count == 3 and not model.requests


@pytest.mark.parametrize(
    "failure",
    [
        SkillError("bad"),
        ModelUnavailableError("offline"),
        EngineUnavailableError("offline"),
        RuntimeError("secret"),
        TimeoutError(),
    ],
)
@pytest.mark.parametrize("fallback_count", [None, 0, 2])
async def test_zero_sent_visual_failure_falls_back_only_when_available(
    tmp_path, failure, fallback_count
):
    class BrokenHarness:
        def available(self, tier):
            return False

        async def stream_object(self, *args, **kwargs):
            raise failure
            yield

    fallback = (
        None if fallback_count is None else Extractor([QuestionDraft(SECOND_STEM)] * fallback_count)
    )
    service = vlm_service(
        tmp_path, ScriptedModel([]), harness=BrokenHarness(), fallback=fallback, auto=True
    )
    events = [e async for e in service.recognize_stream(decode(photo()))]
    if fallback is None:
        error = events[-1]
        expected = (
            "invalid_output"
            if isinstance(failure, SkillError)
            else "engine_unavailable"
            if isinstance(failure, ModelUnavailableError | EngineUnavailableError)
            else "timeout"
            if isinstance(failure, TimeoutError)
            else "recognition_failed"
        )
        assert error.event == "error" and error.code == expected and error.count == 0
        assert (
            error.retryable == (expected != "recognition_failed") and "secret" not in error.message
        )
    else:
        assert events[-1].event == "done" and events[-1].count == fallback_count
        assert [e.event for e in events] == [
            "page",
            *(["problem"] * fallback_count),
            "regions",
            "done",
        ]


@pytest.mark.parametrize("fallback_count", [None, 0, 1])
async def test_visual_zero_items_and_local_zero_are_successful(tmp_path, fallback_count):
    fallback = (
        None if fallback_count is None else Extractor([QuestionDraft(FIRST_STEM)] * fallback_count)
    )
    service = vlm_service(
        tmp_path, ScriptedModel(['{"questions":[]}']), fallback=fallback, auto=True
    )
    events = [e async for e in service.recognize_stream(decode(photo()))]
    assert events[-1].event == "done" and events[-1].count == (fallback_count or 0)
    assert events[-2].event == "regions"


async def test_fallback_failure_has_one_error_and_no_done(tmp_path):
    class BrokenExtractor:
        name = "broken"

        async def extract(self, *args, **kwargs):
            raise EngineUnavailableError("local missing")

    service = vlm_service(
        tmp_path, ScriptedModel(['{"questions":[]}']), fallback=BrokenExtractor(), auto=True
    )
    events = [e async for e in service.recognize_stream(decode(photo()))]
    assert [e.event for e in events] == ["page", "error"]
    assert events[-1].code == "engine_unavailable"


async def test_partial_visual_failure_never_switches_engine(tmp_path):
    class ForbiddenFallback:
        name = "forbidden"

        async def extract(self, *args, **kwargs):
            pytest.fail("发过题后不得调用兜底")

    model = ReadGate([question(), question(1)], tail=SkillError("truncated"))
    service = vlm_service(tmp_path, model, fallback=ForbiddenFallback(), auto=True)
    output = asyncio.Queue()
    runner = asyncio.create_task(collect(service, output))
    await take(output)
    assert [(await take(output)).index for _ in range(2)] == [0, 1]
    model.release.set()
    error = await take(output)
    await runner
    assert error.event == "error" and error.count == 2 and error.code == "invalid_output"
    assert output.empty()


async def test_fallback_changes_page_before_any_problem(tmp_path):
    class RectifiedExtractor:
        name = "rectified"

        async def extract(self, image, *, mode):
            return Extraction([QuestionDraft(FIRST_STEM)], image[:100].copy(), True, self.name)

    service = vlm_service(
        tmp_path, ScriptedModel(['{"questions":[]}']), fallback=RectifiedExtractor(), auto=True
    )
    events = [e async for e in service.recognize_stream(decode(photo()))]
    assert [e.event for e in events] == ["page", "page", "problem", "regions", "done"]
    assert [e.page_revision for e in events[:-1]] == [1, 2, 2, 2]
    assert events[1].height == 100 and events[1].page is not None


@pytest.mark.parametrize("lines_kind", ["none", "good", "failed", "timeout"])
async def test_final_regions_use_whole_page_refinement_or_original_model_boxes(
    tmp_path, lines_kind
):
    class BrokenLines:
        name = "bad-lines"

        async def read_lines(self, image):
            raise RuntimeError("OCR failed")

    lines = {
        "none": None,
        "good": FakeLineEngine(LINES),
        "failed": BrokenLines(),
        "timeout": LinesGate(),
    }[lines_kind]
    service = vlm_service(
        tmp_path,
        ScriptedModel([json.dumps(MODEL_READ)]),
        lines=lines,
        lines_wait_s=0 if lines_kind == "timeout" else 15,
    )
    image = np.full((HEIGHT, WIDTH, 3), 255, dtype="uint8")
    events = [e async for e in service.recognize_stream(image)]
    assert events[-1].event == "done"
    region = events[-2].items[0].region
    if lines_kind == "good":
        assert region.y <= 100 / HEIGHT and region.y + region.height >= 162 / HEIGHT
    else:
        assert region.y == 0.14 and region.height == 0.04
    if lines_kind == "timeout":
        assert lines.closed.is_set()


@pytest.mark.parametrize("point", ["classifying", "first_problem", "regions"])
async def test_disconnect_cancels_and_awaits_read_lines_and_classifications_but_not_prefetch(
    tmp_path, point
):
    model, lines = ReadGate([question(i) for i in range(5)]), LinesGate()
    gate = ClassifyGate(Harness(ModelRouter({Tier.vision: [model]}), ToolRegistry()))
    background = []
    shared_finished = asyncio.Event()

    async def prepare():
        await shared_finished.wait()

    def prefetch(*args):
        background.append(asyncio.create_task(prepare()))

    service = vlm_service(
        tmp_path, model, lines=lines, harness=gate, prefetch=prefetch, concurrency=2
    )
    output = asyncio.Queue()
    runner = asyncio.create_task(collect(service, output, grade=Grade.grade7))
    try:
        await take(output)
        first, second = await take(gate.calls), await take(gate.calls)
        await asyncio.wait_for(model.waiting.wait(), 2)
        if point != "classifying":
            gate.releases[first].set()
            assert (await take(output)).event == "problem"
        if point == "regions":
            gate.releases[second].set()
            for _ in range(3):
                stem = await take(gate.calls)
                gate.releases[stem].set()
            for _ in range(4):
                await take(output)
            model.release.set()
            await asyncio.wait_for(model.closed.wait(), 2)
        runner.cancel()
        await asyncio.gather(runner, return_exceptions=True)
        assert model.closed.is_set() and lines.closed.is_set() and gate.active == 0
        assert len(background) == 1 and not background[0].done()
        if point == "classifying":
            assert gate.cancelled == {first, second} and gate.calls.empty()
        shared_finished.set()
        await background[0]
    finally:
        runner.cancel()
        for task in background:
            task.cancel()
        await asyncio.gather(runner, *background, return_exceptions=True)


async def test_disconnect_before_page_awaits_orientation(tmp_path):
    class Orientation:
        name = "blocking-orientation"

        def __init__(self):
            self.started, self.closed = asyncio.Event(), asyncio.Event()

        async def read_orientation(self, image):
            self.started.set()
            try:
                await asyncio.Event().wait()
            finally:
                self.closed.set()

    orientation = Orientation()
    model = ReadGate([question()])
    service = vlm_service(tmp_path, model, orientation=orientation)
    runner = asyncio.create_task(collect(service, asyncio.Queue()))
    await asyncio.wait_for(orientation.started.wait(), 2)
    runner.cancel()
    await asyncio.gather(runner, return_exceptions=True)
    assert orientation.closed.is_set() and not model.waiting.is_set()


async def test_total_deadline_cleans_all_owned_tasks(tmp_path):
    model, lines = ReadGate([question()]), LinesGate()
    gate = ClassifyGate(Harness(ModelRouter({Tier.vision: [model]}), ToolRegistry()))
    service = vlm_service(tmp_path, model, lines=lines, harness=gate)
    output = asyncio.Queue()
    runner = asyncio.create_task(collect(service, output))
    await take(output)
    stem = await take(gate.calls)
    await asyncio.wait_for(model.waiting.wait(), 2)
    # 推进事件循环时钟到同一绝对截止时间以后；不等待 90 秒。
    loop = asyncio.get_running_loop()
    original = loop.time
    try:
        loop.time = lambda: original() + 100
        error = await take(output)
        await runner
    finally:
        loop.time = original
        runner.cancel()
        await asyncio.gather(runner, return_exceptions=True)
    assert error.event == "error" and error.code == "timeout" and error.retryable
    assert model.closed.is_set() and lines.closed.is_set() and gate.cancelled == {stem}


async def test_missing_grade_and_prefetch_failure_do_not_fail_recognition(tmp_path):
    calls = []

    def broken(*args):
        calls.append(args)
        raise RuntimeError("prefetch failed")

    for grade in (None, Grade.grade7):
        service = vlm_service(
            tmp_path, ScriptedModel([json.dumps({"questions": [question()]})]), prefetch=broken
        )
        events = [e async for e in service.recognize_stream(decode(photo()), grade=grade)]
        assert events[-1].event == "done"
    assert len(calls) == 1


@pytest.mark.parametrize("kind", ["fake", "layout", "paddle_first"])
async def test_nonstreaming_extractors_keep_the_same_event_contract(tmp_path, kind):
    from aigateway.recognition.engines import FakeEngine
    from aigateway.recognition.layout import LayoutBlock
    from aigateway.recognition.service import LayoutExtractor, PaddleFirstExtractor

    service = service_for(tmp_path, [QuestionDraft(FIRST_STEM)])
    if kind != "fake":
        layout = LayoutExtractor(FakeEngine([LayoutBlock("text", (10, 20, 180, 50), FIRST_STEM)]))
        service._extractor = layout if kind == "layout" else PaddleFirstExtractor(layout, None)
    events = [e async for e in service.recognize_stream(decode(photo()))]
    assert [e.event for e in events] == ["page", "problem", "regions", "done"]
    assert events[-1].count == 1


async def test_regionless_items_are_present_with_omitted_region(tmp_path):
    service = service_for(tmp_path, [QuestionDraft(FIRST_STEM), QuestionDraft(SECOND_STEM)])
    events = [e async for e in service.recognize_stream(decode(photo()))]
    recognition_id = events[0].recognition_id
    assert events[-2].to_wire()["items"] == [
        {"itemId": f"{recognition_id}:{index}", "index": index} for index in range(2)
    ]


@pytest.mark.parametrize("fallback", [False, True])
async def test_auto_without_primary_handles_available_local_engine(tmp_path, fallback):
    service = service_for(tmp_path, [])
    service._extractor = AutoExtractor(None, Extractor([]) if fallback else None)
    events = [e async for e in service.recognize_stream(decode(photo()))]
    if fallback:
        assert [e.event for e in events] == ["page", "regions", "done"]
    else:
        assert [e.event for e in events] == ["error"]
        assert events[-1].code == "engine_unavailable"


async def test_done_is_terminal_even_if_consumer_resumes_after_deadline(tmp_path):
    service = service_for(tmp_path, [])
    stream = service.recognize_stream(decode(photo()))
    assert (await anext(stream)).event == "page"
    assert (await anext(stream)).event == "regions"
    assert (await anext(stream)).event == "done"
    loop, original = asyncio.get_running_loop(), asyncio.get_running_loop().time
    try:
        loop.time = lambda: original() + 100
        with pytest.raises(StopAsyncIteration):
            await anext(stream)
    finally:
        loop.time = original
        await stream.aclose()


async def test_fallback_awaits_cancelled_vlm_lines_and_queued_classifications(tmp_path):
    model, lines = (
        ReadGate([question(i) for i in range(4)], tail=SkillError("bad tail")),
        LinesGate(),
    )
    gate = ClassifyGate(Harness(ModelRouter({Tier.vision: [model]}), ToolRegistry()))

    class Fallback:
        name = "local"

        async def extract(self, image, *, mode):
            assert model.closed.is_set() and lines.closed.is_set()
            assert gate.active == 0 and len(gate.cancelled) == 2 and gate.calls.empty()
            return Extraction([], image, False, self.name)

    service = vlm_service(
        tmp_path, model, lines=lines, harness=gate, concurrency=2, auto=True, fallback=Fallback()
    )
    output = asyncio.Queue()
    runner = asyncio.create_task(collect(service, output))
    assert (await take(output)).event == "page"
    await take(gate.calls)
    await take(gate.calls)
    await asyncio.wait_for(model.waiting.wait(), 2)
    model.release.set()
    assert (await take(output)).event == "regions"
    assert (await take(output)).event == "done"
    await runner
    assert output.empty()


@pytest.mark.parametrize("raw", ["{}", '{"questions":{}}', '{"questions":[false]}'])
async def test_invalid_top_level_questions_are_not_zero_question_success(tmp_path, raw):
    service = vlm_service(tmp_path, ScriptedModel([raw]))
    events = [e async for e in service.recognize_stream(decode(photo()))]
    assert [e.event for e in events] == ["page", "error"]
    assert events[-1].code == "invalid_output" and events[-1].stage == "read"


async def test_phase_logs_and_usage_keep_recognition_id_elapsed_and_skill_names(tmp_path, caplog):
    from aigateway.harness.models import Usage
    from aigateway.ops import UsageMeter

    caplog.set_level("INFO", logger="aigateway.recognition.service")
    meter = UsageMeter(tmp_path / "usage")

    class MeteredGate(ReadGate):
        async def stream(self, request):
            async with aclosing(super().stream(request)) as stream:
                async for chunk in stream:
                    yield chunk
            yield Usage(prompt_tokens=10, completion_tokens=20)

    model = MeteredGate([question()])
    light = ScriptedModel(['{"items":[["triangle"]]}'], name="test:light")
    harness = Harness(
        ModelRouter({Tier.vision: [model], Tier.light: [light]}, meter=meter), ToolRegistry()
    )
    service = vlm_service(tmp_path, model, harness=harness, prefetch=lambda *args: True)
    events = []
    async for event in service.recognize_stream(decode(photo()), grade=Grade.grade7):
        events.append(event)
        if event.event == "problem":
            model.release.set()
    phases = [r.getMessage() for r in caplog.records if "phase=" in r.getMessage()]
    assert [p.split("phase=")[1] for p in phases] == [
        "orientation_completed",
        "first_item_closed",
        "prefetch_registered",
        "first_problem_sent",
        "read_finished",
        "regions_sent",
        "done",
    ]
    assert all(events[0].recognition_id in p and "elapsed_s=" in p for p in phases)
    assert not any(question()["stem"] in p for p in phases)
    usage = [
        json.loads(line)
        for path in (tmp_path / "usage").iterdir()
        for line in path.read_text().splitlines()
    ]
    assert sorted(item["skill"] for item in usage) == ["problem.classify", "recognition.read"]
    assert all(item["in"] == 10 and item["out"] > 0 for item in usage)


async def test_synchronous_region_work_cannot_emit_frames_past_deadline(tmp_path, monkeypatch):
    from aigateway.recognition import service as module

    service = service_for(tmp_path, [QuestionDraft(FIRST_STEM, bbox=(10, 20, 180, 50))])
    loop, original_time = asyncio.get_running_loop(), asyncio.get_running_loop().time
    original_region = module._region

    def late_region(*args):
        result = original_region(*args)
        loop.time = lambda: original_time() + 100
        return result

    monkeypatch.setattr(module, "_region", late_region)
    try:
        events = [e async for e in service.recognize_stream(decode(photo()))]
    finally:
        loop.time = original_time
    assert [e.event for e in events] == ["page", "problem", "error"]
    assert [e.seq for e in events] == [1, 2, 3]
    assert events[-1].code == "timeout" and events[-1].count == 1
    assert events[-1].stage == "regions"
