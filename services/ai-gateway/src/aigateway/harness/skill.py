"""技能：一个 AI 能力的完整声明（docs/tech/learning-agent-runtime.md 第 4 节）。

业务代码不直接调用模型，只声明技能，交给 Harness 运行：
- instructions：系统指令（模型的角色与边界）；policies：显式声明的业务政策，接在指令后面
- build_messages：把业务输入组织成对话消息
- output：结构化输出的 Pydantic 模型。它的 JSON Schema（连同字段说明）进系统指令，字段顺序就是模型写的顺序
- tools：可以调用的工具名
"""

from __future__ import annotations

from collections.abc import Callable
from dataclasses import dataclass

from pydantic import BaseModel

from .models.base import ChatMessage, Tier


@dataclass(frozen=True)
class Skill[In, Out: BaseModel]:
    name: str
    tier: Tier
    instructions: str
    build_messages: Callable[[In], list[ChatMessage]]
    output: type[Out]
    tools: tuple[str, ...] = ()
    policies: tuple[str, ...] = ()
    temperature: float = 0.3
    max_tokens: int = 1500
    # 模型 ↔ 工具最多来回几轮（含最后一次作答）。最后一轮不再提供工具，模型必须直接作答
    max_steps: int = 4
    # 输出不合格时，最多带着错误让模型改几次（每次多等 15～25 秒，所以默认只改一次）
    max_repairs: int = 1
    # None 继承档位配置；仅本次调用覆盖首字等待，不修改路由的全局配置。
    first_chunk_timeout_s: float | None = None
    # 仅支持该参数的服务商使用；None 沿用模型档位配置。
    reasoning_effort: str | None = None

    def system_prompt(self) -> str:
        return "\n\n".join((self.instructions.strip(), *self.policies))
