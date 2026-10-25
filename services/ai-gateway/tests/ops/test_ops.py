"""运营层：限流、用量与预算、复核队列。"""

import json
from datetime import datetime, timedelta

import pytest

from aigateway.ops import BudgetExceeded, RateLimiter, ReviewLog, UsageMeter, client_label


class Clock:
    def __init__(self, start: float = 0.0) -> None:
        self.now = start

    def __call__(self) -> float:
        return self.now


def test_rate_limiter_blocks_after_the_limit_and_says_how_long_to_wait():
    clock = Clock()
    limiter = RateLimiter(clock=clock)
    assert all(limiter.hit("ipad", "heavy", 3) is None for _ in range(3))
    assert limiter.hit("ipad", "heavy", 3) == pytest.approx(60.0)
    clock.now = 59
    assert limiter.hit("ipad", "heavy", 3) == pytest.approx(1.0)
    clock.now = 60.5  # 最早的那次已滑出窗口
    assert limiter.hit("ipad", "heavy", 3) is None


def test_rate_limits_are_per_client_and_per_bucket():
    limiter = RateLimiter(clock=Clock())
    assert limiter.hit("a", "heavy", 1) is None
    assert limiter.hit("a", "heavy", 1) is not None
    assert limiter.hit("b", "heavy", 1) is None  # 别的客户端不受影响
    assert limiter.hit("a", "normal", 1) is None  # 别的接口类别也不受影响


def test_rate_limiter_forgets_idle_clients():
    clock = Clock()
    limiter = RateLimiter(clock=clock)
    for i in range(999):
        limiter.hit(f"c{i}", "x", 5)
    clock.now = 120
    limiter.hit("late", "x", 5)  # 第 1000 次调用触发清理
    assert list(limiter._hits) == [("late", "x")]


class Now:
    def __init__(self) -> None:
        self.value = datetime(2026, 10, 2, 23, 0)

    def __call__(self) -> datetime:
        return self.value


def record(meter: UsageMeter, label: str, prompt: int = 100, completion: int = 50) -> None:
    token = client_label.set(label)
    try:
        meter.record(
            tier="light", model="zhipu:glm-5.3-flash", prompt=prompt, completion=completion, ms=800
        )
    finally:
        client_label.reset(token)


def test_usage_is_counted_per_client_and_model():
    meter = UsageMeter()
    record(meter, "ipad-liu")
    record(meter, "ipad-liu", 10, 5)
    record(meter, "pad-test", 1, 1)
    snapshot = meter.snapshot()
    assert snapshot["tokens"] == 167
    assert snapshot["clients"]["ipad-liu"] == {"calls": 2, "tokens": 165}
    assert snapshot["models"]["zhipu:glm-5.3-flash"] == {"calls": 3, "in": 111, "out": 56}


def test_usage_survives_a_restart(tmp_path):
    now = Now()
    record(UsageMeter(tmp_path, now=now), "ipad-liu")
    again = UsageMeter(tmp_path, now=now)
    assert again.tokens_today("ipad-liu") == 150 and again.tokens_today() == 150


def test_usage_without_skill_context_omits_missing_first_chunk_time(tmp_path):
    meter = UsageMeter(tmp_path, now=Now())
    record(meter, "ipad-liu")
    item = json.loads((tmp_path / "2026-10-02.jsonl").read_text())
    assert item["skill"] == "-"
    assert "first_chunk_ms" not in item
    assert set(item) == {"t", "client", "tier", "model", "in", "out", "ms", "skill"}


def test_usage_restores_old_records_without_skill_or_first_chunk_time(tmp_path):
    item = {
        "t": "2026-10-02T12:00:00",
        "client": "old-pad",
        "tier": "light",
        "model": "old:model",
        "in": 21,
        "out": 13,
        "ms": 800,
    }
    (tmp_path / "2026-10-02.jsonl").write_text(json.dumps(item) + "\n")
    meter = UsageMeter(tmp_path, now=Now())
    assert meter.tokens_today() == 34
    assert meter.snapshot()["clients"] == {"old-pad": {"calls": 1, "tokens": 34}}
    assert meter.snapshot()["models"] == {"old:model": {"calls": 1, "in": 21, "out": 13}}


def test_usage_starts_over_the_next_day(tmp_path):
    now = Now()
    meter = UsageMeter(tmp_path, now=now)
    record(meter, "ipad-liu")
    now.value += timedelta(hours=2)
    assert meter.tokens_today() == 0
    assert (tmp_path / "2026-10-02.jsonl").exists()


def test_budget_is_checked_for_everyone_and_for_each_client():
    now = Now()
    meter = UsageMeter(now=now)
    record(meter, "ipad-liu", 100, 50)
    meter.check("ipad-liu", total_limit=0, client_limit=0)  # 0 = 不限
    with pytest.raises(BudgetExceeded) as everyone:
        meter.check("pad-test", total_limit=150, client_limit=0)
    assert everyone.value.scope == "all"
    assert everyone.value.retry_after_s == pytest.approx(3600)  # 离明天零点还有一小时
    with pytest.raises(BudgetExceeded) as one:
        meter.check("ipad-liu", total_limit=0, client_limit=100)
    assert one.value.scope == "ipad-liu"
    meter.check("pad-test", total_limit=0, client_limit=100)


def test_unwritable_usage_directory_does_not_break_calls(tmp_path):
    blocker = tmp_path / "usage"
    blocker.write_text("a file, not a directory")
    meter = UsageMeter(blocker)
    record(meter, "ipad-liu")
    assert meter.tokens_today() == 150


def test_review_log_keeps_latest_first_and_survives_restart(tmp_path):
    path = tmp_path / "review" / "review.jsonl"
    log = ReviewLog(path)
    token = client_label.set("ipad-liu")
    try:
        log.add("solutions_disagree", stem="题一", plan="6", solve="2")
        log.add("plan_failed", stem="题二")
    finally:
        client_label.reset(token)
    again = ReviewLog(path)
    items = again.recent()
    assert [i["kind"] for i in items] == ["plan_failed", "solutions_disagree"]
    assert items[1]["client"] == "ipad-liu" and items[1]["plan"] == "6"
    assert len(again.recent(1)) == 1
