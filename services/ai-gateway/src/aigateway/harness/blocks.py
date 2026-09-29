"""把模型的流式文字解析成内容块，按句审核后再放行（docs/tech/ai-gateway.md 4.4）。

模型输出的格式：
    <block type="feedback" tone="positive">对！利润率是相对**进价**算的。</block>
    <block type="formula">{"latex": "x=120"}</block>
可流式的块（text / question / hint / feedback）的正文是文字；其他块的正文是 JSON。
"""

from __future__ import annotations

import json
import re
from collections.abc import Iterator, Sequence
from dataclasses import dataclass, field
from typing import Any

from pydantic import ValidationError

from ..protocol.blocks import STREAMABLE_TYPES, TUTOR_BLOCK
from .guards import GuardContext, OutputGuard, run_output_guards

_OPEN = re.compile(r"<block\s+([^>]*)>")
_ATTR = re.compile(r'(\w+)\s*=\s*"([^"]*)"')
_CLOSE = "</block>"
# 句末：中文句号、问号、叹号、分号，英文句末标点后跟空白，或换行
_SENTENCE_END = re.compile(r"[。！？；!?;]|\n|[.](?=\s)")


# ---- 解析器输出的事件 ----


@dataclass(frozen=True)
class BlockOpened:
    block_id: str
    block_type: str
    attrs: dict[str, str]


@dataclass(frozen=True)
class BlockText:
    block_id: str
    text: str


@dataclass(frozen=True)
class BlockClosed:
    block_id: str
    block: Any  # 协议中的 TutorBlock


@dataclass(frozen=True)
class BlockRejected:
    """不合格的块：丢弃，记录原因。"""

    block_id: str
    reason: str


BlockEvent = BlockOpened | BlockText | BlockClosed | BlockRejected


class BlockStreamParser:
    """增量解析标签格式。标签外的文字（模型的多余说明）直接丢弃。"""

    def __init__(self, id_prefix: str) -> None:
        self._id_prefix = id_prefix
        self._counter = 0
        self._buffer = ""
        self._current: BlockOpened | None = None
        self._body: list[str] = []

    def feed(self, text: str) -> Iterator[BlockEvent]:
        self._buffer += text
        while True:
            if self._current is None:
                match = _OPEN.search(self._buffer)
                if match is None:
                    # 保留可能是半个开始标签的尾巴
                    cut = self._buffer.rfind("<")
                    self._buffer = self._buffer[cut:] if cut >= 0 else ""
                    return
                attrs = dict(_ATTR.findall(match.group(1)))
                self._counter += 1
                self._current = BlockOpened(
                    f"{self._id_prefix}-b{self._counter}", attrs.pop("type", "text"), attrs
                )
                self._body = []
                self._buffer = self._buffer[match.end() :]
                yield self._current
                continue
            end = self._buffer.find(_CLOSE)
            if end >= 0:
                chunk = self._buffer[:end]
                self._buffer = self._buffer[end + len(_CLOSE) :]
                if chunk:
                    self._body.append(chunk)
                    yield BlockText(self._current.block_id, chunk)
                yield self._finish()
                continue
            # 还没看到结束标签：放出安全的部分，保留可能是半个结束标签的尾巴
            safe = len(self._buffer)
            for i in range(1, len(_CLOSE)):
                if _CLOSE.startswith(self._buffer[-i:]):
                    safe = len(self._buffer) - i
            if safe > 0:
                chunk, self._buffer = self._buffer[:safe], self._buffer[safe:]
                self._body.append(chunk)
                yield BlockText(self._current.block_id, chunk)
            return

    def close(self) -> Iterator[BlockEvent]:
        """模型输出结束：没有结束标签的块也收尾（模型偶尔会漏写）。"""
        if self._current is not None:
            if self._buffer:
                self._body.append(self._buffer)
                yield BlockText(self._current.block_id, self._buffer)
                self._buffer = ""
            yield self._finish()

    def _finish(self) -> BlockEvent:
        opened = self._current
        assert opened is not None
        self._current = None
        body = "".join(self._body).strip()
        try:
            return BlockClosed(opened.block_id, build_block(opened, body))
        except (ValueError, ValidationError) as error:
            return BlockRejected(opened.block_id, str(error))


def build_block(opened: BlockOpened, body: str) -> Any:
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


# ---- 按句审核 ----


@dataclass
class GuardedBlock:
    opened: BlockOpened
    pending: str = ""
    released: list[str] = field(default_factory=list)
    hits: list[str] = field(default_factory=list)


@dataclass(frozen=True)
class GuardHit:
    block_id: str
    guard: str
    reason: str


class SentenceGate:
    """可流式块的文字按句缓冲，每句过策略后才放出；块结束时用放行后的文字重建整块。"""

    def __init__(self, guards: Sequence[OutputGuard], ctx: GuardContext) -> None:
        self._guards = guards
        self._ctx = ctx
        self._open: dict[str, GuardedBlock] = {}
        self.hits: list[GuardHit] = []

    def process(self, event: BlockEvent) -> Iterator[BlockEvent | GuardHit]:
        match event:
            case BlockOpened(block_type=kind) if kind in STREAMABLE_TYPES:
                self._open[event.block_id] = GuardedBlock(event)
                yield event
            case BlockText(block_id=block_id, text=text) if block_id in self._open:
                state = self._open[block_id]
                state.pending += text
                yield from self._release(state, final=False)
            case BlockClosed(block_id=block_id) if block_id in self._open:
                state = self._open.pop(block_id)
                yield from self._release(state, final=True)
                released = "".join(state.released).strip()
                if not released:
                    yield BlockRejected(block_id, "all sentences blocked")
                    return
                yield BlockClosed(block_id, event.block.model_copy(update={"markdown": released}))
            case BlockText():
                # 非流式块的 JSON 正文不逐段推送
                return
            case _:
                yield event

    def _release(self, state: GuardedBlock, *, final: bool) -> Iterator[BlockEvent | GuardHit]:
        while True:
            match = _SENTENCE_END.search(state.pending)
            if match is None:
                if final and state.pending:
                    sentence, state.pending = state.pending, ""
                else:
                    return
            else:
                sentence = state.pending[: match.end()]
                state.pending = state.pending[match.end() :]
            result = run_output_guards(sentence, self._guards, self._ctx)
            if result.action != "allow":
                hit = GuardHit(state.opened.block_id, result.guard, result.reason)
                self.hits.append(hit)
                yield hit
            if result.action == "block" or not result.text:
                continue
            state.released.append(result.text)
            yield BlockText(state.opened.block_id, result.text)
