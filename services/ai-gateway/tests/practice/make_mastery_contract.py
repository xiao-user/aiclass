"""重新生成 mastery_contract.json 的 `elo` 一节（AI 精准学第一版，docs/tech/adaptive-practice.md 12.2）。

用法（在 services/ai-gateway 下）：uv run python -m tests.practice.make_mastery_contract
别的几节（successProbability、prior）原样保留。改了 practice/elo.py 的常数或函数就重新生成；
客户端 apps/pad/test/features/learning/elo_model_test.dart 读同一份文件，test_mastery_contract.py 检查它没过期。
"""

from __future__ import annotations

import json
from pathlib import Path

from aigateway.practice import elo

PATH = Path(__file__).parent / "mastery_contract.json"


def _r(value: float) -> float:
    return round(value, 9)


def _obs(*rows: tuple[bool, bool, float]) -> list[dict]:
    return [{"correct": c, "heavy": h, "days": d} for c, h, d in rows]


def _replay(start: dict[str, float], records: list[dict]) -> dict[str, dict]:
    """客户端按作答记录重放细则学情的参照实现：每条记录先用各细则 θ 的平均算预计答对率，再把每个细则各更新一次。"""
    theta = dict(start)
    n = dict.fromkeys(start, 0.0)
    recent: dict[str, list[dict]] = {s: [] for s in start}
    for record in records:
        seen = elo.observe(record["outcome"], fast=record["fast"])
        if seen is None:
            continue
        y, w = seen
        skills = record["skills"]
        p = elo.predict(sum(theta[s] for s in skills) / len(skills), record["b"], record["type"])
        for s in skills:
            theta[s], n[s] = elo.update_student(theta[s], n[s], y, p, w)
            recent[s].append(
                {
                    "correct": y == 1.0,
                    "heavy": elo.is_heavy(record["type"], record["difficulty"]),
                    "days": record["days"],
                }
            )
    return {
        s: {"theta": _r(theta[s]), "n": _r(n[s]), "recent": recent[s][-elo.RECENT_LIMIT :]}
        for s in start
    }


def build() -> dict:
    predict = [
        {"theta": t, "b": b, "type": kind, "expected": _r(elo.predict(t, b, kind))}
        for t in (-2.0, -0.4, 0.0, 0.8, 1.5)
        for b in (-0.8, 0.0, 0.8, 1.234)
        for kind in ("choice", "fill", "solve")
    ]
    observe = []
    for outcome in ("independent", "helped", "wrong", "tutored", "skipped"):
        for fast in (False, True):
            seen = elo.observe(outcome, fast=fast)
            observe.append(
                {"outcome": outcome, "fast": fast, "expected": list(seen) if seen else None}
            )
    update = [
        {
            "theta": theta,
            "n": n,
            "y": y,
            "p": p,
            "w": w,
            "expected": [_r(v) for v in elo.update_student(theta, n, y, p, w)],
        }
        for theta, n, y, p, w in (
            (-0.4, 0.0, 1.0, 0.4, 1.0),
            (0.5, 3.0, 0.0, 0.7, 1.0),
            (1.2, 10.0, 1.0, 0.9, 0.5),
            (5.9, 100.0, 1.0, 0.01, 1.0),
            (-5.9, 0.0, 0.0, 0.99, 1.0),
        )
    ]
    records = [
        {"skills": ["a"], "type": "fill", "difficulty": 2, "b": 0.0, "outcome": "independent", "fast": False, "days": 4.0},
        {"skills": ["a", "b"], "type": "choice", "difficulty": 1, "b": -0.8, "outcome": "wrong", "fast": False, "days": 3.5},
        {"skills": ["a"], "type": "solve", "difficulty": 3, "b": 0.93, "outcome": "helped", "fast": False, "days": 2.0},
        {"skills": ["b"], "type": "fill", "difficulty": 1, "b": -0.8, "outcome": "independent", "fast": True, "days": 1.0},
        {"skills": ["a"], "type": "choice", "difficulty": 2, "b": 0.1, "outcome": "tutored", "fast": False, "days": 1.0},
        {"skills": ["a", "b"], "type": "fill", "difficulty": 2, "b": 0.25, "outcome": "independent", "fast": False, "days": 0.0},
        {"skills": ["a"], "type": "fill", "difficulty": 2, "b": -0.31, "outcome": "skipped", "fast": False, "days": 0.0},
    ]  # fmt: skip
    start = {"a": -0.4, "b": 0.8}
    heavy = (True, True, 0.0)
    light = (True, False, 0.0)
    mastered = [
        {"theta": 1.4, "recent": _obs(heavy, heavy, light, light, light), "expected": True},
        {"theta": 1.38, "recent": _obs(heavy, heavy, light, light, light), "expected": False},
        {"theta": 2.0, "recent": _obs(heavy, heavy, light, light), "expected": False},
        {"theta": 2.0, "recent": _obs(heavy, heavy, light, light, (False, True, 0.0)), "expected": False},
        {"theta": 2.0, "recent": _obs(heavy, light, light, light, light), "expected": False},
        {"theta": 2.0, "recent": _obs(heavy, heavy, *[(False, True, 0.0)] * 7, light, light, light), "expected": True},
        {"theta": 2.0, "recent": _obs(heavy, heavy, *[(False, True, 0.0)] * 8, light, light, light), "expected": False},
    ]  # fmt: skip
    wrong_today = (False, True, 0.5)
    spinning = [
        {"theta": 0.0, "recent": _obs(*[wrong_today] * 10), "expected": True},
        {"theta": 0.0, "recent": _obs(*[wrong_today] * 9), "expected": False},
        {"theta": 0.0, "recent": _obs((False, True, 3.5), (False, True, 4.0), *[wrong_today] * 9), "expected": False},
        {"theta": 0.0, "recent": _obs(*[(False, True, 3.0)] * 10), "expected": True},
        {"theta": 2.0, "recent": _obs(*[wrong_today] * 6, *[(True, True, 0.5)] * 5), "expected": False},
        {"theta": 1.0, "recent": _obs(*[wrong_today] * 6, *[(True, True, 0.5)] * 5), "expected": True},
    ]  # fmt: skip
    return {
        "说明": "AI 精准学第一版的细则掌握度（Elo，docs/tech/adaptive-practice.md 12.2）：网关 practice/elo.py 和客户端 elo_model.dart 共用。由 tests/practice/make_mastery_contract.py 生成",
        "constants": {
            "guessChoice": elo.GUESS_CHOICE,
            "studentA": elo.STUDENT_A,
            "studentC": elo.STUDENT_C,
            "itemA": elo.ITEM_A,
            "itemC": elo.ITEM_C,
            "thetaLimit": elo.THETA_LIMIT,
            "fastMs": elo.FAST_MS,
            "fastCorrectWeight": elo.FAST_CORRECT_WEIGHT,
            "masteryTheta": _r(elo.MASTERY_THETA),
            "minObservations": elo.MIN_OBSERVATIONS,
            "streak": elo.STREAK,
            "heavyCorrect": elo.HEAVY_CORRECT,
            "recentLimit": elo.RECENT_LIMIT,
            "spinObservations": elo.SPIN_OBSERVATIONS,
            "spinWindowDays": elo.SPIN_WINDOW_DAYS,
            "band": list(elo.BAND),
            "target": elo.TARGET,
        },
        "predict": predict,
        "observe": observe,
        "updateStudent": update,
        "replay": {"start": start, "records": records, "expected": _replay(start, records)},
        "mastered": mastered,
        "spinning": spinning,
    }


def main() -> None:
    contract = json.loads(PATH.read_text("utf-8"))
    contract["elo"] = build()
    PATH.write_text(json.dumps(contract, ensure_ascii=False, indent=2) + "\n", "utf-8")
    print(f"wrote {PATH}")


if __name__ == "__main__":
    main()
