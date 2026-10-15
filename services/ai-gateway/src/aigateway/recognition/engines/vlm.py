"""视觉大模型读题（技能 recognition.read）：直接给出分好的题，用作兜底和校对。"""

from __future__ import annotations

import re
from dataclasses import dataclass
from typing import Literal

from pydantic import BaseModel, Field

from ...education.guards import KeywordModeration
from ...education.policy import LEARNING_RULES
from ...harness.models.base import ChatMessage, Tier
from ...harness.skill import Skill
from ...protocol.base import ProblemType
from ..layout import QuestionDraft


class ReadOption(BaseModel):
    key: str = Field(description="小写字母 a、b、c、d")
    text: str


class ReadQuestion(BaseModel):
    label: str | None = Field(default=None, description="印刷的题号，例如 5")
    section: str | None = Field(default=None, description="所在大题的标题，例如 二、填空题")
    type: Literal["choice", "fill", "solve"]
    stem: str = Field(description="题干：文字 + 行内公式 $...$；填空处写 ____；不含选项")
    options: list[ReadOption] = Field(default_factory=list)
    box: list[int] = Field(
        min_length=4, max_length=4, description="整道题的区域 [x0, y0, x1, y1]，取值 0～1000"
    )
    figure_boxes: list[list[int]] = Field(
        default_factory=list, description="这道题的几何图、函数图区域，格式同 box"
    )
    confidence: float = Field(ge=0, le=1, description="你对识别结果的把握")


class ReadResult(BaseModel):
    questions: list[ReadQuestion]


@dataclass(frozen=True)
class ReadInput:
    image_data_url: str
    mode: Literal["single", "page"]


READ_INSTRUCTIONS = """\
你是试卷识别助手。识别图片中的数学题，逐题输出。
1. 严格按图片内容转写，不要解题，不要补充图片里没有的内容。
2. 数学式子一律写成 LaTeX 放在 $...$ 中，例如 $x^{2}-4x+3$、$\\frac{1}{2}$、$\\angle C=90^{\\circ}$。
3. 选择题的选项单独放在 options 里，题干中保留答题括号（　　）；填空处写 ____。
4. 小题 (1)(2) 属于同一道题，放在同一个 stem 里并各自换行。
5. 坐标用相对于图片宽高的 0～1000 整数。
6. 大题标题（如"一、选择题"）写在 section 里，不单独作为一道题。"""


def _read_messages(data: ReadInput) -> list[ChatMessage]:
    hint = (
        "图片里通常只有一道题。" if data.mode == "single" else "这是整页试卷或练习，可能有多道题。"
    )
    return [ChatMessage.user_with_image(f"{hint}请识别其中的题目。", data.image_data_url)]


READ_SKILL = Skill[ReadInput, ReadResult](
    policies=(LEARNING_RULES,),
    name="recognition.read",
    tier=Tier.vision,
    instructions=READ_INSTRUCTIONS,
    build_messages=_read_messages,
    output=ReadResult,
    guards=(KeywordModeration(),),
    temperature=0.0,
    max_tokens=4000,
    max_steps=2,
)


# 题干开头的印刷题号："7."、"7、"、"第 7 题"之类；"3.5 加上……"里的 3.5 是数，不是题号
_LEADING_LABEL = re.compile(
    r"^\s*(?:第\s*(\d{1,3})\s*题\s*[\.．、:：]?|(\d{1,3})\s*[\.．、](?!\d))\s*"
)


def split_label(label: str | None, stem: str) -> tuple[str | None, str]:
    """题号单独放在 label 里，题干里不带。模型常把题号留在题干开头、label 空着：这里补回来。"""
    label = (label or "").strip() or None
    found = _LEADING_LABEL.match(stem)
    number = (found.group(1) or found.group(2)) if found else None
    if found and label in (None, number):
        return number, stem[found.end() :].strip()
    return label, stem.strip()


def drafts_from_read(result: ReadResult, width: int, height: int) -> list[QuestionDraft]:
    def box(values: list[int]) -> tuple[float, float, float, float]:
        x0, y0, x1, y1 = (max(0, min(1000, v)) / 1000 for v in values)
        return (x0 * width, y0 * height, x1 * width, y1 * height)

    drafts = []
    for q in result.questions:
        label, stem = split_label(q.label, q.stem)
        if not stem:
            continue
        drafts.append(
            QuestionDraft(
                stem=stem,
                type=ProblemType(q.type),
                options=[(o.key.lower(), o.text.strip()) for o in q.options],
                label=label,
                section=q.section,
                bbox=box(q.box),
                figure_boxes=[box(b) for b in q.figure_boxes if len(b) == 4],
                confidence=q.confidence,
            )
        )
    return drafts
