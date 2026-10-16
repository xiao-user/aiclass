"""可替换的教学策略：决定“下一步教什么”，不决定怎么交付、怎么提交。

Agent 的回合循环（观察 → 决策 → 行动 → 提交）对所有策略相同；换策略只换这里。
- AdaptiveStrategy：AI 每轮按真实作答证据决策，失败时降级为引擎里已有的资源
- ScriptedStrategy：按脚本固定顺序教学，不调用决策模型（旧会话、teachingPolicyVersion=0）
"""

from __future__ import annotations

from typing import TYPE_CHECKING, Protocol

from ..protocol.tutor import TutorContext
from . import decide, hints, observe, wrapup
from .engine import TurnPlan, TutorEngine
from .judging import Judgment
from .script import TutorScript, unavailable_script, verify_whole_problem

if TYPE_CHECKING:
    from .agent import Turn, TutorAgent


class TeachingStrategy(Protocol):
    # 已就绪的文字立刻整段下发，不模拟逐字显示
    immediate: bool
    # 开场前要等这道题的备课做完
    awaits_lesson_on_open: bool
    # 网关丢了会话时，能否按客户端历史重放重建
    restores_from_history: bool

    def finalize_script(self, script: TutorScript, source: str) -> TutorScript:
        """新任务的脚本按来源（题库 / 现场备课 / 离线）收尾。"""
        ...

    def merge_lesson(self, engine: TutorEngine, lesson: TutorScript) -> None:
        """把备好的课接进任务。"""
        ...

    async def open(self, agent: TutorAgent, turn: Turn) -> TurnPlan: ...

    async def after_input(
        self, agent: TutorAgent, turn: Turn, judgment: Judgment | None
    ) -> TurnPlan: ...


class ScriptedStrategy:
    immediate = False
    awaits_lesson_on_open = False
    restores_from_history = True

    def finalize_script(self, script: TutorScript, source: str) -> TutorScript:
        return script

    def merge_lesson(self, engine: TutorEngine, lesson: TutorScript) -> None:
        engine.extend(lesson)

    async def open(self, agent: TutorAgent, turn: Turn) -> TurnPlan:
        return agent.engine.plan_start()

    async def after_input(
        self, agent: TutorAgent, turn: Turn, judgment: Judgment | None
    ) -> TurnPlan:
        assert turn.input is not None
        return agent.engine.plan(turn.input, judgment)


class AdaptiveStrategy:
    immediate = True
    awaits_lesson_on_open = True
    restores_from_history = False

    def finalize_script(self, script: TutorScript, source: str) -> TutorScript:
        if source == "bank":
            return verify_whole_problem(script)
        if source == "offline":
            return unavailable_script()
        return script

    def merge_lesson(self, engine: TutorEngine, lesson: TutorScript) -> None:
        engine.script = lesson if lesson.steps else unavailable_script()

    async def open(self, agent: TutorAgent, turn: Turn) -> TurnPlan:
        engine = agent.engine
        observe.entry_evidence(agent)
        engine.select_resource(observe.entry_resource(agent))
        plan = engine.selected_plan()
        if engine.script.can_solve and not engine.script.uncertain:
            plan = await decide.decide(agent, plan, turn, trigger={"type": "start"})
        return plan

    async def after_input(
        self, agent: TutorAgent, turn: Turn, judgment: Judgment | None
    ) -> TurnPlan:
        assert turn.input is not None
        observe.record_evidence(agent, turn.input, judgment)
        plan = agent.engine.plan(turn.input, judgment)
        if decide.should_decide(agent, turn.input):
            plan = await decide.decide(agent, plan, turn, trigger=turn.input.to_wire())
        elif hints.has_hint(plan):
            # 提示的解锁与记账是引擎的事，已经算好；这里只把提示的文字换成贴合这个学生的
            plan = await hints.adapt(agent, plan, turn)
        elif wrapup.has_tail(plan):
            # 刚把原题讲完：引擎备好了方法卡和变式，这里按这次真实发生的事换成贴合的收尾
            plan = await wrapup.adapt(agent, plan, turn)
        return plan


SCRIPTED = ScriptedStrategy()
ADAPTIVE = AdaptiveStrategy()


def strategy_for(context: TutorContext) -> TeachingStrategy:
    return ADAPTIVE if context.teaching_policy_version else SCRIPTED
