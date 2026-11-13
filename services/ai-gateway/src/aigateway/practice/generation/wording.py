"""模型只写措辞（docs/tech/ai-item-generation.md 2.2）：把模板的题干改写成教材的说法。

技能 `practice.item_wording`（light 档）。改写以后由程序查"措辞忠实"（checks.check_faithful）：公式段一字不差、
公式外的数不多不少、答题位置还在；不过就用模板原句。所以改写出问题最多是退回原句，不会改变题意。
"""

from __future__ import annotations

from dataclasses import dataclass

from pydantic import BaseModel, ConfigDict, Field

from ...education.policy import LEARNING_RULES
from ...harness.models.base import ChatMessage, Tier
from ...harness.skill import Skill

WORDING_INSTRUCTIONS = """\
你是初中数学教研老师，负责把一道已经出好的练习题的题干改写得更像教材和试卷里的说法。题目和答案都已经定了，你只改说法。
规则（每一条都必须做到，程序会逐条检查，不合格就不用你的改写）：
1. 每一段 $…$ 公式原样照抄，一个字符都不能改，也不能增加或删掉公式；不要把公式里的数写到公式外面。
2. 公式外面不增加、不删掉任何数，不改任何条件，不加提示，不写答案，不解题。
3. 答题的位置（____ 或（　　））原样保留，只有一处，位置的意思不变。
4. 用初中教材的术语；句子简洁，像试卷上的题；不要加"请""同学们"之类的话。
5. 给了情境的应用题，只能用给定的情境，不换成别的。
如果原句已经很好，就原样返回。"""


class Wording(BaseModel):
    model_config = ConfigDict(extra="ignore")

    stem: str = Field(description="改写后的题干（不含选项）")


@dataclass(frozen=True)
class WordingInput:
    stem: str
    skill_name: str
    grade: str
    context: str | None = None


def _messages(data: WordingInput) -> list[ChatMessage]:
    context = f"\n情境：{data.context}" if data.context else ""
    return [
        ChatMessage.user(
            f"年级：{data.grade}\n考查的知识点：{data.skill_name}{context}\n题干：{data.stem}\n"
        )
    ]


WORDING_SKILL = Skill[WordingInput, Wording](
    name="practice.item_wording",
    tier=Tier.light,
    instructions=WORDING_INSTRUCTIONS,
    build_messages=_messages,
    output=Wording,
    policies=(LEARNING_RULES,),
    temperature=0.7,
    max_tokens=1200,
    max_repairs=1,
)
