"""开放式判题：只有确认正确才允许状态机推进。"""

from dataclasses import dataclass
from typing import Literal

from pydantic import BaseModel, Field

from ..education.policy import LEARNING_RULES, student_content
from ..harness.models.base import ChatMessage, Tier
from ..harness.skill import Skill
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
    focus_id: str = ""
    objective: str = ""


def _messages(data: JudgeInput) -> list[ChatMessage]:
    return [
        ChatMessage.user_with_images(
            f"当前任务标识：{data.focus_id}。目标：{data.objective}。只回答此任务，不回到旧题。\n"
            + student_content("当前题目", data.problem_stem)
            + student_content("当前问题", data.step_question)
            + student_content("内部判定参考（不可透露）", "；".join(data.expected))
            + teaching_background(
                TutorContext.model_validate(data.context.to_wire()) if data.context else None
            )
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
    policies=(LEARNING_RULES,),
    name="tutor.judge",
    tier=Tier.light,
    instructions=(
        "判断学生对当前问题的回答，不控制教学进度。仅当当前问题要求读题时检查已知与所求；其他问题按其实际要求判定，"
        "不能因为非空、有关键词或之前答对过就判正确；否定、矛盾、答非所问不能判正确。"
        "数值或选项问题也接受含解释的自然表达，但必须核对全部算式与结论，不能只看末尾数字。"
        "接受语义相同的自然表达；缺少必要条件判 partial；明确错误判 incorrect；"
        "提问或无关话语判 off_topic；缺图、信息不足或无把握判 uncertain。给出 confidence。"
        "学生没有回答当前这一问、而是直接说出整道题的结论或最终答案时，也判 off_topic："
        "这是跳步，不是捣乱，不要在这里判那个结论的对错（交最终答案由答题模块核对）。"
        "feedback 简短提示检查或补充，不透露当前/最终答案、正确选项或内部参考，"
        "不宣称已入复习或已掌握；它只说这句话和当前问题的关系（还缺什么、哪里要检查），"
        "不安排接下来做什么、不让学生回到别的问题——下一步怎么教由教学 Agent 决定。"
        "判 off_topic 时 feedback 只写一句“这句话还没有回答当前这一问”，可以点出当前问的是什么，"
        "不要写“先别急着……”“请先算……”这类安排。"
        "只依据本次回答判定，历史与学情只帮助理解表述。"
    ),
    build_messages=_messages,
    output=Judgment,
    temperature=0,
    max_tokens=1200,
    max_steps=2,
    max_repairs=1,
)
