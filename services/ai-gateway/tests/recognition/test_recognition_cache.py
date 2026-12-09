from pathlib import Path

import numpy as np

from aigateway.bank import LocalQuestionBank
from aigateway.harness import Harness
from aigateway.harness.models import ModelRouter
from aigateway.harness.tools import ToolRegistry
from aigateway.protocol.base import Grade
from aigateway.recognition.files import FileStore
from aigateway.recognition.imaging import encode_png
from aigateway.recognition.layout import Extraction, QuestionDraft
from aigateway.recognition.service import Mode, RecognitionService


class _CountingExtractor:
    name = "counting-vlm"

    def __init__(self) -> None:
        self.calls = 0

    async def extract(self, image: np.ndarray, *, mode: Mode) -> Extraction:
        self.calls += 1
        draft = QuestionDraft(
            stem="已知 2x + 3 = 11，求 x 的值。",
            label="1",
            bbox=(0, 0, 100, 80),
            options=[],
            figure_boxes=[],
            confidence=0.95,
        )
        return Extraction([draft], image, False, self.name)


async def test_recognition_cache_serves_repeat_image_with_zero_extra_extractor_calls(
    tmp_path: Path,
):
    extractor = _CountingExtractor()
    service = RecognitionService(
        extractor=extractor,
        bank=LocalQuestionBank([]),
        files=FileStore(tmp_path),
        harness=Harness(ModelRouter({}), ToolRegistry()),
        knowledge=[],
        cache_max_entries=2,
        cache_ttl_s=3600.0,
    )
    img_a = encode_png(np.full((80, 120, 3), 240, dtype=np.uint8))
    img_b = encode_png(np.full((80, 120, 3), 200, dtype=np.uint8))
    img_c = encode_png(np.full((80, 120, 3), 160, dtype=np.uint8))

    first = await service.recognize(img_a, mode="single", grade=Grade.grade8)
    second = await service.recognize(img_a, mode="single", grade=Grade.grade8)
    assert extractor.calls == 1
    assert service.cache_stats == {"hits": 1, "misses": 1}
    assert first.model_dump() == second.model_dump()

    await service.recognize(img_a, mode="single", grade=Grade.grade9)
    assert extractor.calls == 2

    await service.recognize(img_b, mode="single", grade=Grade.grade8)
    await service.recognize(img_c, mode="single", grade=Grade.grade8)
    assert extractor.calls == 4

    await service.recognize(img_a, mode="single", grade=Grade.grade8)
    assert extractor.calls == 5

    await service.recognize(img_c, mode="single", grade=Grade.grade8)
    assert extractor.calls == 5
