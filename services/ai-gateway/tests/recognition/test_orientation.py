"""整页被拍成侧着、倒着的：读题之前先转正，转正后的页面图交给客户端，框以它为准（ai-gateway.md 6.5）。"""

import asyncio

import cv2
import numpy as np
import pytest

from aigateway.recognition import service
from aigateway.recognition.engines import FakeLineEngine, FakeOrientationEngine
from aigateway.recognition.imaging import upright
from aigateway.recognition.service import PaddleFirstExtractor, VlmExtractor

from .samples import HEIGHT, LINES, WIDTH
from .test_vlm_extractor import harness_reading, read_reply

# 一张正着的页：左上角一块黑，转没转对一眼就能看出来
UPRIGHT = np.full((HEIGHT, WIDTH, 3), 255, dtype=np.uint8)
UPRIGHT[:200, :300] = 0

# 平板横着拍竖着的纸等情形里，图相对正着的纸顺时针转过的角度 → 做出这样的图
TURNED = {
    90: cv2.ROTATE_90_CLOCKWISE,
    180: cv2.ROTATE_180,
    270: cv2.ROTATE_90_COUNTERCLOCKWISE,
}


def turned(degrees: int) -> np.ndarray:
    return cv2.rotate(UPRIGHT, TURNED[degrees])


@pytest.mark.parametrize("degrees", [90, 180, 270])
def test_upright_undoes_the_clockwise_rotation_the_classifier_reports(degrees):
    assert np.array_equal(upright(turned(degrees), degrees), UPRIGHT)


def test_upright_leaves_an_upright_page_and_odd_angles_alone():
    assert upright(UPRIGHT, 0) is UPRIGHT
    assert upright(UPRIGHT, 45) is UPRIGHT


class RecordingLines(FakeLineEngine):
    """记下文字行引擎拿到的图：它和模型读的是同一张。"""

    image: np.ndarray | None = None

    async def read_lines(self, image):
        self.image = image
        return await super().read_lines(image)


@pytest.mark.parametrize("degrees", [90, 180, 270])
async def test_a_sideways_page_is_turned_back_before_it_is_read(degrees):
    lines = RecordingLines(LINES)
    orientation = FakeOrientationEngine(degrees, 0.92)
    extractor = VlmExtractor(harness_reading(read_reply()), lines, orientation=orientation)

    result = await extractor.extract(turned(degrees), mode="page")

    assert orientation.calls == 1
    assert np.array_equal(lines.image, UPRIGHT)  # 文字行、模型读的都是转正后的页
    # 页面图跟着转正：客户端以它为准显示和裁图，框是相对它的
    assert result.rectified is True and np.array_equal(result.page, UPRIGHT)
    first, second = (d.bbox for d in result.drafts)
    assert first[1] <= 100 and first[3] >= 162  # 文字行在转正的页上找得到，框被校准
    assert second[1] <= 330 and second[3] >= 392


@pytest.mark.parametrize(
    ("degrees", "confidence"),
    [(0, 0.95), (90, 0.5), (270, 0.79), (180, 0.3)],  # 正着的、没把握的（空白页只有 0.3 左右）
)
async def test_an_upright_or_unsure_page_is_kept_as_uploaded(degrees, confidence):
    page = turned(90)
    extractor = VlmExtractor(
        harness_reading(read_reply()), orientation=FakeOrientationEngine(degrees, confidence)
    )

    result = await extractor.extract(page, mode="page")

    assert result.page is page and result.rectified is False


class BrokenOrientation:
    name = "broken"

    async def read_orientation(self, image):
        raise RuntimeError("classifier crashed")


class SlowOrientation:
    name = "slow"

    async def read_orientation(self, image):
        await asyncio.sleep(30)


@pytest.mark.parametrize("engine", [BrokenOrientation(), SlowOrientation()])
async def test_orientation_trouble_never_stops_recognition(engine, monkeypatch):
    monkeypatch.setattr(service, "ORIENT_TIMEOUT_S", 0.05)
    page = turned(90)
    extractor = VlmExtractor(harness_reading(read_reply()), orientation=engine)

    result = await extractor.extract(page, mode="page")

    assert len(result.drafts) == 2 and result.page is page and result.rectified is False


async def test_single_mode_does_not_read_the_orientation():
    orientation = FakeOrientationEngine(90, 0.95)
    extractor = VlmExtractor(harness_reading(read_reply()), orientation=orientation)

    result = await extractor.extract(turned(90), mode="single")

    assert orientation.calls == 0 and result.rectified is False


async def test_paddle_first_hands_back_the_page_the_model_actually_read():
    vlm = VlmExtractor(
        harness_reading(read_reply()), RecordingLines(LINES), orientation=FakeOrientationEngine(90)
    )
    extractor = PaddleFirstExtractor(None, vlm)

    result = await extractor.extract(turned(90), mode="page")

    assert result.engine == "vlm" and result.rectified is True
    assert np.array_equal(result.page, UPRIGHT)
