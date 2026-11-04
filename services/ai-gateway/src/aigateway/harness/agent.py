"""Agent 契约与 AgentRunner：一次运行的重放、回滚、取消、期限和提交前核验。

Agent 自己决定做什么（调用哪些技能、说什么）；Runner 只保证交付：
- 同一个输入事件已经提交过：直接重放当时的对外事件，不再执行
- 停止、出错、超期、核验不通过：回滚到运行前（或最近的 Reserve），什么都不提交
- 提交：检查点、可重放的事件、任务状态同一个事务
这里不认识题目、教学阶段或界面协议（docs/tech/learning-agent-runtime.md 第 4 节）。
"""

from __future__ import annotations

import asyncio
import time
from collections.abc import AsyncIterator
from contextlib import aclosing
from copy import deepcopy
from dataclasses import dataclass, field
from typing import Literal, Protocol

from .execution import DeadlineExceeded, ExecutionScope, execution_scope
from .progress import RunActivity, observe_progress
from .tasks import TaskStore

# ---------------------------------------------------------------- 定义


@dataclass(frozen=True)
class BudgetLimits:
    """按任务累计（跨回合、重试、重启）。输出 token 按每次调用的上限预留，不是精确计费。"""

    model_calls: int = 128
    tool_calls: int = 256
    output_tokens: int = 262144

    def __post_init__(self):
        if min(self.model_calls, self.tool_calls, self.output_tokens) < 0:
            raise ValueError("invalid runtime budget")


@dataclass(frozen=True)
class AgentDefinition:
    id: str
    version: str
    # 能用的技能（Harness 在调用时检查）
    skills: tuple[str, ...] = ()
    budget: BudgetLimits = field(default_factory=BudgetLimits)
    # 一次运行（处理一个输入）最长多久
    run_seconds: float = 180

    def __post_init__(self):
        if self.run_seconds <= 0:
            raise ValueError("invalid run deadline")


@dataclass(frozen=True)
class RunContext:
    """一次运行：谁的哪个任务、哪个输入事件；`cancelled` 供 Agent 在步骤之间查看。
    （Runner 停止时会直接打断 Agent 正在等的调用，这里只是协作式的捷径。）"""

    owner: str
    task_id: str
    event_id: str
    payload: dict
    stop: asyncio.Event

    @property
    def cancelled(self) -> bool:
        return self.stop.is_set()


# ---------------------------------------------------------------- Agent 产出的信号


@dataclass(frozen=True)
class Emit:
    """一个对外事件。`durable` 的会进入重放记录（中间的增量不进）。"""

    payload: dict
    durable: bool = False


@dataclass(frozen=True)
class Reserve:
    """新的回滚点：只保留不可撤回的执行事实（用过的编号、准备交付的副作用）。

    领域负责构造它；不得夹带尚未提交的决策、判分等可回滚状态。
    """

    checkpoint: dict


@dataclass(frozen=True)
class Finish:
    """这一轮的结果、要提交的检查点、任务是否结束。"""

    result: dict
    checkpoint: dict
    completed: bool = False


Signal = Emit | Reserve | Finish


@dataclass(frozen=True)
class RuntimeEvent:
    kind: Literal["output", "activity", "waiting", "completed"]
    payload: dict

    def record(self) -> dict:
        return {"runtimeEvent": self.kind, "payload": deepcopy(self.payload)}

    @classmethod
    def replay(cls, record: dict) -> RuntimeEvent:
        return cls(record["runtimeEvent"], record["payload"])


class ResultRejected(Exception):
    pass


class Agent(Protocol):
    definition: AgentDefinition

    def snapshot(self) -> dict: ...
    def restore(self, checkpoint: dict) -> None: ...
    def execute(self, run: RunContext) -> AsyncIterator[Signal]: ...
    def verify(self, result: dict, checkpoint: dict, completed: bool) -> bool:
        """提交前核对结果和检查点是否一致（领域规则）；不一致这一轮不提交。

        领域也可实现 verify_transition(before, result, after, completed)；Runner 优先采用它。
        """
        ...


# ---------------------------------------------------------------- Runner


class AgentRunner:
    def __init__(self, tasks: TaskStore) -> None:
        self.tasks = tasks

    async def run(
        self,
        agent: Agent,
        *,
        owner: str,
        task_id: str,
        event_id: str,
        payload: dict,
        stop: asyncio.Event,
    ) -> AsyncIterator[RuntimeEvent]:
        if stop.is_set():
            return
        definition = agent.definition
        checkpoint = self.tasks.load(owner, task_id, definition)
        if checkpoint is None:
            raise ValueError("task does not exist")
        started = self.tasks.begin(owner, task_id, event_id, payload)
        if isinstance(started, list):
            for item in started:
                yield RuntimeEvent.replay(item)
            return
        run = started
        rollback = deepcopy(checkpoint)
        scope = ExecutionScope(
            definition, self.tasks, run, time.monotonic() + definition.run_seconds
        )
        context = RunContext(owner, task_id, event_id, deepcopy(payload), stop)
        records: list[dict] = []
        committed = False
        try:
            agent.restore(deepcopy(checkpoint))
            async with aclosing(self._drive(agent, context, scope)) as signals:
                async for signal in signals:
                    if isinstance(signal, RuntimeEvent):
                        yield signal
                    elif isinstance(signal, Reserve):
                        self.tasks.reserve(run, signal.checkpoint)
                        rollback = deepcopy(signal.checkpoint)
                    elif isinstance(signal, Emit):
                        event = RuntimeEvent("output", deepcopy(signal.payload))
                        if signal.durable:
                            records.append(event.record())
                        yield event
                    elif isinstance(signal, Finish):
                        # 可选领域转移核验；起点不随 Reserve 推进，旧 Agent 继续沿用 verify。
                        verify_transition = getattr(agent, "verify_transition", None)
                        valid = (
                            verify_transition(
                                deepcopy(checkpoint),
                                signal.result,
                                signal.checkpoint,
                                signal.completed,
                            )
                            if verify_transition is not None
                            else agent.verify(signal.result, signal.checkpoint, signal.completed)
                        )
                        if not valid:
                            raise ResultRejected("domain result verification failed")
                        event = RuntimeEvent(
                            "completed" if signal.completed else "waiting", deepcopy(signal.result)
                        )
                        self.tasks.commit(
                            run,
                            signal.checkpoint,
                            [*records, event.record()],
                            completed=signal.completed,
                        )
                        committed = True
                        yield event
                        return
        finally:
            if not committed:
                try:
                    agent.restore(rollback)
                finally:
                    self.tasks.interrupt(run)

    async def _drive(
        self, agent: Agent, context: RunContext, scope: ExecutionScope
    ) -> AsyncIterator[Signal | RuntimeEvent]:
        """在单独的任务里跑 Agent，把它的信号和技能调用产生的运行活动合成一条流。

        Agent 每产出一个信号就停下，等消费方拿走才继续（业务状态不会跑在消费方前面）；
        停止或超期时直接取消 Agent 正在等的调用。"""
        queue: asyncio.Queue = asyncio.Queue()
        loop = asyncio.get_running_loop()

        def progress(activity: RunActivity) -> None:
            queue.put_nowait((RuntimeEvent("activity", activity.model_dump(mode="json")), None))

        async def pump() -> None:
            try:
                with execution_scope(scope), observe_progress(progress):
                    async with aclosing(agent.execute(context)) as program:
                        async for signal in program:
                            scope.check()
                            consumed = loop.create_future()
                            await queue.put((signal, consumed))
                            await consumed
            except Exception as error:
                await queue.put((error, None))
            finally:
                await queue.put((None, None))

        worker = asyncio.create_task(pump())
        stopped = asyncio.create_task(context.stop.wait())
        timer = asyncio.create_task(asyncio.sleep(max(0.0, scope.deadline - time.monotonic())))
        pending: asyncio.Task | None = None
        try:
            while True:
                pending = asyncio.create_task(queue.get())
                done, _ = await asyncio.wait(
                    (pending, stopped, timer), return_when=asyncio.FIRST_COMPLETED
                )
                if stopped in done:
                    return
                if timer in done:
                    scope.reject(DeadlineExceeded("run deadline exceeded"))
                signal, consumed = pending.result()
                if signal is None:
                    return
                if isinstance(signal, Exception):
                    raise signal
                yield signal
                if consumed is not None and not consumed.done():
                    consumed.set_result(None)
        finally:
            tasks = [t for t in (worker, stopped, timer, pending) if t is not None]
            for item in tasks:
                if not item.done():
                    item.cancel()
            await asyncio.gather(*tasks, return_exceptions=True)
