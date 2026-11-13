"""板书的状态机（docs/tech/explain-agent.md 第 5 节）：模型写的一拍能不能上板。

模型一拍一拍地写（话 + 板书动作），这里按顺序收：板上有哪些卡片、哪些行，动作指向的东西是否存在，
话和公式里的数字对不对，结论是不是核验过的答案。纯函数 + 一个小状态，不碰模型和网络。

处理的原则（用户定的：宁可少一行，也不上错的一行）：
- 动作不合格（指向不存在的行、编号重复、超上限、题目上标的原话找不到或不止一处）：只丢那个动作，这一拍照常；
- 话或行里有毛病（自我纠正、问句、算错的等式、和核验答案冲突的结论、内容审核）：丢整拍。
"""

from __future__ import annotations

import math
import re
from collections.abc import Callable
from dataclasses import dataclass, field
from typing import Any

from ..harness.tools.mathtools import MathError, to_expr
from .quotes import ProblemQuotes
from .solution_check import conclusion_check, self_correction

MAX_BEATS = 24
MAX_CARDS = 6
MAX_LINES_PER_CARD = 12
MAX_ACTS = 4
MAX_SAY = 90  # 指令里要求 50 个字以内；超过这个长度的一拍一眼读不完，丢掉
MAX_CONTENT = 120
MAX_TITLE = 20
MAX_ID = 24

CARD_KINDS = ("given", "method", "step", "result")
LINE_KINDS = ("text", "formula")
MARKS = ("highlight", "underline", "circle")

# 话里出现这些词的结论句，不论板上有没有结论卡都要和核验过的答案对一对
_STRONG_CONCLUSION = re.compile(r"答案|最终|故选|综上")
_MATH_SPAN = re.compile(r"\$\$(.+?)\$\$|\$(.+?)\$", re.DOTALL)
# 不是“等于”的关系：整条不判
_NOT_EQUALITY = re.compile(r"\\approx|≈|\\neq?\b|≠|<|>|\\leq?\b|\\geq?\b|≤|≥")
_DECIMAL_LITERAL = re.compile(r"-?\d+\.(\d+)")


def _never_blocked(_text: str) -> bool:
    return False


@dataclass(frozen=True)
class Verified:
    """备课核验过的最终答案：数、选项字母（小写）。都为空表示判不了（文字答案），不核对结论。"""

    numbers: tuple[float, ...] = ()
    letters: frozenset[str] = frozenset()

    @property
    def checkable(self) -> bool:
        return bool(self.numbers or self.letters)


@dataclass(frozen=True)
class Admission:
    """一拍的处理结果。beat 是可以下发的内容（没有 id，下发时再编号）；整拍被丢时为 None。"""

    beat: dict[str, Any] | None
    notes: tuple[str, ...] = ()  # 丢整拍的原因，或丢掉了哪些动作；写进追踪和日志


@dataclass
class Board:
    """已经上板的内容。每一拍先 `admit()`，通过了才算数。"""

    verified: Verified = field(default_factory=Verified)
    blocked: Callable[[str], bool] = _never_blocked  # 内容审核：True 表示不能出现
    quotes: ProblemQuotes | None = None  # 题目的原话：`mark` 在这里找；没有题目就不收 `mark`
    cards: list[str] = field(default_factory=list)
    lines: dict[str, int] = field(default_factory=dict)  # 行编号 → 所在卡片的序号
    lines_in_card: list[int] = field(default_factory=list)
    beats: int = 0
    in_result: bool = False
    confirmed: bool = False  # 已经有一拍的结论和核验答案对上了

    @property
    def full(self) -> bool:
        return self.beats >= MAX_BEATS

    def admit(self, raw: Any) -> Admission:
        if self.full:
            return Admission(None, ("too many beats",))
        if not isinstance(raw, dict):
            return Admission(None, ("beat is not an object",))
        say = _text(raw.get("say"))
        if not say:
            return Admission(None, ("empty say",))
        if len(say) > MAX_SAY:
            return Admission(None, (f"say too long ({len(say)})",))
        draft = _Draft(self)
        acts = raw.get("acts")
        for act in (acts if isinstance(acts, list) else [])[:MAX_ACTS]:
            draft.add(act, say)
        problem = self._problem(say, draft)
        if problem is not None:
            return Admission(None, (problem,))
        # 通过了：把草稿并进板
        draft.commit()
        self.beats += 1
        if draft.confirmed:
            self.confirmed = True
        return Admission({"say": say, "acts": draft.acts}, tuple(draft.notes))

    # ------------------------------------------------------------ 整拍的检查

    def _problem(self, say: str, draft: _Draft) -> str | None:
        texts = [say, *draft.texts]
        for text in texts:
            if self.blocked(text):
                return "blocked by moderation"
            found = self_correction(text)
            if found is not None:
                return f"self-correction: {found}"
        sentences = _sentences(say)
        if sentences and sentences[-1].rstrip().endswith(("?", "？")):
            # 末尾悬着的问句：这里学生不作答，问了没人答。“为什么？因为……”这样自问自答的不算
            return "question in say"
        for text in texts:
            wrong = equality_problem(text)
            if wrong is not None:
                return f"wrong equality: {wrong}"
        if self.verified.checkable:
            return self._conclusion_problem(texts, draft)
        return None

    def _conclusion_problem(self, texts: list[str], draft: _Draft) -> str | None:
        """结论要和核验过的答案一致。只查结论卡里的话，和明说“答案 / 最终 / 故选”的话：
        中间步骤里的“所以 x=4”不是最终答案，不能拿去和它比。"""
        in_result = self.in_result or draft.opens_result
        numbers, letters = self.verified.numbers, self.verified.letters
        for text in texts:
            marked = _STRONG_CONCLUSION.search(text) is not None
            if marked or in_result:
                verdict = conclusion_check(text, numbers, letters)
                if verdict == "conflict":
                    return f"conclusion conflicts with the answer: {text[:40]}"
                if verdict == "ok":
                    draft.confirmed = True
            # 结论卡里不带开头词的话（“标价就是 160 元”）：只拿来确认，不拿来否定
            if (
                in_result
                and not draft.confirmed
                and conclusion_check(text, numbers, letters, whole=True) == "ok"
            ):
                draft.confirmed = True
        return None


class _Draft:
    """一拍里的动作，先在草稿上做，整拍通过了才并进板。"""

    def __init__(self, board: Board) -> None:
        self.board = board
        self.cards = list(board.cards)
        self.lines = dict(board.lines)
        self.lines_in_card = list(board.lines_in_card)
        self.acts: list[dict[str, Any]] = []
        self.notes: list[str] = []
        self.texts: list[str] = []  # 这一拍写进板的文字（行的内容、卡片标题），要过话一样的检查
        self.opens_result = False
        self.confirmed = False

    def commit(self) -> None:
        board = self.board
        board.cards = self.cards
        board.lines = self.lines
        board.lines_in_card = self.lines_in_card
        board.in_result = board.in_result or self.opens_result

    def add(self, raw: Any, say: str) -> None:
        if not isinstance(raw, dict):
            self.notes.append("act is not an object")
            return
        do = raw.get("do")
        at = _position(raw.get("at"), len(say))
        if do == "card":
            self._card(raw, at)
        elif do == "write":
            self._write(raw, at)
        elif do in MARKS:
            line = _identifier(raw.get("line"))
            if line is None or line not in self.lines:
                self.notes.append(f"{do} points at a line that is not on the board: {line!r}")
                return
            self.acts.append({"do": do, "at": at, "line": line})
        elif do == "mark":
            self._mark(raw, at)
        else:
            self.notes.append(f"unknown act {do!r}")

    def _mark(self, raw: dict, at: int) -> None:
        """题目上的一段原话：只有在题干 / 选项里只出现一次才收，换成题目里的原样写法。
        原话不进话的检查（结论、改口、审核）：它本来就是题目。"""
        quote = _text(raw.get("quote"))
        quotes = self.board.quotes
        if quotes is None or not quote:
            self.notes.append("mark has no quote" if quotes else "mark without a problem")
            return
        option = raw.get("option")
        found = quotes.find(quote, option if isinstance(option, str) else None)
        if found is None:
            self.notes.append(f"mark quote is not in the problem exactly once: {quote[:24]!r}")
            return
        act: dict[str, Any] = {"do": "mark", "at": at, "quote": found.quote}
        if found.option is not None:
            act["option"] = found.option
        self.acts.append(act)

    def _card(self, raw: dict, at: int) -> None:
        card = _identifier(raw.get("card"))
        if card is None or card in self.cards:
            self.notes.append(f"card id is missing or already used: {card!r}")
            return
        if len(self.cards) >= MAX_CARDS:
            self.notes.append("too many cards")
            return
        kind = raw.get("kind") if raw.get("kind") in CARD_KINDS else "step"
        title = _text(raw.get("title"))[:MAX_TITLE]
        self.cards.append(card)
        self.lines_in_card.append(0)
        if kind == "result":
            self.opens_result = True
        act: dict[str, Any] = {"do": "card", "at": at, "card": card, "kind": kind}
        if title:
            act["title"] = title
            self.texts.append(title)
        self.acts.append(act)

    def _write(self, raw: dict, at: int) -> None:
        line = _identifier(raw.get("line"))
        content = _text(raw.get("content"))
        kind = raw.get("kind") if raw.get("kind") in LINE_KINDS else "text"
        if kind == "formula":
            content = content.strip("$").strip()
        if line is None or line in self.lines:
            self.notes.append(f"line id is missing or already used: {line!r}")
            return
        if not content or len(content) > MAX_CONTENT:
            self.notes.append(f"line {line} has no content or is too long")
            return
        if not self.cards:
            # 模型忘了开卡就写：补一张解题卡，免得这一行没处放
            self.cards.append("auto")
            self.lines_in_card.append(0)
            self.acts.append({"do": "card", "at": at, "card": "auto", "kind": "step"})
        if self.lines_in_card[-1] >= MAX_LINES_PER_CARD:
            self.notes.append("too many lines in the card")
            return
        self.lines_in_card[-1] += 1
        self.lines[line] = len(self.cards) - 1
        self.acts.append({"do": "write", "at": at, "line": line, "kind": kind, "content": content})
        self.texts.append(content)


# ---------------------------------------------------------------- 数字核对


def equality_problem(text: str) -> str | None:
    """文字（或公式）里纯数字的连等式 `80×0.8=64`：每一段必须相等，不等返回那一段，否则 None。

    只判全是数字的：含字母（未知数）、单位、约等号、不等号的不判，判不了就当作没问题。
    小数结果按它写的位数容忍四舍五入或截断（`1/3=0.33`、`2/3=0.66`），算式之间必须精确相等。
    """
    spans = [m.group(1) or m.group(2) for m in _MATH_SPAN.finditer(text)]
    # 公式行本身没有 $：整段当作一个式子；有 $ 的话里只看 $ 里面的
    for span in spans or [text]:
        wrong = _chain_problem(span)
        if wrong is not None:
            return wrong
    return None


def _chain_problem(expression: str) -> str | None:
    if _NOT_EQUALITY.search(expression):
        return None
    parts = expression.split("=")
    if len(parts) < 2 or any(not part.strip() for part in parts):
        return None
    values: list[float] = []
    for part in parts:
        try:
            expr = to_expr(part)
            if expr.free_symbols:
                return None
            value = complex(expr.evalf())
        except (MathError, TypeError, ValueError, ZeroDivisionError, OverflowError):
            return None
        if value.imag != 0 or not math.isfinite(value.real):
            return None
        values.append(value.real)
    for i in range(len(values) - 1):
        if not _equal(values[i], parts[i], values[i + 1], parts[i + 1]):
            return f"{parts[i].strip()} ≠ {parts[i + 1].strip()}"
    return None


def _equal(a: float, a_text: str, b: float, b_text: str) -> bool:
    for value, other, text in ((a, b, a_text), (b, a, b_text)):
        places = _lone_decimal_places(text)
        if places is not None:
            return abs(value - other) <= 10**-places + 1e-9
    return math.isclose(a, b, rel_tol=1e-9, abs_tol=1e-9)


def _lone_decimal_places(text: str) -> int | None:
    """这一段本身就是一个小数（0.33）时返回它的小数位数；是算式（80×0.8）就不是。"""
    found = _DECIMAL_LITERAL.fullmatch(text.strip().replace("−", "-"))
    return len(found.group(1)) if found else None


# ---------------------------------------------------------------- 小工具


def _text(value: Any) -> str:
    return value.strip() if isinstance(value, str) else ""


def _identifier(value: Any) -> str | None:
    text = _text(value)
    return text if text and len(text) <= MAX_ID else None


def _position(value: Any, length: int) -> int:
    if isinstance(value, bool) or not isinstance(value, int | float):
        return 0
    return max(0, min(int(value), length))


def _sentences(text: str) -> list[str]:
    return [s for s in re.split(r"(?<=[。！？!?；;])", text) if s.strip()]
