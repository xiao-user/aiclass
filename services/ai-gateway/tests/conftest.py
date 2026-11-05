from datetime import datetime, timedelta

import pytest

from aigateway.config import Settings


class FakeClock:
    """可以手动拨动的时钟。"""

    def __init__(self, start: datetime = datetime(2026, 9, 29, 20)) -> None:
        self.value = start

    def __call__(self) -> datetime:
        return self.value

    def advance(self, seconds: float) -> None:
        self.value += timedelta(seconds=seconds)


@pytest.fixture
def clock() -> FakeClock:
    return FakeClock()


@pytest.fixture
def settings(tmp_path) -> Settings:
    return Settings(
        _env_file=None,
        data_dir=tmp_path / "data",
        ocr_engine="fake",
        # 备课后核验检查点会多调模型：脚本假模型的回复是按次数排好的，默认关掉，要测时单独打开
        # （tests/tutor/test_step_checks.py）
        plan_verify_steps=False,
    )


@pytest.fixture
def content_dir(settings):
    return settings.content_dir
