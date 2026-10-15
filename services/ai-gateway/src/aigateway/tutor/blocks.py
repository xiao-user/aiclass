"""Tutor protocol codec for the generic block stream parser."""

from __future__ import annotations

import json
from typing import Any

from ..harness.blocks import BlockOpened
from ..protocol.blocks import STREAMABLE_TYPES, TUTOR_BLOCK


def build_tutor_block(opened: BlockOpened, body: str) -> Any:
    data: dict[str, Any] = {"id": opened.block_id, "type": opened.block_type}
    if opened.block_type in STREAMABLE_TYPES:
        if not body:
            raise ValueError("empty block")
        data["markdown"] = body
        if opened.block_type == "hint":
            data["level"] = int(opened.attrs.get("level", "1"))
        if opened.block_type == "feedback":
            data["tone"] = opened.attrs.get("tone", "neutral")
    else:
        payload = json.loads(body) if body else {}
        if not isinstance(payload, dict):
            raise ValueError("block body must be a JSON object")
        data |= payload
        data["id"] = opened.block_id
        data["type"] = opened.block_type
    return TUTOR_BLOCK.validate_python(data)


class TutorBlockCodec:
    streamable_types = STREAMABLE_TYPES
    build = staticmethod(build_tutor_block)

    @staticmethod
    def with_text(block: Any, text: str) -> Any:
        return block.model_copy(update={"markdown": text})


TUTOR_CODEC = TutorBlockCodec()
