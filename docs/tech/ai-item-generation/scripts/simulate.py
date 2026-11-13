"""A. 缺口表第二部分：模拟学生连续练，用网关的 policy.py 原样推题，看从第几组开始缺、缺在哪一格。

学生：每一章一个"真实能力" θ*（不随练习变 / 每做一题涨一点，两种都跑）；
答对概率 = success_probability(θ*, 难度, 题型)（和推题用同一个公式，难度用题库的标注）；
客户端的学情估计 θ 按 mastery_model.dart 的 apply 更新（没有提示、没有遗忘：几天之内连续练）；
seen = 最近 500 条作答的题号（客户端 recentProblemIds）。

一组里一道题"偏离目标难度" = 它的难度档不是离 b* = θ − 0.85 最近的那一档（推题在那一档没有没做过的题，只好拿相邻的）。
"""

from __future__ import annotations

import json
import math
import random
import sys
import zlib
from collections import Counter, defaultdict

from bank_load import load, skills

from aigateway.practice.policy import DIFFICULTY_B, TARGET_LOGIT, success_probability
from aigateway.protocol.base import Grade
from aigateway.protocol.practice import MasteryItem, RecommendRequest

OUT = sys.argv[1]
service, points, tags = load()
items = {i.id: i for i in service._items}  # noqa: SLF001
skill_rows = skills()
skill_kp = {s["id"]: s["kp"] for s in skill_rows}
kp_grade = {p.id: p.grade for p in points}
GRADES = {"grade7": 0, "grade8": 1, "grade9": 2}

LEVELS = {"weak": -1.0, "mid": 0.3, "strong": 1.5}


def ideal(theta: float, offset: float = 0.0) -> int:
    t = theta - TARGET_LOGIT + offset
    return min((1, 2, 3), key=lambda d: abs(DIFFICULTY_B[d] - t))


def prior(student_grade: str, kp: str) -> float:
    a, b = GRADES[kp_grade[kp]], GRADES[student_grade]
    return 0.8 if a < b else -0.4 if a == b else -1.6


def weights(kps):
    if len(kps) == 1:
        return {kps[0]: 1.0}
    rest = 0.4 / (len(kps) - 1)
    return {k: (0.6 if i == 0 else rest) for i, k in enumerate(kps)}


class Sim:
    def __init__(self, grade: str, true_theta: dict[str, float], learn: float, seed: int):
        self.grade = grade
        self.true = dict(true_theta)
        self.learn = learn
        self.mastery: dict[str, tuple[float, float]] = {}
        self.records: list[str] = []
        self.rng = random.Random(seed)

    def est(self, kp: str) -> float:
        return self.mastery[kp][0] if kp in self.mastery else prior(self.grade, kp)

    def seen(self) -> list[str]:
        # 客户端：最近 500 条作答记录里的题号（去重）
        return list(dict.fromkeys(reversed(self.records[-500:])))

    def ask(self, kinds, *, kp=None, skill=None, size=None, seed=0):
        req = RecommendRequest(
            grade=Grade(self.grade),
            mastery=[MasteryItem(kp=k, theta=t, n=n) for k, (t, n) in self.mastery.items()],
            seen=self.seen()[:500],
            kinds=list(kinds),
            kp=kp,
            skill=skill,
            size=size,
            seed=seed,
        )
        return service.recommend(req)

    def answer(self, problem) -> bool:
        it = items[problem.id]
        focus = problem.focus_kp
        p = success_probability(self.true.get(focus, 0.0), it.difficulty, it.type)
        right = self.rng.random() < p
        for kp, w in weights([k for k in it.kps]).items():
            theta, n = self.mastery.get(kp, (prior(self.grade, kp), 0.0))
            expected = success_probability(theta, it.difficulty, it.type)
            step = min(max(0.9 / math.sqrt(1 + n), 0.15), 0.9)
            theta = max(-4.0, min(4.0, theta + step * w * ((1.0 if right else 0.0) - expected)))
            self.mastery[kp] = (theta, n + w)
        self.true[focus] = min(3.0, self.true.get(focus, 0.0) + self.learn)
        self.records.append(problem.id)
        return right


# ------------------------------------------------------------------ 场景 1：连续「练这个细则」

def skill_repeat(learn: float, max_sets: int = 12):
    out = {}
    for s in skill_rows:
        sid, kp = s["id"], s["kp"]
        grade = kp_grade[kp]
        for level, base in LEVELS.items():
            sim = Sim(grade, {kp: base}, learn, seed=zlib.crc32(f"{sid}|{level}".encode()))
            rows = []
            for k in range(1, max_sets + 1):
                theta = sim.est(kp)
                want = ideal(theta)
                sets = sim.ask(["chapter"], kp=kp, skill=sid)
                if not sets:
                    rows.append({"set": k, "empty": True})
                    break
                ps = sets[0]
                info = Counter()
                for p in ps.problems:
                    it = items[p.id]
                    tier = "core" if it.core == sid else "uses" if sid in it.uses else "chapter"
                    info[tier] += 1
                    if tier == "core" and it.difficulty == want:
                        info["core_on"] += 1
                    if tier != "chapter" and it.difficulty != want:
                        info["matched_off"] += 1
                    if it.difficulty != want:
                        info["off"] += 1
                    if it.type != "choice":
                        info["nonchoice"] += 1
                rows.append(
                    {
                        "set": k,
                        "size": len(ps.problems),
                        "skill": ps.skill is not None,
                        "want": want,
                        "theta": round(theta, 2),
                        "pred": ps.predicted_success,
                        **info,
                    }
                )
                for p in ps.problems:
                    sim.answer(p)
            out[(sid, level)] = rows
    return out


def first(rows, cond):
    for r in rows:
        if cond(r):
            return r["set"]
    return None


def summarize_skill(res, label):
    print(f"\n==== 场景 1 连续练同一细则（{label}）====")
    summary = {}
    for level in LEVELS:
        stats = Counter()
        hist_core = Counter()
        hist_matched = Counter()
        hist_cell = Counter()
        cell_want = Counter()
        for s in skill_rows:
            rows = res[(s["id"], level)]
            fc = first(rows, lambda r: r.get("empty") or r.get("core", 0) < 6)
            fm = first(rows, lambda r: r.get("empty") or r.get("core", 0) + r.get("uses", 0) < 6)
            fn = first(rows, lambda r: r.get("empty") or not r.get("skill"))
            fcell = first(rows, lambda r: r.get("empty") or r.get("core_on", 0) < 6)
            hist_core[fc or 99] += 1
            hist_matched[fm or 99] += 1
            hist_cell[fcell or 99] += 1
            r0 = next((r for r in rows if r["set"] == fcell), None)
            if r0 and not r0.get("empty"):
                cell_want[r0["want"]] += 1
            stats["no_skill_set1"] += fn == 1
        summary[level] = {
            "主考题凑不满一组(6)的组号分布": dict(sorted(hist_core.items())),
            "主考+用到凑不满的组号分布": dict(sorted(hist_matched.items())),
            "目标难度格的主考题凑不满的组号分布": dict(sorted(hist_cell.items())),
            "第一次凑不满时缺的难度档": dict(cell_want),
            "第1组就没有一道标着它的题": stats["no_skill_set1"],
        }
        print(level, json.dumps(summary[level], ensure_ascii=False))
    return summary


# ------------------------------------------------------------------ 场景 2：连续「练这一章」

def chapter_repeat(learn: float, max_sets: int = 80):
    out = {}
    for p in points:
        kp = p.id
        for level, base in LEVELS.items():
            sim = Sim(p.grade, {kp: base}, learn, seed=zlib.crc32(f"{kp}|{level}".encode()))
            rows = []
            for k in range(1, max_sets + 1):
                theta = sim.est(kp)
                want = ideal(theta)
                sets = sim.ask(["chapter"], kp=kp)
                if not sets:
                    rows.append({"set": k, "empty": True})
                    break
                ps = sets[0]
                off = sum(1 for q in ps.problems if items[q.id].difficulty != want)
                far = sum(1 for q in ps.problems if abs(items[q.id].difficulty - want) >= 2)
                nonchoice = sum(1 for q in ps.problems if items[q.id].type != "choice")
                rows.append(
                    {
                        "set": k,
                        "size": len(ps.problems),
                        "want": want,
                        "off": off,
                        "far": far,
                        "nonchoice": nonchoice,
                        "pred": ps.predicted_success,
                    }
                )
                for q in ps.problems:
                    sim.answer(q)
            out[(kp, level)] = rows
    return out


def summarize_chapter(res, label):
    print(f"\n==== 场景 2 连续练同一章（{label}）====")
    summary = {}
    for level in LEVELS:
        per = {}
        for p in points:
            rows = res[(p.id, level)]
            per[p.id] = {
                "首次偏离目标难度": first(rows, lambda r: r.get("empty") or r["off"] > 0),
                "首次偏离两档": first(rows, lambda r: r.get("empty") or r["far"] > 0),
                "首次没有非选择题": first(rows, lambda r: r.get("empty") or r["nonchoice"] == 0),
                "首次不满6题": first(rows, lambda r: r.get("empty") or r["size"] < 6),
                "当时缺的难度档": next(
                    (r["want"] for r in rows if not r.get("empty") and r["off"] > 0), None
                ),
                "组数": len([r for r in rows if not r.get("empty")]),
            }
        summary[level] = per
        firsts = sorted(v["首次偏离目标难度"] or 99 for v in per.values())
        print(level, "首次偏离目标难度的组号（31章）", firsts)
        print(level, "缺的档", Counter(v["当时缺的难度档"] for v in per.values()))
        print(level, "首次没有非选择题", sorted(v["首次没有非选择题"] or 99 for v in per.values()))
    return summary


# ------------------------------------------------------------------ 场景 3：每天一组「为你推荐」

def mixed_daily(learn: float, days: int = 60):
    out = {}
    for grade in GRADES:
        for level, base in LEVELS.items():
            true = {}
            for p in points:
                d = GRADES[p.grade] - GRADES[grade]
                true[p.id] = base + (0.8 if d < 0 else 0.0 if d == 0 else -1.2)
            sim = Sim(grade, true, learn, seed=zlib.crc32(f"{grade}|{level}".encode()))
            rows = []
            for day in range(1, days + 1):
                sets = sim.ask(["mixed"], seed=0)
                if not sets:
                    rows.append({"day": day, "empty": True})
                    continue
                ps = sets[0]
                if ps.kind == "diagnostic":  # 摸底小测按固定难度出，不按 θ，不算偏离
                    for q in ps.problems:
                        sim.answer(q)
                    rows.append({"day": day, "diagnostic": True})
                    continue
                off = 0
                cells = Counter()
                for q in ps.problems:
                    offset = 0.9 if q.role == "challenge" else 0.0
                    want = ideal(sim.est(q.focus_kp), offset)
                    if items[q.id].difficulty != want:
                        off += 1
                        cells[(q.focus_kp, want)] += 1
                rows.append(
                    {
                        "day": day,
                        "size": len(ps.problems),
                        "off": off,
                        "cells": {f"{k}|d{d}": v for (k, d), v in cells.items()},
                        "pred": ps.predicted_success,
                        "focus": ps.focus_kp,
                    }
                )
                for q in ps.problems:
                    sim.answer(q)
            out[(grade, level)] = rows
    return out


def summarize_mixed(res, label):
    print(f"\n==== 场景 3 每天一组为你推荐（{label}）====")
    summary = {}
    for key, rows in res.items():
        rows = [r for r in rows if not r.get("diagnostic")]
        offs = [r.get("off", 0) for r in rows]
        sizes = [r.get("size", 0) for r in rows]
        preds = sorted(r["pred"] for r in rows if "pred" in r)
        first_off = next((r["day"] for r in rows if r.get("off", 0) > 0), None)
        first_big = next((r["day"] for r in rows if r.get("off", 0) >= 3), None)
        cells = Counter()
        for r in rows:
            for c, v in r.get("cells", {}).items():
                cells[c] += v
        summary[f"{key[0]}-{key[1]}"] = {
            "首次有偏离的天": first_off,
            "首次一组里偏离>=3题的天": first_big,
            "偏离题占比": round(sum(offs) / max(1, sum(sizes)), 3),
            "不满8题的天数": sum(1 for s in sizes if s < 8),
            "预计答对率中位": preds[len(preds) // 2] if preds else None,
            "预计答对率<0.65的天占比": round(sum(1 for p in preds if p < 0.65) / max(1, len(preds)), 2),
            "第1-10天偏离题占比": round(sum(offs[:10]) / max(1, sum(sizes[:10])), 3),
            "第31-60天偏离题占比": round(sum(offs[30:]) / max(1, sum(sizes[30:])), 3),
            "最常缺的格": cells.most_common(5),
        }
        print(key, json.dumps(summary[f"{key[0]}-{key[1]}"], ensure_ascii=False))
    return summary


if __name__ == "__main__" and len(sys.argv) > 2 and sys.argv[2] == "mixed":
    result = {}
    for learn, label in ((0.0, "能力不变"), (0.02, "每做一题能力 +0.02")):
        result[f"mixed/{label}"] = summarize_mixed(mixed_daily(learn), label)
    json.dump(result, open(OUT, "w"), ensure_ascii=False, indent=1, default=str)
    sys.exit(0)

if __name__ == "__main__":
    result = {}
    for learn, label in ((0.0, "能力不变"), (0.02, "每做一题能力 +0.02")):
        s1 = skill_repeat(learn)
        result[f"skill/{label}"] = summarize_skill(s1, label)
        s2 = chapter_repeat(learn)
        result[f"chapter/{label}"] = summarize_chapter(s2, label)
        s3 = mixed_daily(learn)
        result[f"mixed/{label}"] = summarize_mixed(s3, label)
        if learn == 0.0:
            raw = {f"{k[0]}|{k[1]}": v for k, v in s1.items()}
            json.dump(raw, open(OUT.replace(".json", "_skill_raw.json"), "w"), ensure_ascii=False)
            raw2 = {f"{k[0]}|{k[1]}": v for k, v in s2.items()}
            json.dump(raw2, open(OUT.replace(".json", "_chapter_raw.json"), "w"), ensure_ascii=False)
    json.dump(result, open(OUT, "w"), ensure_ascii=False, indent=1, default=str)
