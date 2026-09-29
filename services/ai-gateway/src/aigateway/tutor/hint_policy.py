"""提示阶梯的解锁规则（docs/product/features/tutor.md「提示阶梯」）。

与客户端 apps/pad/lib/features/tutor/domain/hint_policy.dart 保持一致，测试用例也相同。
"""

from __future__ import annotations

from dataclasses import dataclass
from datetime import timedelta
from typing import ClassVar

from ..protocol.base import HintLockReason, HintStrictness
from ..protocol.tutor import HintState


@dataclass(frozen=True)
class HintPolicy:
    strictness: HintStrictness
    # 看完上一级提示后停留这么久，下一级（L2/L3）自动解锁
    idle_unlock: timedelta = timedelta(seconds=60)

    MAX_LEVEL: ClassVar[int] = 4

    @property
    def attempts_required_for_full_solution(self) -> int:
        return {
            HintStrictness.lenient: 0,
            HintStrictness.standard: 2,
            HintStrictness.strict: 3,
        }[self.strictness]

    def evaluate(
        self,
        *,
        used_level: int,
        attempts_in_step: int,
        attempts_since_last_hint: int,
        since_last_hint: timedelta,
    ) -> HintState:
        if used_level >= self.MAX_LEVEL:
            return HintState(
                used_level=self.MAX_LEVEL,
                next_level=self.MAX_LEVEL,
                available=False,
                locked_reason=HintLockReason.max_reached,
            )
        nxt = used_level + 1
        opened = HintState(used_level=used_level, next_level=nxt)
        if self.strictness == HintStrictness.lenient or nxt == 1:
            return opened

        tried_since_hint = attempts_since_last_hint > 0 or since_last_hint >= self.idle_unlock
        idle = int(self.idle_unlock.total_seconds())
        remaining = int((self.idle_unlock - since_last_hint).total_seconds())
        try_first = HintState(
            used_level=used_level,
            next_level=nxt,
            available=False,
            locked_reason=HintLockReason.try_first,
            unlock_after_seconds=min(max(remaining, 1), idle),
        )
        if nxt < self.MAX_LEVEL:
            return opened if tried_since_hint else try_first

        required = self.attempts_required_for_full_solution
        if attempts_in_step < required:
            return HintState(
                used_level=used_level,
                next_level=nxt,
                available=False,
                locked_reason=HintLockReason.need_attempts,
                attempts_needed=required - attempts_in_step,
            )
        return opened if tried_since_hint else try_first
