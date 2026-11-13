"""AI 回复的结构化内容块（ai-protocol.md 4.4），与客户端 tutor_block.dart 一一对应。"""

from __future__ import annotations

from typing import Annotated, Literal

from pydantic import Field, TypeAdapter

from .base import FeedbackTone, Wire
from .problem import Problem


class TextBlock(Wire):
    type: Literal["text"] = "text"
    id: str
    markdown: str


class MathBlock(Wire):
    type: Literal["math"] = "math"
    id: str
    latex: str


class StepsBlock(Wire):
    type: Literal["steps"] = "steps"
    id: str
    title: str | None = None
    items: list[str]


class QuestionBlock(Wire):
    type: Literal["question"] = "question"
    id: str
    markdown: str


class HintBlock(Wire):
    type: Literal["hint"] = "hint"
    id: str
    level: int
    markdown: str


class FeedbackBlock(Wire):
    """对作答的反馈卡片。讲题 2026-11-05 起不再发（改成 VerdictBlock + 老师的话），留给答疑和旧会话。"""

    type: Literal["feedback"] = "feedback"
    id: str
    tone: FeedbackTone
    markdown: str


class VerdictBlock(Wire):
    """程序判出、能断言的对错（ai-protocol.md 4.4）：客户端画在学生这次作答上、放对 / 错的声音，
    不进对话。没核验、冲突、Agent 读出的判定都不发。"""

    type: Literal["verdict"] = "verdict"
    id: str
    verdict: Literal["correct", "incorrect"]


class PlotSeries(Wire):
    expression: str
    label: str | None = None


class PlotPoint(Wire):
    x: float
    y: float
    label: str | None = None


class FunctionPlotBlock(Wire):
    type: Literal["function_plot"] = "function_plot"
    id: str
    series: list[PlotSeries]
    x_min: float = -5.0
    x_max: float = 5.0
    y_min: float | None = None
    y_max: float | None = None
    points: list[PlotPoint] = []
    caption: str | None = None


class InteractiveBlock(Wire):
    type: Literal["interactive"] = "interactive"
    id: str
    html: str
    height: float = 320.0
    title: str | None = None


class SummaryBlock(Wire):
    type: Literal["summary"] = "summary"
    id: str
    title: str
    points: list[str]


class VariantBlock(Wire):
    type: Literal["variant"] = "variant"
    id: str
    problem: Problem


NextStepAction = Literal["practice_kp", "open_mistakes", "start_tutor", "capture"]


class NextStepBlock(Wire):
    """「下一步」卡片（答疑，ai-protocol.md 4.12）。没有给学生看的文字：说明和按钮由客户端按动作生成。"""

    type: Literal["next_step"] = "next_step"
    id: str
    action: NextStepAction
    knowledge_point_id: str | None = None
    skill_id: str | None = None
    problem: Problem | None = None


class BoardAct(Wire):
    """板书上的一个动作（ai-protocol.md 4.13）。`at` 是说到话里第几个字时触发。"""

    do: Literal["card", "write", "highlight", "underline", "circle", "mark"]
    at: int = Field(default=0, ge=0)
    card: str | None = None
    # card：given 已知 / method 方法 / step 解题 / result 结论；write：text 文字行 / formula 公式行
    kind: str | None = None
    title: str | None = None
    line: str | None = None
    content: str | None = None
    # mark：题目里的一段原话（题干里只出现一次，或在选项 option 里只出现一次）
    quote: str | None = None
    option: str | None = None


class BeatBlock(Wire):
    """板书讲解的一拍：一句话和这句话里要发生的板书动作（ai-protocol.md 4.13）。"""

    type: Literal["beat"] = "beat"
    id: str
    say: str
    acts: list[BoardAct] = []


TutorBlock = Annotated[
    TextBlock
    | MathBlock
    | StepsBlock
    | QuestionBlock
    | HintBlock
    | FeedbackBlock
    | VerdictBlock
    | FunctionPlotBlock
    | InteractiveBlock
    | SummaryBlock
    | VariantBlock
    | NextStepBlock
    | BeatBlock,
    Field(discriminator="type"),
]

TUTOR_BLOCK = TypeAdapter(TutorBlock)

# 可以边生成边显示的块；其余类型整块下发
STREAMABLE_TYPES = frozenset({"text", "question", "hint", "feedback"})


def block_text(block: object) -> str | None:
    """可流式块的正文；其他块返回 None。"""
    if isinstance(block, TextBlock | QuestionBlock | HintBlock | FeedbackBlock):
        return block.markdown
    return None
