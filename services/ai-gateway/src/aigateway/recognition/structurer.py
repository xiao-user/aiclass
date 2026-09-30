"""结构化：一道题的版面区域 → 题干、选项、题型、图形（docs/tech/ai-gateway.md 6.1）。

这里也修补识别引擎的常见问题（来自 PP-StructureV3 的实测）：
- 同一行的选项连成一串：A.-2B.0C.6D.9
- 选项字母被包进公式：$C.\\frac{1}{2}$
- 句号被包进公式：$y=x^{2}-4x+3。$
- 选择题的括号：(）、（ ）
"""

from __future__ import annotations

import re

from ..protocol.base import ProblemType
from .imaging import Box
from .layout import QuestionDraft
from .segmenter import QuestionRegion

_LEADING_LABEL = re.compile(r"^\s*(?:第\s*\d{1,3}\s*题|例\s*\d{1,3}|\d{1,3}\s*[.．、])\s*")
_FORMULA = re.compile(r"\$[^$]*\$")
_OPTION_IN_FORMULA = re.compile(r"\s*([A-D])\s*[.．]\s*")
_PUNCT_IN_FORMULA = re.compile(r"\s*([。．，,；;])\s*$")
# 选项字母前可以紧跟上一个选项的数字（A.-2B.0），但不能紧跟字母（避免把 △ABC. 里的 C 当成选项）
_OPTION_MARK = re.compile(r"(?:(?<![A-Za-z])([A-D])\s*[.．、]|[（(]\s*([A-D])\s*[)）])")
_CHOICE_PAREN = re.compile(r"[（(]\s*[)）]|[（(]\s*$")
_REPEATED_FORMULA = re.compile(r"(\$[^$]+\$)(?:\s*\1)+")
_TRAILING_BLANK = re.compile(r"(=\$|=|是|为)\s*([。．.]?)$")
_BLANK_ARTIFACT = re.compile(r"(?<=\$)\s*[O〇]\s*(?=[。．.，,]|$)")
_CJK = re.compile(r"[\u4e00-\u9fff（），。：；？！、]")

_KNOWN_COMMANDS = {
    "frac",
    "dfrac",
    "tfrac",
    "sqrt",
    "times",
    "div",
    "cdot",
    "pm",
    "mp",
    "angle",
    "circ",
    "triangle",
    "le",
    "ge",
    "leq",
    "geq",
    "neq",
    "ne",
    "approx",
    "pi",
    "alpha",
    "beta",
    "gamma",
    "theta",
    "textstyle",
    "displaystyle",
    "left",
    "right",
    "quad",
    "qquad",
    "text",
    "overline",
    "parallel",
    "perp",
    "cong",
    "sim",
    "because",
    "therefore",
    "infty",
    "sin",
    "cos",
    "tan",
    "log",
    "ln",
    "cdots",
    "ldots",
    "dots",
    "prime",
    "mathrm",
    "mathbf",
    "vec",
    "hat",
    "bar",
    "underline",
    "odot",
    "in",
    "notin",
    "subset",
    "cup",
    "cap",
    "varnothing",
    "emptyset",
    "lg",
    "max",
    "min",
    "overrightarrow",
    "widehat",
    "backsim",
    "square",
    "Rightarrow",
    "rightarrow",
    "Leftrightarrow",
    "%",
    "{",
    "}",
    ",",
    ";",
    "!",
    " ",
}


def structure(region: QuestionRegion) -> QuestionDraft:
    text = _clean(_join(region))
    text = _LEADING_LABEL.sub("", text, count=1) if region.label else text
    stem, options = split_options(text)

    section = region.section or ""
    if len(options) >= 2 or "选择" in section:
        kind = ProblemType.choice
        stem = _CHOICE_PAREN.sub("（　　）", stem)
    elif "填空" in section or "___" in stem:
        kind = ProblemType.fill
        stem = _BLANK_ARTIFACT.sub(" ____ ", stem)
        if "___" not in stem:
            # 横线没认出来：以"="、"是"、"为"结尾的，空就在末尾
            stem = _TRAILING_BLANK.sub(r"\1 ____\2", stem.rstrip())
    else:
        kind = ProblemType.solve

    boxes = [b.bbox for b in region.blocks] + [f.bbox for f in region.figures]
    return QuestionDraft(
        stem=stem.strip(),
        type=kind,
        options=options,
        label=region.label,
        section=region.section,
        bbox=_union(boxes) if boxes else None,
        figure_boxes=[f.bbox for f in region.figures],
        confidence=_confidence(region, stem, options),
    )


def split_options(text: str) -> tuple[str, list[tuple[str, str]]]:
    """找出 A、B、C、D 依次出现的选项标记（忽略公式内部），拆成题干和选项。"""
    masked = _FORMULA.sub(lambda m: "#" * len(m.group(0)), text)
    marks = [
        (m.start(), m.end(), (m.group(1) or m.group(2))) for m in _OPTION_MARK.finditer(masked)
    ]
    chosen: list[tuple[int, int, str]] = []
    expected = "A"
    for start, end, letter in marks:
        if letter == expected:
            chosen.append((start, end, letter))
            expected = chr(ord(expected) + 1)
        elif chosen and letter > expected:
            # 中间某个选项漏识别了：跳过它，继续往后找
            chosen.append((start, end, letter))
            expected = chr(ord(letter) + 1)
    if len(chosen) < 2:
        return text, []
    stem = text[: chosen[0][0]].strip()
    options: list[tuple[str, str]] = []
    for i, (_, end, letter) in enumerate(chosen):
        stop = chosen[i + 1][0] if i + 1 < len(chosen) else len(text)
        options.append((letter.lower(), text[end:stop].strip()))
    return stem, options


def _join(region: QuestionRegion) -> str:
    """区域之间换行（小题各占一行）；区域内部的折行按中英文衔接合并。"""
    parts: list[str] = []
    for block in region.blocks:
        lines = [line.strip() for line in block.text.split("\n") if line.strip()]
        merged = ""
        for line in lines:
            if merged and not (_CJK.search(merged[-1]) or _CJK.search(line[0])):
                merged += " "
            merged += line
        if merged:
            parts.append(merged)
    return "\n".join(parts)


def _clean(text: str) -> str:
    """逐个公式修正（公式按 $ 从左到右配对，不会把结尾的 $ 当成开头）。"""

    def fix(match: re.Match[str]) -> str:
        body = match.group(0)[1:-1]
        prefix = suffix = ""
        leading = _OPTION_IN_FORMULA.match(body)
        if leading:
            prefix, body = f"{leading.group(1)}.", body[leading.end() :]
        trailing = _PUNCT_IN_FORMULA.search(body)
        if trailing:
            suffix, body = trailing.group(1), body[: trailing.start()]
        return f"{prefix}${body}${suffix}" if body.strip() else prefix + suffix

    text = _FORMULA.sub(fix, text)
    # 照片上文字行和公式区域重叠时，同一个公式会被认出两次：$A$ $A$ → $A$
    text = _REPEATED_FORMULA.sub(r"\1", text)
    return re.sub(r"[ \t]{2,}", " ", text)


def latex_sane(text: str) -> bool:
    """公式是否"看起来完整"：$ 成对、花括号配对、命令都认识、\\frac 有两组参数。"""
    if text.count("$") % 2:
        return False
    for formula in _FORMULA.findall(text):
        body = formula.strip("$")
        depth = 0
        for ch in body:
            depth += {"{": 1, "}": -1}.get(ch, 0)
            if depth < 0:
                return False
        if depth:
            return False
        for command in re.findall(r"\\([a-zA-Z]+|.)", body):
            if command not in _KNOWN_COMMANDS:
                return False
        if re.search(r"\\[dt]?frac(?!\s*\{[^{}]*(?:\{[^{}]*\}[^{}]*)*\}\s*\{)", body):
            return False
    return True


def _confidence(region: QuestionRegion, stem: str, options: list[tuple[str, str]]) -> float:
    score = min((b.score for b in region.blocks), default=0.5)
    if not latex_sane(stem) or not all(latex_sane(t) for _, t in options):
        score = min(score, 0.6)
    if any(not t for _, t in options):
        score = min(score, 0.6)
    if len(stem) < 4:
        score = min(score, 0.5)
    return round(score, 2)


def _union(boxes: list[Box]) -> Box:
    return (
        min(b[0] for b in boxes),
        min(b[1] for b in boxes),
        max(b[2] for b in boxes),
        max(b[3] for b in boxes),
    )
