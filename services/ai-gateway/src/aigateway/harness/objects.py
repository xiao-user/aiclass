"""增量读取一个 JSON 对象：字段一写完就交出来，文字字段还可以逐段交出（docs/tech/ai-gateway.md 4.1）。

结构化输出要等整个对象写完才能解析，学生就得等到最后一个字。这里边收边读：

    {"method": "diagnose", "resource_id": "p2", "message": "先看…", "reason": "…"}

`method`、`resource_id` 写完就交出，`message` 一段一段到。只认顶层是对象的 JSON；对象前后的多余文字
（代码块标记、说明）忽略。字符串里模型常把 LaTeX 的反斜杠写成单个（`\\frac`、`\\times`、`\\sqrt`），
这不是 JSON 转义，原样保留；`\\n` 照常是换行。这里不做修复重试，拿到的字段合不合格由调用方决定。
"""

from __future__ import annotations

import json
import re
from collections.abc import Collection
from dataclasses import dataclass
from enum import Enum, auto
from typing import Any


@dataclass(frozen=True)
class FieldStarted:
    """读到了字段名，值还没读完。"""

    key: str


@dataclass(frozen=True)
class FieldDelta:
    """逐段交出的文字字段的新增部分（已解码）。"""

    key: str
    text: str


@dataclass(frozen=True)
class FieldDone:
    """字段读完。文字字段是完整的文字，其他是解析好的 JSON 值。"""

    key: str
    value: Any


@dataclass(frozen=True)
class ItemDone:
    """被订阅的顶层数组的一个直接元素读完。"""

    key: str
    index: int
    value: Any


@dataclass(frozen=True)
class ObjectDone:
    """对象的 `}` 到了。"""

    value: dict[str, Any]


ObjectEvent = FieldStarted | FieldDelta | FieldDone | ItemDone | ObjectDone


class _State(Enum):
    SEEK = auto()  # 还没看到对象的 {
    KEY_OR_END = auto()
    KEY = auto()
    COLON = auto()
    VALUE = auto()
    STREAM = auto()  # 正在逐段交出一个文字字段
    ITEMS = auto()  # 数组开头或逗号之后：等下一个直接元素（也容忍尾逗号）
    ITEM = auto()
    ITEM_END = auto()  # 元素已经交出，只能接逗号或数组结尾
    DONE = auto()


_SPACE = " \t\r\n"
_SCALAR_END = ",}] \t\r\n"
_SIMPLE_ESCAPES = {'"': '"', "\\": "\\", "/": "/", "n": "\n"}
_CONTROL_ESCAPES = {"b": "\b", "f": "\f", "r": "\r", "t": "\t"}
_PAIR = re.compile(r"\\([\s\S])")
_HEX4 = re.compile(r"[0-9a-fA-F]{4}")


def fix_json_escapes(text: str) -> str:
    """把 JSON 文本里不是真转义的反斜杠补成双反斜杠，让 LaTeX 原样留下。

    `\\b \\f \\r \\t` 后面紧跟 ASCII 字母时不会是真的控制字符（`\\frac`、`\\times`、`\\right`），
    `\\n` 后面接字母是正常的换行（“…\\nx = 3”）；`\\sqrt`、`\\(`、`\\div` 这类不是 JSON 转义的，
    补成双反斜杠。写对的 `\\\\frac`、`\\"`、`\\uXXXX` 不动。
    """

    def fix(match: re.Match[str]) -> str:
        char = match.group(1)
        if char in _SIMPLE_ESCAPES:
            return match.group(0)
        if char == "u":
            return (
                match.group(0) if _HEX4.fullmatch(text[match.end() : match.end() + 4]) else "\\\\u"
            )
        if char in _CONTROL_ESCAPES:
            following = text[match.end() : match.end() + 1]
            return "\\\\" + char if following.isascii() and following.isalpha() else match.group(0)
        return "\\\\" + char

    return _PAIR.sub(fix, text)


def drop_trailing_commas(text: str) -> str:
    """模型偶尔在对象、数组的最后一项后面多写一个逗号（`…"}, }`）：JSON 不认，整份就要重写
    （2026-10-17 真实评测里一次备课因此多等了 33 秒）。字符串外、后面紧跟 } 或 ] 的逗号去掉，字符串里的不动。"""
    out: list[str] = []
    in_string = escaped = False
    comma: int | None = None  # 上一个可能多余的逗号在 out 里的位置
    for char in text:
        if in_string:
            out.append(char)
            if escaped:
                escaped = False
            elif char == "\\":
                escaped = True
            elif char == '"':
                in_string = False
            continue
        if char in "}]" and comma is not None:
            del out[comma]
        if char == ",":
            comma = len(out)
        elif not char.isspace():
            comma = None
            in_string = char == '"'
        out.append(char)
    return "".join(out)


def loads(raw: str) -> Any:
    """解析一个 JSON 值，容忍上面说的反斜杠、多写的结尾逗号，也容忍字符串里没转义的换行。"""
    return json.loads(fix_json_escapes(drop_trailing_commas(raw)), strict=False)


def _is_hex(text: str) -> bool:
    return all(char in "0123456789abcdefABCDEF" for char in text)


def _could_be_unicode_escape(text: str) -> bool:
    """已经收到的这几个字符，之后还有可能凑成 \\uXXXX 吗。"""
    if not text:
        return True
    if text[0] != "\\":
        return False
    return len(text) == 1 or (text[1] == "u" and _is_hex(text[2:]))


def _string_end(buf: str, start: int) -> int:
    """`buf[start]` 是开头的引号：返回结尾引号之后的位置，字符串还没写完返回 -1。"""
    i = start + 1
    while i < len(buf):
        if buf[i] == "\\":
            i += 2
        elif buf[i] == '"':
            return i + 1
        else:
            i += 1
    return -1


def _value_end(buf: str, start: int) -> int:
    """`buf[start]` 是值的第一个字符：返回这个值结束之后的位置，没写完返回 -1。"""
    if buf[start] == '"':
        return _string_end(buf, start)
    if buf[start] in "{[":
        depth, i, in_string = 0, start, False
        while i < len(buf):
            char = buf[i]
            if in_string:
                if char == "\\":
                    i += 1
                elif char == '"':
                    in_string = False
            elif char == '"':
                in_string = True
            elif char in "{[":
                depth += 1
            elif char in "}]":
                depth -= 1
                if depth == 0:
                    return i + 1
            i += 1
        return -1
    end = next((i for i in range(start, len(buf)) if buf[i] in _SCALAR_END), -1)
    return end


class ObjectStreamParser:
    """`feed()` 收一段文字，返回这一段带来的事件；`closed` 为真表示对象已经写完。"""

    def __init__(
        self, stream_strings: Collection[str] = (), stream_items: Collection[str] = ()
    ) -> None:
        self._stream = frozenset(stream_strings)
        self._stream_items = frozenset(stream_items)
        if self._stream & self._stream_items:
            raise ValueError("stream_strings and stream_items must not overlap")
        self._buf = ""
        self._pos = 0
        self._state = _State.SEEK
        self._key = ""
        self._fields: dict[str, Any] = {}
        self._text: list[str] = []
        self._items: list[Any] = []
        self._item_text: list[str] = []
        self._item_stack: list[str] = []
        self._item_string = False
        self._item_escaped = False
        self._item_scalar = False

    @property
    def closed(self) -> bool:
        return self._state is _State.DONE

    @property
    def value(self) -> dict[str, Any]:
        """已经读完的字段。"""
        return dict(self._fields)

    def feed(self, text: str) -> list[ObjectEvent]:
        events: list[ObjectEvent] = []
        if self._state is _State.DONE:
            return events
        self._buf += text
        while self._step(events):
            pass
        self._buf, self._pos = self._buf[self._pos :], 0
        return events

    def _skip(self, chars: str) -> bool:
        """跳过 chars 里的字符；后面还有字符返回 True，数据用完返回 False。"""
        buf = self._buf
        while self._pos < len(buf) and buf[self._pos] in chars:
            self._pos += 1
        return self._pos < len(buf)

    def _step(self, events: list[ObjectEvent]) -> bool:
        """往前走一步；这一步做成了返回 True，需要更多数据或已经写完返回 False。"""
        buf, state = self._buf, self._state
        if state is _State.SEEK:
            start = buf.find("{", self._pos)
            self._pos = len(buf) if start < 0 else start + 1
            if start < 0:
                return False
            self._state = _State.KEY_OR_END
            return True
        if state is _State.KEY_OR_END:
            if not self._skip(_SPACE + ","):
                return False
            if buf[self._pos] == "}":
                self._pos += 1
                self._state = _State.DONE
                events.append(ObjectDone(dict(self._fields)))
                return False
            if buf[self._pos] != '"':
                raise ValueError(f"expected a field name, got {buf[self._pos]!r}")
            self._state = _State.KEY
            return True
        if state is _State.KEY:
            end = _string_end(buf, self._pos)
            if end < 0:
                return False
            self._key = loads(buf[self._pos : end])
            self._pos = end
            self._state = _State.COLON
            events.append(FieldStarted(self._key))
            return True
        if state is _State.COLON:
            if not self._skip(_SPACE):
                return False
            if buf[self._pos] != ":":
                raise ValueError(f"expected ':' after {self._key!r}, got {buf[self._pos]!r}")
            self._pos += 1
            self._state = _State.VALUE
            return True
        if state is _State.VALUE:
            if not self._skip(_SPACE):
                return False
            if buf[self._pos] == "[" and self._key in self._stream_items:
                self._pos += 1
                self._items = []
                self._state = _State.ITEMS
                return True
            if buf[self._pos] == '"' and self._key in self._stream:
                self._pos += 1
                self._text = []
                self._state = _State.STREAM
                return True
            end = _value_end(buf, self._pos)
            if end < 0:
                return False
            value = loads(buf[self._pos : end])
            self._pos = end
            self._finish_field(value, events)
            return True
        if state is _State.STREAM:
            return self._stream_string(events)
        if state in (_State.ITEMS, _State.ITEM_END):
            if not self._skip(_SPACE):
                return False
            char = buf[self._pos]
            if char == "]":
                self._pos += 1
                self._finish_field(self._items, events)
                return True
            if state is _State.ITEM_END:
                if char != ",":
                    raise ValueError(f"expected ',' or ']' after array item, got {char!r}")
                self._pos += 1
                self._state = _State.ITEMS
                return True
            if char == ",":
                raise ValueError("expected an array item, got ','")
            self._item_text = []
            self._item_stack = []
            self._item_string = self._item_escaped = False
            self._item_scalar = char not in '{["'
            self._state = _State.ITEM
            return True
        if state is _State.ITEM:
            return self._stream_item(events)
        return False

    def _stream_item(self, events: list[ObjectEvent]) -> bool:
        """只扫描新到的字符；已消费的原文另存，feed 截断缓冲不会丢失扫描状态。"""
        while self._pos < len(self._buf):
            char = self._buf[self._pos]
            if self._item_scalar and char in _SCALAR_END:
                self._finish_item(events)
                return True  # 分隔符留给 ITEM_END
            self._item_text.append(char)
            self._pos += 1
            if self._item_string:
                if self._item_escaped:
                    self._item_escaped = False
                elif char == "\\":
                    self._item_escaped = True
                elif char == '"':
                    self._item_string = False
                    if not self._item_stack:
                        self._finish_item(events)
                        return True
            elif char == '"':
                self._item_string = True
            elif char in "{[":
                self._item_stack.append(char)
            elif char in "}]":
                opening = "{" if char == "}" else "["
                if not self._item_stack or self._item_stack.pop() != opening:
                    raise ValueError(f"unexpected bracket in array item: {char!r}")
                if not self._item_stack:
                    self._finish_item(events)
                    return True
        return False

    def _finish_item(self, events: list[ObjectEvent]) -> None:
        value = loads("".join(self._item_text))
        events.append(ItemDone(self._key, len(self._items), value))
        self._items.append(value)
        self._item_text = []
        self._state = _State.ITEM_END

    def _finish_field(self, value: Any, events: list[ObjectEvent]) -> None:
        self._fields[self._key] = value
        self._state = _State.KEY_OR_END
        events.append(FieldDone(self._key, value))

    def _stream_string(self, events: list[ObjectEvent]) -> bool:
        """文字字段：解码到哪交出到哪，只留下还没写完的转义等下一段。"""
        buf, i, out = self._buf, self._pos, []
        finished = False
        while i < len(buf):
            char = buf[i]
            if char == '"':
                finished = True
                i += 1
                break
            if char != "\\":
                out.append(char)
                i += 1
                continue
            if i + 1 >= len(buf):
                break
            nxt = buf[i + 1]
            if nxt in _SIMPLE_ESCAPES:
                out.append(_SIMPLE_ESCAPES[nxt])
                i += 2
            elif nxt in _CONTROL_ESCAPES:
                if i + 2 >= len(buf):  # 要看下一个字符才知道是不是 LaTeX（\frac）
                    break
                following = buf[i + 2]
                latex = following.isascii() and following.isalpha()
                out.append("\\" + nxt if latex else _CONTROL_ESCAPES[nxt])
                i += 2
            elif nxt == "u":
                code = buf[i + 2 : i + 6]
                if not _is_hex(code):  # 已有的字符里就有不是十六进制的：不是转义，原样留下
                    out.append("\\u")
                    i += 2
                    continue
                if len(code) < 4:
                    break
                point = int(code, 16)
                if 0xD800 <= point < 0xDC00:  # 高代理项：和后面的低代理项合成一个字
                    follow = buf[i + 6 : i + 12]
                    if len(follow) < 6 and _could_be_unicode_escape(follow):
                        break
                    if len(follow) == 6 and follow[:2] == "\\u" and _is_hex(follow[2:]):
                        low = int(follow[2:], 16)
                        if 0xDC00 <= low < 0xE000:
                            out.append(chr(0x10000 + ((point - 0xD800) << 10) + (low - 0xDC00)))
                            i += 12
                            continue
                out.append("\ufffd" if 0xD800 <= point < 0xE000 else chr(point))
                i += 6
            else:  # \sqrt \( \div：LaTeX 的写法，原样留下
                out.append("\\" + nxt)
                i += 2
        text = "".join(out)
        if text:
            self._text.append(text)
            events.append(FieldDelta(self._key, text))
        self._pos = i
        if finished:
            self._finish_field("".join(self._text), events)
            return True
        return False
