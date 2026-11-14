"""阶段 3 · V3 / V4 / 每格要几道题：在我们自己的题库上，用三种仿真学生比较"现行策略"和"逐题策略"原型。

仿真学生（真实参数策略看不到）：
- G1 BKT：每个细则 0/1 的掌握状态；开始就会、每次学会、失误按细则抽；蒙对按题型（选择 0.25～0.35，填空、解答 0.01～0.08）；
  难度档影响失误（1/2/3 档 ×0.5/×1/×2）
- G2 IRT：每个细则一个连续能力，每做一题涨 η（学生自己的速度）；题目真实难度 = 难度档的中心 + N(0, 0.7)（难度档是按解析长短估的，不准）
- G3 遗忘：G2 + 两次练习之间按天数回落（时间常数 20 天，每次练习隔 1～4 天）
"掌握"的真值：G1 是状态 = 1；G2、G3 是对中等难度的填空题答对概率 ≥ 0.8。

策略：
- P0 现行：网关的 PracticeService.recommend（「练这个细则」，一组 6 题），客户端现行模型更新章的 θ；"有把握"= σ(θ) ≥ 0.8 且证据 ≥ 4
- P1 逐题原型（设计第 3 节）：策略自己的 BKT 估计（参数用总体中位数，题型给蒙对），每题重选：只在这个细则的题里选（先 core 后 uses），
  排除做过的题和同一重复组 / 换数组的题；预计答对率在 [0.6, 0.85] 里的才合格；没有合格的题就"换活动"（讲解：学会的概率上一截，不算观测）；
  P(掌握) ≥ 0.95 停；练了 10 题还没到，转讲解并停（空转）
- P1b：同 P1，但没有合格的题时也照样给最接近的题（不换活动），用来看"不凑数"这条规则值不值

用法（在 services/ai-gateway 下）：
  PYTHONPATH=../../docs/tech/ai-item-generation/scripts:../../docs/tech/adaptive-practice/scripts \\
    uv run --no-sync python ../../docs/tech/adaptive-practice/scripts/sim_policy.py <输出.json> [每格学生数]
"""

from __future__ import annotations

import json
import math
import re
import sys
import time
import unicodedata
import zlib
from collections import Counter, defaultdict

import numpy as np
from bank_load import load, skills

from aigateway.practice.policy import DIFFICULTY_B
from aigateway.protocol.base import Grade
from aigateway.protocol.practice import MasteryItem, RecommendRequest

OUT = sys.argv[1]
N_STUDENTS = int(sys.argv[2]) if len(sys.argv) > 2 else 12
BUDGET = 30  # 每个学生最多做多少题（P0 是 5 组 × 6 题）
service, points, tags = load()
items = {i.id: i for i in service._items}  # noqa: SLF001
skill_rows = skills()
kp_grade = {p.id: p.grade for p in points}


# ------------------------------------------------------------------ 题库：重复组、换数组


def norm(text: str) -> str:
    return "".join(c for c in unicodedata.normalize("NFKC", text) if c.isalnum()).lower()


group: dict[str, str] = {}
for pid in items:
    stem = service._entries[pid].problem.stem  # noqa: SLF001
    group[pid] = re.sub(r"\d+", "#", norm(stem))  # 题干只差数字的算同一组（也包括完全相同的）

by_skill: dict[str, list[str]] = defaultdict(list)  # core 在前，uses 在后
for it in items.values():
    if it.core:
        by_skill[it.core].append(it.id)
for it in items.values():
    for u in it.uses:
        by_skill[u].append(it.id)


# ------------------------------------------------------------------ 仿真学生


def skill_true(sk: str) -> tuple[float, float, float]:
    """G1 每个细则的真实参数（所有学生共用）：开始就会的基数、每次学会、失误。"""
    r = np.random.default_rng(zlib.crc32(sk.encode()))
    return r.uniform(0.05, 0.45), r.uniform(0.04, 0.3), r.uniform(0.04, 0.15)


LEVEL_G1 = {"weak": 0.3, "mid": 1.0, "strong": 2.2}  # 开始就会的概率的倍数
LEVEL_G2 = {"weak": -1.0, "mid": 0.3, "strong": 1.5}
TRUE_MASTERY_THETA = math.log(0.8 / 0.2)  # 中等填空题答对 80%


class Student:
    def __init__(self, gen: str, level: str, rng: np.random.Generator):
        self.gen, self.level, self.rng = gen, level, rng
        self.day = 0.0
        self.state: dict[str, float] = {}  # G1：0/1；G2/G3：θ
        self.last: dict[str, float] = {}
        self.eta = rng.uniform(0.08, 0.3)
        self.learn_factor = rng.uniform(0.6, 1.4)

    def _init(self, sk: str):
        if sk in self.state:
            return
        r = self.rng
        if self.gen == "G1":
            l0, _, _ = skill_true(sk)
            self.state[sk] = float(r.random() < min(0.95, l0 * LEVEL_G1[self.level]))
        else:
            self.state[sk] = r.normal(LEVEL_G2[self.level], 0.6)

    def p_medium(self, sk: str) -> float:
        """G2/G3：对中等难度填空题的真实答对概率；G1：会 = 1 − 失误，不会 = 蒙对。"""
        self._init(sk)
        if self.gen == "G1":
            return 0.9 if self.state[sk] else 0.05
        return 1 / (1 + math.exp(-self.state[sk]))

    def mastered(self, sk: str) -> bool:
        self._init(sk)
        if self.gen == "G1":
            return self.state[sk] >= 1
        return self.state[sk] >= TRUE_MASTERY_THETA

    def answer(self, sk: str | None, item_id: str, p_other: float) -> int:
        it = items[item_id]
        r = self.rng
        guess = (0.25 + r.uniform(0, 0.1)) if it.type == "choice" else r.uniform(0.01, 0.08)
        if sk is None:  # 和这个细则无关的题（整章补位）
            return int(r.random() < p_other)
        self._init(sk)
        if self.gen == "G3" and sk in self.last:
            gap = self.day - self.last[sk]
            base = LEVEL_G2[self.level]
            self.state[sk] = base + (self.state[sk] - base) * math.exp(-gap / 20)
        if self.gen == "G1":
            _, _, slip = skill_true(sk)
            slip = min(0.6, slip * {1: 0.5, 2: 1.0, 3: 2.0}[it.difficulty])
            p = (1 - slip) if self.state[sk] else guess
        else:
            b_true = DIFFICULTY_B[it.difficulty] + r.normal(0, 0.7)
            p = guess + (1 - guess) / (1 + math.exp(-(self.state[sk] - b_true)))
        # 只是"用到"这个细则的题：还要会这道题主要考的那个细则（按学生水平给一个概率）
        correct = int(r.random() < (p if it.core == sk else p * p_other))
        self.learn(sk)
        return correct

    def learn(self, sk: str, boost: float = 1.0):
        self._init(sk)
        r = self.rng
        if self.gen == "G1":
            _, learn, _ = skill_true(sk)
            if not self.state[sk] and r.random() < min(1.0, learn * self.learn_factor * boost):
                self.state[sk] = 1.0
        else:
            self.state[sk] += self.eta * boost
        self.last[sk] = self.day


# ------------------------------------------------------------------ P0 现行策略


def current_update(theta, n, correct, difficulty, typ, weight=1.0):
    g = 0.25 if typ == "choice" else 0.0
    p = g + (1 - g) / (1 + math.exp(-(theta - DIFFICULTY_B[difficulty])))
    step = min(max(0.9 / math.sqrt(1 + n), 0.15), 0.9)
    return min(max(theta + step * weight * (correct - p), -4), 4), n + weight


def run_p0(st: Student, sk: str, kp: str, grade: str, p_other: float):
    prior = 0.8 if kp_grade[kp] < grade else -0.4 if kp_grade[kp] == grade else -1.6
    theta, n = prior, 0.0
    seen: list[str] = []
    log = []
    declared_at = None
    for set_no in range(5):
        req = RecommendRequest(grade=Grade(grade), mastery=[MasteryItem(kp=kp, theta=theta, n=n)] if n else [],
                               seen=list(dict.fromkeys(reversed(seen)))[:500], kinds=["chapter"], kp=kp,
                               skill=sk, size=6, seed=0)
        sets = service.recommend(req)
        if not sets:
            break
        for p in sets[0].problems:
            it = items[p.id]
            on_skill = it.core == sk or sk in it.uses
            off = p.difficulty != _ideal(theta)
            correct = st.answer(sk if on_skill else None, p.id, p_other)
            theta, n = current_update(theta, n, correct, it.difficulty, it.type)
            seen.append(p.id)
            log.append({"skill_item": on_skill, "group": group[p.id], "off": off})
            if declared_at is None and n >= 4 and 1 / (1 + math.exp(-theta)) >= 0.8:
                declared_at = len(log)
        st.day += st.rng.integers(1, 5)
    return log, declared_at


def _ideal(theta):
    t = theta - 0.85
    return min(DIFFICULTY_B, key=lambda d: (abs(DIFFICULTY_B[d] - t), d))


# ------------------------------------------------------------------ P1 逐题原型


POLICY = {"prior": 0.3, "learn": 0.06, "slip": {1: 0.05, 2: 0.1, 3: 0.2}, "guess_choice": 0.25,
          "guess_other": 0.05, "explain_belief": 0.15, "max_explain": 2, "band": (0.45, 0.9), "target": 0.7,
          "mastery": 0.95, "min_obs": 5, "spin_after": 10, "streak3": True, "hard_evidence": 2}


def run_p1(st: Student, sk: str, kp: str, grade: str, p_other: float, switch: bool = True,
           mastery_threshold: float | None = None, rule: dict | None = None):
    """逐题原型。掌握 = P(会) ≥ 阈值、至少 min_obs 次作答（streak3：最近 3 次都对）；讲解只让估计小涨，不能代替作答。"""
    pol = {**POLICY, **(rule or {})}
    thr = mastery_threshold or pol["mastery"]
    L = POLICY["prior"]
    elo = pol.get("estimator") == "elo"  # 估计器换成 Elo（设计推荐的）：θ̂，题目按难度档；掌握 = 中等填空题预计答对 ≥ 阈值
    th, n_upd = 0.0, 0

    def predict(it) -> float:
        g = POLICY["guess_choice"] if it.type == "choice" else POLICY["guess_other"]
        if elo:
            return g + (1 - g) / (1 + math.exp(-(th - DIFFICULTY_B[it.difficulty])))
        s_ = POLICY["slip"][it.difficulty]
        return L * (1 - s_) + (1 - L) * g

    def estimate() -> float:
        return 1 / (1 + math.exp(-th)) if elo else L
    seen_groups: set[str] = set()
    seen: set[str] = set()
    log = []
    declared_at = None
    switches = 0
    stuck = False
    grade_rank = {"grade7": 0, "grade8": 1, "grade9": 2}[grade]
    while len(log) < BUDGET:
        n_obs = len(log)
        streak_ok = not pol.get("streak3") or (n_obs >= 3 and all(x["y"] for x in log[-3:]))
        # 够分量的证据：做对了几道填空 / 解答题或中等以上的题（只做对容易的选择题不算掌握）
        hard_ok = sum(1 for x in log if x["y"] and x.get("hard")) >= pol.get("hard_evidence", 0)
        if estimate() >= thr and n_obs >= pol["min_obs"] and streak_ok and hard_ok:
            declared_at = n_obs
            break
        if n_obs >= POLICY["spin_after"]:
            stuck = True
            break
        cands = []
        for pid in by_skill.get(sk, ()):
            if pid in seen or group[pid] in seen_groups:
                continue
            it = items[pid]
            if it.required is not None and it.required > grade_rank:
                continue
            cands.append((predict(it), it.type == "choice", pid))
        if not cands:
            log_event = "no_items"
            break
        lo, hi = POLICY["band"]
        in_band = [c for c in cands if lo <= c[0] <= hi]
        off = False
        if in_band:
            pred, _, pid = min(in_band, key=lambda c: (abs(c[0] - pol["target"]), c[1], c[2]))
        elif max(c[0] for c in cands) < lo and switch:
            if switches >= POLICY["max_explain"]:
                stuck = True  # 讲过两次还做不了：转补前置
                break
            switches += 1  # 换活动：讲解 / 例题。学生真的学到一些；估计只小涨，不算作答
            st.learn(sk, boost=2.0)
            if elo:
                th += 0.3
            else:
                L = L + (1 - L) * POLICY["explain_belief"]
            continue
        else:
            # 都太容易（快掌握了）：给最难的一道确认；都太难而不换活动（P1b）：给最接近的
            off = True
            pred, _, pid = min(cands, key=lambda c: (c[0] if c[0] > hi else abs(c[0] - POLICY["target"]), c[1], c[2]))
        it = items[pid]
        correct = st.answer(sk, pid, p_other)
        if elo:
            th += 1.0 / (1 + 0.05 * n_upd) * (correct - predict(it))
            n_upd += 1
        else:
            s = POLICY["slip"][it.difficulty]
            g = POLICY["guess_choice"] if it.type == "choice" else POLICY["guess_other"]
            post = L * (1 - s) / (L * (1 - s) + (1 - L) * g) if correct else L * s / (L * s + (1 - L) * (1 - g))
            L = post + (1 - post) * pol["learn"]
        seen.add(pid)
        seen_groups.add(group[pid])
        log.append({"skill_item": True, "group": group[pid], "off": off and pred < lo, "pred": pred, "y": correct,
                    "hard": it.type != "choice" or it.difficulty >= 2})
        if len(log) % 6 == 0:
            st.day += st.rng.integers(1, 5)
    return log, declared_at, switches, stuck


# ------------------------------------------------------------------ 跑


def evaluate(policy: str, gen: str):
    rng = np.random.default_rng(zlib.crc32(f"{policy}|{gen}".encode()))
    agg = defaultdict(list)
    needs: dict[str, list[int]] = defaultdict(list)
    for sr in skill_rows:
        sk, kp = sr["id"], sr["kp"]
        grade = kp_grade[kp]
        for level in ("weak", "mid", "strong"):
            p_other = {"weak": 0.4, "mid": 0.6, "strong": 0.8}[level]
            for _ in range(N_STUDENTS):
                st = Student(gen, level, rng)
                if policy == "P0":
                    log, declared = run_p0(st, sk, kp, grade, p_other)
                    switches, stuck = 0, False
                else:
                    log, declared, switches, stuck = run_p1(st, sk, kp, grade, p_other, switch=policy == "P1")
                answered = [x for x in log if "group" in x]
                n_items = len(answered)
                truly = st.mastered(sk)
                p_true = st.p_medium(sk)
                confirmed = None
                if policy != "P0" and declared is not None:
                    # 第二阶段：5～10 天后用同一细则另一道"够分量"的题复习一次，做对才确认（产品里"有把握 → 已掌握"）
                    st.day += st.rng.uniform(5, 10)
                    used = {x["group"] for x in answered}
                    pool = [pid for pid in by_skill.get(sk, ()) if group[pid] not in used]
                    hard = [pid for pid in pool if items[pid].type != "choice" or items[pid].difficulty >= 2]
                    if hard or pool:
                        truth_at_review = st.mastered(sk)
                        confirmed = (bool(st.answer(sk, (hard or pool)[0], p_other)), truth_at_review)
                agg["confirmed"].append(confirmed)
                agg["p_true"].append(p_true)
                groups = Counter(x["group"] for x in answered)
                agg["items"].append(n_items)
                agg["skill_items_share"].append(
                    sum(x["skill_item"] for x in answered) / n_items if n_items else 0.0)
                agg["off_share"].append(sum(x["off"] for x in answered) / n_items if n_items else 0.0)
                agg["group_repeats"].append(sum(c - 1 for c in groups.values()))
                agg["declared"].append(declared is not None)
                agg["truly_mastered_end"].append(truly)
                agg["switches"].append(switches)
                agg["stuck"].append(stuck)
                agg["empty"].append(n_items == 0)
                if policy != "P0" and declared is not None:
                    needs[sk].append(n_items)
                agg[f"items_{level}"].append(n_items)
    out = {}
    d = np.array(agg["declared"])
    t = np.array(agg["truly_mastered_end"])
    out["学生数"] = len(d)
    out["平均做题数"] = round(float(np.mean(agg["items"])), 2)
    out["按水平平均做题数"] = {lv: round(float(np.mean(agg[f"items_{lv}"])), 2) for lv in ("weak", "mid", "strong")}
    out["这个细则的题占比"] = round(float(np.mean(agg["skill_items_share"])), 3)
    out["偏离目标的题占比"] = round(float(np.mean(agg["off_share"])), 3)
    out["同组重复的题（每个学生平均）"] = round(float(np.mean(agg["group_repeats"])), 3)
    out["判为掌握的比例"] = round(float(d.mean()), 3)
    out["结束时真的掌握"] = round(float(t.mean()), 3)
    out["判为掌握里真的掌握（精确度）"] = round(float(t[d].mean()), 3) if d.any() else None
    out["灵敏度（真掌握的判出来了）"] = round(float(d[t].mean()), 3) if t.any() else None
    out["特异度（没掌握的没误判）"] = round(float((~d[~t]).mean()), 3) if (~t).any() else None
    pt = np.array(agg["p_true"])
    clear_no = pt < 0.7
    if clear_no.any():
        out["特异度（只算明显没掌握的：真实答对率 < 0.7）"] = round(float((~d[clear_no]).mean()), 3)
    conf = [c for c in agg["confirmed"] if c is not None]
    if conf:
        ok = np.array([c[0] for c in conf])
        tr = np.array([c[1] for c in conf])
        out["复习确认后：确认的里真的掌握（精确度）"] = round(float(tr[ok].mean()), 3) if ok.any() else None
        out["复习确认后：没掌握的被拦下（第二阶段特异度）"] = round(float((~ok[~tr]).mean()), 3) if (~tr).any() else None
        out["复习确认通过率"] = round(float(ok.mean()), 3)
    out["换活动次数（每个学生平均）"] = round(float(np.mean(agg["switches"])), 3)
    out["空转转讲解的比例"] = round(float(np.mean(agg["stuck"])), 3)
    out["一道题都没有的比例"] = round(float(np.mean(agg["empty"])), 3)
    return out, needs


def grid():
    """停止规则的网格（V3）：估计用的学会速度 × 最少作答 × 是否要连对 3 题 × 阈值；三种学生上分别看灵敏度、特异度。"""
    rows = []
    for learn in (0.12, 0.06, 0.03):
        for min_obs in (3, 5):
            for streak in (False, True):
                for thr in (0.95, 0.98):
                    rule = {"learn": learn, "min_obs": min_obs, "streak3": streak}
                    row = {"rule": {**rule, "mastery": thr}}
                    for gen in ("G1", "G2", "G3"):
                        rng = np.random.default_rng(zlib.crc32(f"grid|{gen}".encode()))
                        d, t, n = [], [], []
                        for sr in skill_rows:
                            sk, kp = sr["id"], sr["kp"]
                            for level in ("weak", "mid", "strong"):
                                for _ in range(max(2, N_STUDENTS // 3)):
                                    st = Student(gen, level, rng)
                                    log, declared, _, _ = run_p1(
                                        st, sk, kp, kp_grade[kp], {"weak": 0.4, "mid": 0.6, "strong": 0.8}[level],
                                        mastery_threshold=thr, rule=rule)
                                    if not log:
                                        continue
                                    d.append(declared is not None)
                                    t.append(st.mastered(sk))
                                    n.append(len(log))
                        d, t = np.array(d), np.array(t)
                        row[gen] = {"灵敏度": round(float(d[t].mean()), 3), "特异度": round(float((~d[~t]).mean()), 3),
                                    "平均做题数": round(float(np.mean(n)), 2)}
                    rows.append(row)
                    print(json.dumps(row, ensure_ascii=False), flush=True)
    return rows


def sweep(gen: str):
    """掌握阈值扫描（V3）：同一批学生，阈值 0.9 / 0.95 / 0.98 时判掌握的灵敏度、特异度、平均做题数。"""
    rows = {}
    for thr in (0.9, 0.95, 0.98):
        rng = np.random.default_rng(zlib.crc32(f"sweep|{gen}".encode()))
        d, t, n = [], [], []
        for sr in skill_rows:
            sk, kp = sr["id"], sr["kp"]
            for level in ("weak", "mid", "strong"):
                for _ in range(N_STUDENTS):
                    st = Student(gen, level, rng)
                    log, declared, _, _ = run_p1(st, sk, kp, kp_grade[kp], {"weak": 0.4, "mid": 0.6, "strong": 0.8}[level],
                                                 mastery_threshold=thr)
                    if not log:
                        continue
                    d.append(declared is not None)
                    t.append(st.mastered(sk))
                    n.append(len(log))
        d, t = np.array(d), np.array(t)
        rows[str(thr)] = {"灵敏度": round(float(d[t].mean()), 3), "特异度": round(float((~d[~t]).mean()), 3),
                          "精确度": round(float(t[d].mean()), 3) if d.any() else None,
                          "平均做题数": round(float(np.mean(n)), 2)}
    return rows


result = {"每格学生数": N_STUDENTS, "预算": BUDGET, "策略参数": POLICY, "结果": {}}
all_needs = {}
for gen in ("G1", "G2", "G3"):
    for policy in ("P0", "P1", "P1b"):
        t0 = time.time()
        res, needs = evaluate(policy, gen)
        res["秒"] = round(time.time() - t0, 1)
        result["结果"][f"{gen}/{policy}"] = res
        print(gen, policy, json.dumps(res, ensure_ascii=False), flush=True)
        if policy == "P1":
            all_needs[gen] = needs

result["掌握阈值扫描"] = {gen: sweep(gen) for gen in ("G1", "G2", "G3")}
print(json.dumps(result["掌握阈值扫描"], ensure_ascii=False))

# 每格要几道题：P1 判为掌握的学生里，90% 分位用了几道这个细则的题；和这个细则现有的题（去掉重复组）比
avail = {sk: len({group[p] for p in by_skill.get(sk, ())}) for sk in (s["id"] for s in skill_rows)}
need_rows = []
for sr in skill_rows:
    sk = sr["id"]
    used = [n for gen in all_needs for n in all_needs[gen].get(sk, [])]
    p90 = int(np.percentile(used, 90)) if used else None
    need_rows.append({"skill": sk, "available_groups": avail[sk], "p90_items_to_mastery": p90})
need = [r for r in need_rows if r["p90_items_to_mastery"] is not None]
# 练到掌握再复习两次（复习出同一细则的另一道题）
enough = [r for r in need if r["available_groups"] >= r["p90_items_to_mastery"] + 2]
result["每格要几道题"] = {
    "有估计的细则": len(need),
    "掌握所需题数 90% 分位的中位数": int(np.median([r["p90_items_to_mastery"] for r in need])) if need else None,
    "现有题（去掉重复组）够练到掌握 + 复习两次的细则": len(enough),
    "不够的细则": len(need_rows) - len(enough),
}
result["细则明细"] = need_rows
json.dump(result, open(OUT, "w"), ensure_ascii=False, indent=1)
print(json.dumps(result["每格要几道题"], ensure_ascii=False))
