"""视觉大模型读题 + 文字行校准切题框：读不出文字行、太慢、出错都不影响识题。"""

import asyncio
import json

import numpy as np
import pytest

from aigateway.harness import Harness, SkillError
from aigateway.harness.models import (
    ModelRouter,
    ScriptedModel,
    ScriptedReply,
    Tier,
)
from aigateway.harness.tools import MATH_TOOLS, ToolRegistry
from aigateway.recognition.engines import FakeLineEngine
from aigateway.recognition.engines.vlm import ReadResult, drafts_from_read
from aigateway.recognition.service import VlmExtractor

from .samples import HEIGHT, LINES, MODEL_READ, WIDTH

PAGE = np.full((HEIGHT, WIDTH, 3), 255, dtype=np.uint8)


def harness_reading(*replies: ScriptedReply | str) -> Harness:
    model = ScriptedModel(list(replies), name="test:vision")
    return Harness(ModelRouter({Tier.vision: [model]}), ToolRegistry(MATH_TOOLS))


def read_reply() -> str:
    return json.dumps(MODEL_READ, ensure_ascii=False)


def model_boxes() -> list[tuple[float, float, float, float]]:
    """不校准时的框：模型给的框原样换算成像素。"""
    drafts = drafts_from_read(ReadResult.model_validate(MODEL_READ), WIDTH, HEIGHT)
    return [d.bbox for d in drafts if d.bbox is not None]


async def test_page_boxes_are_refined_with_the_text_lines():
    lines = FakeLineEngine(LINES)
    extractor = VlmExtractor(harness_reading(read_reply()), lines)

    result = await extractor.extract(PAGE, mode="page")

    assert lines.calls == 1
    first, second = (d.bbox for d in result.drafts)
    # 题 1 的框从模型的偏下位置拉回到它的文字行（100～162）
    assert first[1] <= 100 and first[3] >= 162
    assert second[1] <= 330 and second[3] >= 392
    assert result.engine == "vlm" and result.rectified is False


async def test_without_a_line_engine_the_model_boxes_are_kept():
    extractor = VlmExtractor(harness_reading(read_reply()))
    result = await extractor.extract(PAGE, mode="page")
    assert [d.bbox for d in result.drafts] == model_boxes()


async def test_single_mode_does_not_read_lines():
    lines = FakeLineEngine(LINES)
    extractor = VlmExtractor(harness_reading(read_reply()), lines)
    result = await extractor.extract(PAGE, mode="single")
    assert lines.calls == 0
    assert [d.bbox for d in result.drafts] == model_boxes()


class BrokenLines:
    name = "broken"

    async def read_lines(self, image):
        raise RuntimeError("ocr crashed")


async def test_line_engine_failure_keeps_the_model_boxes():
    extractor = VlmExtractor(harness_reading(read_reply()), BrokenLines())
    result = await extractor.extract(PAGE, mode="page")
    assert [d.bbox for d in result.drafts] == model_boxes()


class SlowLines:
    name = "slow"

    def __init__(self) -> None:
        self.cancelled = False

    async def read_lines(self, image):
        try:
            await asyncio.sleep(30)
        except asyncio.CancelledError:
            self.cancelled = True
            raise
        return LINES


async def test_slow_lines_are_given_up_on_after_the_model_has_read():
    lines = SlowLines()
    extractor = VlmExtractor(harness_reading(read_reply()), lines, lines_wait_s=0.05)

    result = await extractor.extract(PAGE, mode="page")

    assert [d.bbox for d in result.drafts] == model_boxes()
    await asyncio.sleep(0)  # 让被取消的任务跑完
    assert lines.cancelled


def pending_line_reads() -> list[asyncio.Task]:
    return [
        task
        for task in asyncio.all_tasks()
        if task.get_name() == "recognition-lines" and not task.done()
    ]


async def test_model_failure_still_raises_and_stops_the_line_reading():
    extractor = VlmExtractor(
        harness_reading(ScriptedReply(fail=ConnectionError("down"))), SlowLines()
    )

    with pytest.raises(SkillError):
        await extractor.extract(PAGE, mode="page")
    await asyncio.sleep(0.01)  # 让被取消的任务跑完
    assert pending_line_reads() == []


async def test_no_questions_read_means_no_waiting_for_lines():
    lines = SlowLines()
    empty = json.dumps({"questions": []})
    extractor = VlmExtractor(harness_reading(empty), lines)

    result = await extractor.extract(PAGE, mode="page")

    assert result.drafts == []
    await asyncio.sleep(0.01)
    assert pending_line_reads() == []
