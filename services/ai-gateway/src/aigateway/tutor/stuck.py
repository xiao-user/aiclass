"""卡住了怎么办（docs/product/features/tutor.md「卡住了怎么办」）。

学生连续答错时，Agent 不再一路退到更简单的题，而是停下来问他想怎样：我再试试 / 看这道题的完整讲解 /
今天先到这里。询问就是一道普通的三选一选择题（协议没有新字段，ai-protocol.md 4.5），题目和选项由程序给，
不是模型写的。

分工：什么时候停下来问（连续答错 3 次起）、说什么，是 Agent 的判断，写在指令里；程序只守底线——
Agent 自己选的询问要有依据，连续答错到 STUCK_LIMIT 次它没停，程序替它停。
"""

from __future__ import annotations

from ..protocol.base import AwaitingKind, TutorPhase
from ..protocol.tutor import AwaitingInput, InputChoice
from .answers import AnyAnswer
from .hint_policy import HintPolicy
from .ledger import Ledger
from .script import ScriptStep

RETRY, EXPLAIN, STOP = "retry", "explain", "stop"
LABELS = {RETRY: "我再试试", EXPLAIN: "看这道题的完整讲解", STOP: "今天先到这里"}

STUCK_LIMIT = 5  # 连续答错这么多次（距上次询问又答错这么多次），程序不管 Agent 怎么决定都停下来问
MIN_WRONG = 2  # Agent 自己选的询问，至少要有这么多次连续答错（距上次询问也是）

ASK = "你想怎么办？"
BACKSTOP_MESSAGE = "连着几次都没对，这道题确实不好做，别着急，我们先停一下。"
RETRY_NOTE = (
    "学生被问到“连着答错该怎么办”，选了「我再试试」。别再退一步问更简单的题，"
    "给一个具体的帮助（讲清一个概念、或一个不同于原题的小例子），再让他试。"
)
EXPLAIN_NOTE = "好的，这道题的完整讲解放在下面。看完以后，请你把答案自己写出来："
STOP_NOTE = "好的，今天先到这里。这道题的答案和方法放在下面，过几天再回来看，会比今天顺。"
TOO_SOON = (
    "刚停下来问过他，或者他还没有连着答错：要连续答错至少 2 次、距上次询问又答错至少 2 次，"
    "才能选 check_in。这一轮换别的做法。"
)


def forced(ledger: Ledger) -> bool:
    """程序兜底：连续答错到了上限，又没有在上次询问之后给过他出口。"""
    return (
        ledger.consecutive_wrong >= STUCK_LIMIT
        and ledger.wrong_attempts - ledger.wrong_at_check_in >= STUCK_LIMIT
    )


def allowed(ledger: Ledger) -> bool:
    """Agent 自己选的询问有没有依据。"""
    return (
        ledger.consecutive_wrong >= MIN_WRONG
        and ledger.wrong_attempts - ledger.wrong_at_check_in >= MIN_WRONG
    )


def can_explain(ledger: Ledger, policy: HintPolicy, final_id: str) -> bool:
    """完整讲解（第 4 级提示）能不能进选项：连续答错数要达到家长设的“先试几次”，看过就不再给。"""
    shown = ledger.record(final_id).hint_level >= HintPolicy.MAX_LEVEL
    return not shown and ledger.consecutive_wrong >= policy.attempts_required_for_full_solution


def checkin_step(phase: TutorPhase, *, explain: bool) -> ScriptStep:
    """摆出来的询问。阶段沿用现在这一问的（进度条不跳）；它不在课里，不算检查点，也没有答案。"""
    keys = [RETRY, *([EXPLAIN] if explain else []), STOP]
    choices = [InputChoice(key=key, text=LABELS[key]) for key in keys]
    return ScriptStep(
        id="checkin",
        phase=phase,
        ask=[{"type": "question", "markdown": ASK}],
        awaiting=AwaitingInput(kind=AwaitingKind.choice, choices=choices),
        accept=AnyAnswer(),
    )
