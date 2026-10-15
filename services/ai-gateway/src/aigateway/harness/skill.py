"""技能：一个 AI 能力的完整声明（docs/tech/ai-gateway.md 4.3）。

业务代码不直接调用模型，只声明技能，交给 Harness 运行：
- instructions：系统指令（模型的角色与边界）
- build_messages：把业务输入组织成对话消息
- output：结构化输出的 Pydantic 模型（None 表示输出内容块流）
- tools：可以调用的工具名
- guards：输出要经过的策略（内容块流）
"""

from __future__ import annotations

from collections.abc import Callable
from dataclasses import dataclass

from pydantic import BaseModel

from .guards import OutputGuard
from .models.base import ChatMessage, Tier


@dataclass(frozen=True)
class Skill[In, Out: BaseModel]:
    name: str
    tier: Tier
    instructions: str
    build_messages: Callable[[In], list[ChatMessage]]
    output: type[Out] | None = None
    tools: tuple[str, ...] = ()
    guards: tuple[OutputGuard, ...] = ()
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

    policies: tuple[str, ...] = ()

    def system_prompt(self) -> str:
        return "\n\n".join((self.instructions.strip(), *self.policies))
