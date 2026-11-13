"""课堂大屏取答案键（ai-protocol.md 4.14）：标准答案、解析，以及"数据集自己的解析印证了没有"。

印证的规则和 question-bank.md 3.3 的零成本核对一样：选择题看解析里的"故选 X"，其他题看"故答案为 …"
按判分的规则（judge）判等。只会把能印证的标成 corroborated；写法认不出来的一律算 reference（让老师确认），
宁可多问老师一次，不把没把握的答案当客观证据。
"""

from __future__ import annotations

import re

from ..bank import BankEntry
from ..protocol.classroom import AnswerKey, AnswerStatus
from .judge import answer_label, judge

_CHOSEN = re.compile(r"故选\s*[:：]?\s*[（(]?\s*([A-Ha-h])(?![A-Za-z])")
_ANSWER = re.compile(r"故答案为\s*[:：]?\s*(.+?)\s*(?:[。；;\n]|\.(?!\d)|$)")


def answer_status(entry: BankEntry) -> AnswerStatus:
    reference = entry.reference
    analysis = (reference.analysis if reference else None) or ""
    if reference is None or not analysis:
        return "reference"
    if reference.kind == "choice":
        chosen = {match.group(1).lower() for match in _CHOSEN.finditer(analysis)}
        return "corroborated" if chosen == {reference.value.strip().lower()} else "reference"
    for match in _ANSWER.finditer(analysis):
        stated = match.group(1).strip().strip("$").strip()
        # "x=2"、"AB=5" 这种写法：等号右边才是答案
        candidates = [stated, stated.rsplit("=", 1)[-1].strip()] if "=" in stated else [stated]
        for candidate in candidates:
            try:
                if candidate and judge(reference, candidate):
                    return "corroborated"
            except Exception:  # 数据集里的写法千奇百怪：认不出来就当没印证
                continue
    return "reference"


def answer_key(entry: BankEntry) -> AnswerKey | None:
    reference = entry.reference
    if reference is None:
        return None
    choice = reference.kind == "choice"
    return AnswerKey(
        problem_id=entry.problem.id,
        kind=reference.kind,
        option=reference.value.strip().lower() if choice else None,
        text=None if choice else reference.value,
        answer_label=answer_label(reference, entry.problem.options),
        solution=reference.analysis,
        answer_status=answer_status(entry),
    )
