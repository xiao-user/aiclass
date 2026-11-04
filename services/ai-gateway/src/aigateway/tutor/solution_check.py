"""同类题讲解的一致性检查（docs/product/features/tutor.md「同类题的讲解」）。

同类题的 answer 写在讲解之前；模型没把题算清楚就动笔时，会在讲解里边改边写，甚至结论和 answer 相反
（2026-10-29 的存档里 64 条同类题讲解：3 条带自我纠正，其中一条的结论是 3、answer 是 6；还有几条
最后一步的结论和 answer 对不上，例如写着“共 3 个”而 answer 是 2）。这里只挑最明显的两种毛病，
让模型带着原因重写：

- 讲解里有自我纠正、改口的话
- 讲解最后的结论和 answer 对不上

挑不出毛病不代表讲解是对的：数学是否对，要靠生成时先算清楚，不靠这里。宁可漏掉也不要误报，
误报要多花一次备课，所以只比较写得清清楚楚的结论句。
"""

from __future__ import annotations

import math
import re
from collections.abc import Collection, Sequence
from typing import Literal

from aigateway.tutor.answers import parse_student_number

# 干净的讲解里不会出现的话。单独一个“不对”不算：选项讲解里“A 不对，因为……”是正常的；
# “等等”前面是字的不算（“整数、分数等等，都是……”）
_SELF_CORRECTION = re.compile(
    r"[？?]\s*不对|不对\s*[—–-]{1,2}|[—–-]{1,2}\s*不对|……\s*(?:不对|等等)"
    r"|重新核对|重新算|再算一次|请以.{0,8}为准|算错了|等一下"
    r"|(?<!\w)等等[，,！!]"
)

# 结论句的开头词。不含“得到 / 得出”：化简、检验这样的中间步骤也常这么写
_CONCLUSION = re.compile(r"所以|因此|故选|故答案|综上|答案|结论|最终")
_SENTENCE_END = re.compile(r"[。；;\n]")
_FRACTION = re.compile(r"(-?)\s*\\[dt]?frac\{\s*(-?\d+(?:\.\d+)?)\s*\}\{\s*(-?\d+(?:\.\d+)?)\s*\}")
_NUMBER = re.compile(r"(?<![\w.])-?\d+(?:\.\d+)?(?:/\d+(?:\.\d+)?)?")
_THOUSANDS = re.compile(r"(?<=\d),(?=\d{3}(?!\d))")
_CHOSEN = re.compile(r"(?:选|答案[是为:：]?)\s*[（(]?\s*([A-Ha-h])(?![A-Za-z0-9′'’])")
# 结论写成根号、π、科学记数法的，这里不比较
_NOT_COMPARABLE = re.compile(r"\\sqrt|√|\\pi|π|\\times\s*10|×\s*10")


def solution_problem(kind: str, value: str, steps: list[str]) -> str | None:
    """讲解有毛病就返回一句话（让模型重写时看的），没有返回 None。

    kind、value 是同类题答案的类型和值（number 是数、choice 是正确选项的字母），steps 是讲解的每一步。"""
    found = _SELF_CORRECTION.search("\n".join(steps))
    if found is not None:
        return (
            f"同类题的 solution_steps 里有自我纠正的话（“{found.group(0)}”）：先把这道同类题自己完整算清楚，"
            "再动笔，只写整理好的做法，不要在讲解里试错、改口或让学生“以验证为准”。"
        )
    sentence = _conclusion_sentence(steps[-1]) if steps else None
    if sentence is None:
        return None
    if kind == "number":
        expected = parse_student_number(value)
        claimed = _claimed_numbers(sentence)
        if (
            expected is not None
            and claimed
            and not any(_same(number, places, expected) for number, places in claimed)
        ):
            return (
                f"同类题 solution_steps 最后的结论“{_quote(sentence)}”和 answer（{value}）对不上：重新算一遍，"
                "讲解的结论必须就是 answer；如果是 answer 算错了，就改 answer。"
            )
    elif kind == "choice":
        chosen = [letter.lower() for letter in _CHOSEN.findall(sentence)]
        if chosen and value.strip().lower() not in chosen:  # “选 C，而不是选 A”里提到了 A 也不算错
            return (
                f"同类题 solution_steps 最后的结论“{_quote(sentence)}”选的是 {'、'.join(c.upper() for c in chosen)}，"
                f"和 answer（{value.upper()}）对不上：重新核对每个选项，"
                "讲解的结论必须就是 answer；如果是 answer 选错了，就改 answer。"
            )
    return None


def self_correction(text: str) -> str | None:
    """文字里有自我纠正、改口的话就返回那一句话，没有返回 None（板书讲解逐拍检查用）。"""
    found = _SELF_CORRECTION.search(text)
    return found.group(0) if found else None


def conclusion_check(
    text: str,
    numbers: Sequence[float],
    letters: Collection[str],
    *,
    whole: bool = False,
) -> Literal["ok", "conflict", "none"]:
    """文字里的结论和核验过的答案（数、选项字母）对不对得上。

    ok：结论里写的数 / 选项有一个对上了；conflict：写了数 / 选项，但没有一个对得上；
    none：没有结论句，或者写的东西判不了（根号、π 之类）。`whole=True` 时把整段文字当作结论句，
    不找“所以 / 答案”这样的开头词（结论卡里的话常常不带开头词）。比较的规则同同类题检查：
    几个数里有一个对上就算对，小数按它写的位数容忍四舍五入。
    """
    sentence = text.replace("−", "-") if whole else _conclusion_sentence(text)
    if sentence is None:
        return "none"
    claimed_any = matched = False
    if letters:
        chosen = [letter.lower() for letter in _CHOSEN.findall(sentence)]
        if chosen:
            claimed_any = True
            matched = any(letter in letters for letter in chosen)
    if numbers:
        claimed = _claimed_numbers(sentence)
        if claimed:
            claimed_any = True
            matched = matched or any(
                _same(number, places, expected)
                for number, places in claimed
                for expected in numbers
            )
    if not claimed_any:
        return "none"
    return "ok" if matched else "conflict"


def _conclusion_sentence(step: str) -> str | None:
    """最后一步里最后一句“所以 / 答案是……”；没有结论句就是 None（不做判断）。"""
    marks = list(_CONCLUSION.finditer(step))
    if not marks:
        return None
    sentence = _SENTENCE_END.split(step[marks[-1].start() :], maxsplit=1)[0]
    return sentence.replace("−", "-")


def _claimed_numbers(sentence: str) -> list[tuple[float, int]]:
    """结论句里写的数和它的小数位数（“3.33” 是 2 位，用来容忍四舍五入）；写成根号之类的不比较。"""
    if _NOT_COMPARABLE.search(sentence):
        return []
    values: list[tuple[float, int]] = []
    for sign, top, bottom in _FRACTION.findall(sentence):
        if float(bottom):
            values.append(((-1.0 if sign else 1.0) * float(top) / float(bottom), 0))
    rest = _FRACTION.sub(" ", sentence)
    # “1,200” 是一个数，“100,200,300” 是三个数：两种读法都算
    for text in (rest, _THOUSANDS.sub("", rest)):
        for token in _NUMBER.findall(text):
            number = _plain_number(token)
            if number is not None:
                places = len(token.split(".", 1)[1]) if "." in token and "/" not in token else 0
                values.append((number, places))
    return values


def _quote(sentence: str) -> str:
    text = " ".join(sentence.split())
    return text if len(text) <= 40 else text[:40] + "…"


def _plain_number(token: str) -> float | None:
    try:
        if "/" in token:
            top, bottom = token.split("/", 1)
            return float(top) / float(bottom) if float(bottom) else None
        return float(token)
    except ValueError:
        return None


def _same(number: float, places: int, expected: float) -> bool:
    if math.isclose(number, expected, rel_tol=1e-6, abs_tol=1e-9):
        return True
    return places > 0 and math.isclose(number, round(expected, places), abs_tol=1e-9)
