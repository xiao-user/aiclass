"""当前请求的调用方标识：用量统计、限流、日志都按它区分。

存的是令牌的"标签"（例如 ipad-liu），不是令牌本身。在鉴权依赖里设置，异步任务创建时会带着它
（备课等后台任务因此也能算到发起请求的客户端头上）。
"""

from __future__ import annotations

from contextvars import ContextVar

client_label: ContextVar[str] = ContextVar("client_label", default="-")

# 令牌的角色：student（AUTH_TOKENS）、board（AUTH_BOARD_TOKENS，课堂大屏）、dev（开发模式不校验）
client_role: ContextVar[str] = ContextVar("client_role", default="-")

# 只存技能名；和调用方标签一样，后台任务继承创建时的上下文。
skill_name: ContextVar[str] = ContextVar("skill_name", default="-")
