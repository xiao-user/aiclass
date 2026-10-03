"""限流：每个客户端、每类接口各自一个滑动窗口（内存实现，单实例够用；多实例时换成 Redis）。

识题、开始讲题这类会调用模型的接口，限额比普通接口低得多：一个客户端写死循环也烧不光模型额度。
"""

from __future__ import annotations

import time
from collections import deque
from collections.abc import Callable


class RateLimiter:
    def __init__(self, clock: Callable[[], float] = time.monotonic) -> None:
        self._clock = clock
        self._hits: dict[tuple[str, str], deque[float]] = {}
        self._calls = 0

    def hit(self, client: str, bucket: str, limit: int, window_s: float = 60.0) -> float | None:
        """记一次请求。窗口内已达限额时不记录，返回还要等多少秒；否则返回 None。"""
        now = self._clock()
        hits = self._hits.setdefault((client, bucket), deque())
        while hits and now - hits[0] >= window_s:
            hits.popleft()
        if len(hits) >= limit:
            return window_s - (now - hits[0])
        hits.append(now)
        self._calls += 1
        if self._calls % 1000 == 0:
            self._sweep(now, window_s)
        return None

    def _sweep(self, now: float, window_s: float) -> None:
        """清掉已经没有记录的键，免得客户端越来越多时内存涨个不停。"""
        for key in [k for k, hits in self._hits.items() if not hits or now - hits[-1] >= window_s]:
            del self._hits[key]
