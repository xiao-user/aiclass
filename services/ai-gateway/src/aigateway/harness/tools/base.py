"""工具：技能可以调用的程序能力。参数结构用 Pydantic 声明，自动生成给模型看的说明。"""

from __future__ import annotations

import json
import logging
from collections.abc import Awaitable, Callable, Iterable
from dataclasses import dataclass
from typing import Any

from pydantic import BaseModel, ValidationError

from ..execution import current_execution

log = logging.getLogger(__name__)


@dataclass(frozen=True)
class Tool:
    name: str
    description: str
    args: type[BaseModel]
    handler: Callable[[Any], Awaitable[Any]]

    def spec(self) -> dict[str, Any]:
        return {
            "type": "function",
            "function": {
                "name": self.name,
                "description": self.description,
                "parameters": self.args.model_json_schema(),
            },
        }


class ToolRegistry:
    def __init__(self, tools: Iterable[Tool] = ()) -> None:
        self._tools: dict[str, Tool] = {}
        for tool in tools:
            self.register(tool)

    def register(self, tool: Tool) -> None:
        if tool.name in self._tools:
            raise ValueError(f"duplicate tool {tool.name}")
        self._tools[tool.name] = tool

    def specs(self, names: Iterable[str]) -> list[dict[str, Any]]:
        scope = current_execution()
        return [
            self._tools[name].spec() for name in names if scope is None or name in scope.agent.tools
        ]

    async def call(self, name: str, arguments: str, *, allowed: Iterable[str]) -> str:
        """执行工具，返回给模型看的 JSON 字符串。出错时也返回说明，让模型自己调整。"""
        if scope := current_execution():
            scope.tool(name)
        if name not in allowed:
            return json.dumps({"error": f"tool not allowed: {name}"}, ensure_ascii=False)
        tool = self._tools.get(name)
        if tool is None:
            return json.dumps({"error": f"unknown tool {name}"}, ensure_ascii=False)
        try:
            args = tool.args.model_validate_json(arguments or "{}")
            result = await tool.handler(args)
        except ValidationError as error:
            return json.dumps({"error": f"invalid arguments: {error.errors()}"}, ensure_ascii=False)
        except Exception as error:  # 工具出错不应中断整个技能
            log.info("tool %s failed: %s", name, error)
            return json.dumps({"error": str(error)}, ensure_ascii=False)
        if isinstance(result, BaseModel):
            return result.model_dump_json()
        return json.dumps(result, ensure_ascii=False)
