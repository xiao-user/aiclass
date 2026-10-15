"""Bounded, provenance-bearing facts; only trusted result projections can write."""

from __future__ import annotations

import json
from dataclasses import dataclass

MEMORY_TTL_S = 30 * 86400
MEMORY_CAPACITY = 200


@dataclass(frozen=True)
class MemoryWrite:
    namespace: str
    key: str
    value: dict

    def __post_init__(self):
        if not self.namespace or len(self.namespace) > 100 or not self.key or len(self.key) > 200:
            raise ValueError("invalid memory address")
        if len(json.dumps(self.value, ensure_ascii=False, allow_nan=False)) > 8000:
            raise ValueError("memory fact too large")
