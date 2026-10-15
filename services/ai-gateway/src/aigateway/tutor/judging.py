"""开放式判题：只有确认正确才允许状态机推进。"""

from dataclasses import dataclass
from typing import Literal

from pydantic import BaseModel, Field

from ..harness.models.base import ChatMessage, Tier
from ..harness.skill import Skill, student_content
from ..protocol.tutor import ConversationMessage, TutorContext
from .context import conversation_text, teaching_background


class Judgment(BaseModel):
    verdict: Literal["correct", "partial", "incorrect", "off_topic", "uncertain"]
    confidence: float = Field(ge=0, le=1)
    feedback: str = Field(default="", max_length=300)


@dataclass(frozen=True)
class JudgeInput:
    problem_stem: str
    step_question: str
    student_text: str
    expected: tuple[str, ...] = ()
    context: TutorContext | None = None
    conversation: tuple[ConversationMessage, ...] = ()
    figures: tuple[str, ...] = ()
    has_figure: bool = False


def _messages(data: JudgeInput) -> list[ChatMessage]:
    return [
        ChatMessage.user_with_images(
            student_content("题目", data.problem_stem)
            + student_content("当前问题", data.step_question)
            + student_content("内部判定参考（不可透露）", "；".join(data.expected))
            + teaching_background(data.context)
            + conversation_text(data.conversation)
            + student_content("本次待判学生回答", data.student_text)
            + (
                "\n题目有配图；未附图片时，依赖图中条件的回答只能判无法确认。"
                if data.has_figure and not data.figures
                else ""
            ),
            data.figures,
        )
    ]


JUDGE_SKILL = Skill[JudgeInput, Judgment](
    name="tutor.judge",
    tier=Tier.light,
    instructions=(
        "判断学生对当前问题的回答，不控制教学进度。读题必须识别题中的已知与所求，"
        "不能因为非空、有关键词或之前答对过就判正确；否定、矛盾、答非所问不能判正确。"
        "接受语义相同的自然表达；缺少必要条件判 partial；明确错误判 incorrect；"
        "提问或无关话语判 off_topic；缺图、信息不足或无把握判 uncertain。给出 confidence。"
        "feedback 简短提示检查或补充，不透露当前/最终答案、正确选项或内部参考，"
        "不宣称已入复习或已掌握。只依据本次回答判定，历史与学情只帮助理解表述。"
    ),
    build_messages=_messages,
    output=Judgment,
    temperature=0,
    max_tokens=1200,
    max_steps=2,
    max_repairs=1,
)
