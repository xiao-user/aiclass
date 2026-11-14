"""AI 精准学第一版：细则掌握度（Elo）、证据怎么记、什么时候停（docs/tech/adaptive-practice.md 第 12 节）。

纯函数，没有状态。客户端 `apps/pad/lib/features/learning/domain/elo_model.dart` 有同样的一份；
两边的常数和数值用例在 tests/practice/mastery_contract.json 的 `elo` 一节（make_mastery_contract.py 用这里的函数生成），
改一边就改另一边、重新生成那个文件。

参数和阶段 3 实验里的 EloModel 一样（docs/tech/adaptive-practice/scripts/kt_lib.py）：
- 预计答对率 p = g + (1 − g)·σ(θ̄ − b)，θ̄ 是这道题各细则 θ 的平均，选择题 g = 0.25
- 学生：θ ← θ + K(n)·w·(y − p)，K(n) = 1 / (1 + 0.05n)，n 加 w
- 题目（只在网关）：b ← b − K′(m)·(y − p)，K′(m) = 0.8 / (1 + 0.05m)
"""

from __future__ import annotations

import math
from collections.abc import Sequence
from dataclasses import dataclass

STUDENT_A = 1.0
STUDENT_C = 0.05
ITEM_A = 0.8
ITEM_C = 0.05
GUESS_CHOICE = 0.25
THETA_LIMIT = 6.0

# 3 秒内交的：做对只算半份证据（接近蒙的）；做错照样算错（阶段 3：太快答错是很强的"不会 / 没认真做"信号）
FAST_MS = 3000
FAST_CORRECT_WEIGHT = 0.5

# 有把握：中等难度（b = 0）的填空题预计答对 ≥ 0.8，并且有够分量的证据
MASTERY_THETA = math.log(4)
MIN_OBSERVATIONS = 5
STREAK = 3
HEAVY_CORRECT = 2
RECENT_LIMIT = 12

# 空转：最近 3 天在这个细则上观测 ≥ 10 次还没有把握；窗口外的不算，过几天再练就又能开逐题模式
SPIN_OBSERVATIONS = 10
SPIN_WINDOW_DAYS = 3.0

# 选题的合格区间和目标（仿真验证过的那一版，results.md 第 4 节）
BAND = (0.45, 0.9)
TARGET = 0.7

# 年级先验：和现行模型同一个函数（mastery_contract.json 的 prior）
PRIOR_LOWER = 0.8
PRIOR_SAME = -0.4
PRIOR_HIGHER = -1.6


@dataclass(frozen=True)
class Observation:
    """细则上的一次观测：做没做对，是不是"够分量"的题（填空 / 解答或难度 ≥ 2），距今几天。"""

    correct: bool
    heavy: bool
    days: float = 0.0


def sigmoid(x: float) -> float:
    return 1 / (1 + math.exp(-x))


def _clamp(value: float) -> float:
    return max(-THETA_LIMIT, min(THETA_LIMIT, value))


def guess(problem_type: str) -> float:
    return GUESS_CHOICE if problem_type == "choice" else 0.0


def predict(theta: float, b: float, problem_type: str) -> float:
    """预计答对率。θ 是这道题各细则能力值的平均。"""
    g = guess(problem_type)
    return g + (1 - g) * sigmoid(theta - b)


def student_k(n: float) -> float:
    return STUDENT_A / (1 + STUDENT_C * n)


def item_k(m: float) -> float:
    return ITEM_A / (1 + ITEM_C * m)


def prior(student_rank: int, point_rank: int) -> float:
    """没练过的细则从这里起步：比学生低的年级 0.8、同年级 −0.4、高年级 −1.6（年级序号 0～2）。"""
    if point_rank < student_rank:
        return PRIOR_LOWER
    return PRIOR_SAME if point_rank == student_rank else PRIOR_HIGHER


def observe(outcome: str, *, fast: bool = False) -> tuple[float, float] | None:
    """一次作答怎么记：(y, w)；None 是不更新。

    outcome：`independent` 独立做对、`helped` 用了提示再做对、`wrong` 答错、`tutored` AI 带着做完、`skipped` 跳过。
    用了提示再做对按没做对算（问题 4）；AI 带着做完、跳过都不是这个学生自己的表现。
    """
    if outcome == "independent":
        return 1.0, FAST_CORRECT_WEIGHT if fast else 1.0
    if outcome in ("helped", "wrong"):
        return 0.0, 1.0
    return None


def update_student(
    theta: float, n: float, y: float, p: float, w: float = 1.0
) -> tuple[float, float]:
    return _clamp(theta + student_k(n) * w * (y - p)), n + w


def update_item(b: float, m: float, y: float, p: float) -> tuple[float, float]:
    return _clamp(b - item_k(m) * (y - p)), m + 1


def is_heavy(problem_type: str, difficulty: int) -> bool:
    """够分量的题：填空、解答题，或者难度 ≥ 2 的选择题（光做对容易的选择题不能算掌握）。"""
    return problem_type != "choice" or difficulty >= 2


def mastered(theta: float, recent: Sequence[Observation]) -> bool:
    """有把握：θ ≥ ln 4，并且最近的观测里至少 5 次、最近 3 次都对、至少 2 次够分量的做对。"""
    window = list(recent)[-RECENT_LIMIT:]
    return (
        theta >= MASTERY_THETA
        and len(window) >= MIN_OBSERVATIONS
        and all(o.correct for o in window[-STREAK:])
        and sum(1 for o in window if o.correct and o.heavy) >= HEAVY_CORRECT
    )


def spinning(theta: float, recent: Sequence[Observation]) -> bool:
    """空转：最近 3 天在这个细则上观测了 10 次以上还没有把握。"""
    window = [o for o in list(recent)[-RECENT_LIMIT:] if o.days <= SPIN_WINDOW_DAYS]
    return len(window) >= SPIN_OBSERVATIONS and not mastered(theta, recent)
