"""阶段 3 共用：作答序列、指标、几种掌握度模型。只用 numpy / pandas / scikit-learn，自己实现，便于和参考实现对照。

序列：一个学生一条，按时间排；每一步是一道题：题号、技能（可能几个）、对错、题型（选择 / 填空）、时间（秒，可空）。
预测：每个模型在训练学生上定参数，然后在测试学生上"逐题先预测、再看答案更新"（和产品里一样是在线的）。
"""

from __future__ import annotations

import math
from collections.abc import Callable, Sequence
from dataclasses import dataclass, field

import numpy as np
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import roc_auc_score
from scipy import sparse


@dataclass
class Step:
    item: str
    skills: tuple[str, ...]
    correct: int
    choice: bool = False
    t: float | None = None  # 秒
    extra: dict = field(default_factory=dict)


Seq = list[Step]


# ------------------------------------------------------------------ 指标


def ece(y: np.ndarray, p: np.ndarray, bins: int = 10) -> float:
    """期望校准误差：按预测值等宽分 10 箱，|平均预测 − 实际答对率| 按箱内个数加权。"""
    idx = np.minimum((p * bins).astype(int), bins - 1)
    total = 0.0
    for b in range(bins):
        m = idx == b
        if m.any():
            total += m.sum() * abs(p[m].mean() - y[m].mean())
    return total / len(y)


def metrics(y: np.ndarray, p: np.ndarray) -> dict[str, float]:
    p = np.clip(p, 1e-6, 1 - 1e-6)
    return {
        "auc": float(roc_auc_score(y, p)),
        "logloss": float(-np.mean(y * np.log(p) + (1 - y) * np.log(1 - p))),
        "rmse": float(np.sqrt(np.mean((y - p) ** 2))),
        "ece": float(ece(y, p)),
        "n": int(len(y)),
    }


def bootstrap(
    groups: np.ndarray,
    y: np.ndarray,
    preds: dict[str, np.ndarray],
    baseline: str,
    reps: int = 1000,
    seed: int = 0,
) -> dict[str, dict[str, list[float]]]:
    """按学生自助抽样（学生是独立单位）：每个模型各指标的 95% 区间，以及和 baseline 的成对差的 95% 区间。"""
    rng = np.random.default_rng(seed)
    uniq, inv = np.unique(groups, return_inverse=True)
    rows_of = [np.flatnonzero(inv == g) for g in range(len(uniq))]
    out: dict[str, dict[str, list[float]]] = {}
    samples: dict[str, dict[str, list[float]]] = {m: {"auc": [], "logloss": [], "ece": []} for m in preds}
    for _ in range(reps):
        pick = rng.integers(0, len(uniq), len(uniq))
        rows = np.concatenate([rows_of[g] for g in pick])
        yy = y[rows]
        for m, p in preds.items():
            pp = np.clip(p[rows], 1e-6, 1 - 1e-6)
            samples[m]["auc"].append(roc_auc_score(yy, pp))
            samples[m]["logloss"].append(float(-np.mean(yy * np.log(pp) + (1 - yy) * np.log(1 - pp))))
            samples[m]["ece"].append(ece(yy, pp))
    for m in preds:
        out[m] = {}
        for k, v in samples[m].items():
            arr = np.array(v)
            out[m][k] = [float(np.percentile(arr, 2.5)), float(np.percentile(arr, 97.5))]
            if m != baseline:
                diff = arr - np.array(samples[baseline][k])
                out[m][f"{k}_vs_{baseline}"] = [
                    float(np.percentile(diff, 2.5)),
                    float(np.mean(diff)),
                    float(np.percentile(diff, 97.5)),
                ]
    return out


def sigmoid(x):
    return 1.0 / (1.0 + np.exp(-x))


def logit(p):
    p = min(max(p, 1e-6), 1 - 1e-6)
    return math.log(p / (1 - p))


# ------------------------------------------------------------------ 模型的公共接口


class Model:
    name = "base"

    def fit(self, train: Sequence[Seq]) -> None:  # 在训练学生上定参数
        pass

    def run(self, seq: Seq) -> list[float]:
        """在一个（测试）学生上逐题：先给出这一题的预计答对率，再按答案更新。"""
        raise NotImplementedError


def predict_all(model: Model, seqs: Sequence[Seq]) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    ys, ps, gs = [], [], []
    for g, seq in enumerate(seqs):
        p = model.run(seq)
        ys.extend(s.correct for s in seq)
        ps.extend(p)
        gs.extend([g] * len(seq))
    return np.array(ys, float), np.array(ps, float), np.array(gs)


# ------------------------------------------------------------------ 现行模型（apps/pad/.../mastery_model.dart 的移植）


class CurrentModel(Model):
    """每个技能一个 θ；P = g + (1−g)·σ(θ − b)；θ += K·w·(证据 − P)，K = clamp(0.9/√(1+n), 0.15, 0.9)，θ 限 ±4。
    公开数据没有我们的 3 档难度，b 一律按"中等"0；一题几个技能时第一个 60%、其余分 40%；预测用第一个技能（产品里用选题的重点章）。
    遗忘：有时间就按 30 天的时间常数向先验回落（产品里只在下次作答时才算，这里同样只在更新时算）。"""

    name = "current"

    def __init__(self, prior: float = -0.4, b: float = 0.0, guess_choice: float = 0.25, forget_days: float = 30.0):
        self.prior, self.b, self.g, self.forget_days = prior, b, guess_choice, forget_days

    @staticmethod
    def weights(k: int) -> list[float]:
        if k == 1:
            return [1.0]
        return [0.6] + [0.4 / (k - 1)] * (k - 1)

    def run(self, seq: Seq) -> list[float]:
        theta: dict[str, float] = {}
        n: dict[str, float] = {}
        last: dict[str, float] = {}
        out = []
        for s in seq:
            g = self.g if s.choice else 0.0
            k0 = s.skills[0]
            th0 = theta.get(k0, self.prior)
            out.append(g + (1 - g) * float(sigmoid(th0 - self.b)))
            for k, w in zip(s.skills, self.weights(len(s.skills)), strict=True):
                th = theta.get(k, self.prior)
                if s.t is not None and k in last and self.forget_days:
                    days = max(0.0, (s.t - last[k]) / 86400)
                    th = self.prior + (th - self.prior) * math.exp(-days / self.forget_days)
                p = g + (1 - g) * float(sigmoid(th - self.b))
                step = min(max(0.9 / math.sqrt(1 + n.get(k, 0.0)), 0.15), 0.9)
                theta[k] = min(max(th + step * w * (s.correct - p), -4.0), 4.0)
                n[k] = n.get(k, 0.0) + w
                if s.t is not None:
                    last[k] = s.t
        return out


# ------------------------------------------------------------------ Elo / IRT（Pelánek 2016）


class EloModel(Model):
    """每个学生每个技能一个 θ，每道题一个难度 b；P = g + (1−g)·σ(mean θ − b)。
    不确定度函数 K(n) = a / (1 + c·n)。训练学生上同时更新 θ 和 b（题目难度在线校准），测试学生上 b 固定、只更新 θ。
    `time_decay_days` 给了就按时间向技能的初值回落（在读取时衰减）。"""

    name = "elo"

    def __init__(self, a_student=1.0, c_student=0.05, a_item=0.8, c_item=0.05, guess_choice=0.25,
                 time_decay_days: float | None = None, per_skill_prior=True, max_item_updates: int | None = None):
        self.a_s, self.c_s, self.a_i, self.c_i = a_student, c_student, a_item, c_item
        self.g = guess_choice
        self.decay = time_decay_days
        self.per_skill_prior = per_skill_prior
        self.max_item_updates = max_item_updates  # 每道题最多用多少次作答校准难度（0 = 不校准；None = 不限）
        self.b: dict[str, float] = {}
        self.nb: dict[str, int] = {}
        self.theta0: dict[str, float] = {}

    def _pass(self, seq: Seq, train: bool, out: list[float] | None):
        theta: dict[str, float] = {}
        n: dict[str, int] = {}
        last: dict[str, float] = {}
        for s in seq:
            g = self.g if s.choice else 0.0
            ths = []
            for k in s.skills:
                th = theta.get(k, self.theta0.get(k, 0.0))
                if self.decay and s.t is not None and k in last:
                    base = self.theta0.get(k, 0.0)
                    th = base + (th - base) * math.exp(-max(0.0, s.t - last[k]) / 86400 / self.decay)
                    theta[k] = th
                ths.append(th)
            b = self.b.get(s.item, 0.0)
            p = g + (1 - g) * float(sigmoid(sum(ths) / len(ths) - b))
            if out is not None:
                out.append(p)
            err = s.correct - p
            for k in s.skills:
                kk = self.a_s / (1 + self.c_s * n.get(k, 0))
                theta[k] = theta.get(k, self.theta0.get(k, 0.0)) + kk * err
                n[k] = n.get(k, 0) + 1
                if s.t is not None:
                    last[k] = s.t
            if train and (self.max_item_updates is None or self.nb.get(s.item, 0) < self.max_item_updates):
                ki = self.a_i / (1 + self.c_i * self.nb.get(s.item, 0))
                self.b[s.item] = b - ki * err
                self.nb[s.item] = self.nb.get(s.item, 0) + 1

    def fit(self, train: Sequence[Seq]) -> None:
        if self.per_skill_prior:  # 技能的初值：训练学生第一次做这个技能的答对率（对数几率）
            first: dict[str, list[int]] = {}
            for seq in train:
                seen = set()
                for s in seq:
                    for k in s.skills:
                        if k not in seen:
                            seen.add(k)
                            first.setdefault(k, []).append(s.correct)
            self.theta0 = {k: logit((sum(v) + 1) / (len(v) + 2)) for k, v in first.items()}
        for _ in range(2):  # 两遍：第二遍题目难度更稳
            for seq in train:
                self._pass(seq, True, None)

    def run(self, seq: Seq) -> list[float]:
        out: list[float] = []
        self._pass(seq, False, out)
        return out


# ------------------------------------------------------------------ BKT（Corbett & Anderson 1995），自己的 EM


@dataclass
class BKTParams:
    prior: float = 0.3
    learn: float = 0.1
    forget: float = 0.0
    guess: float = 0.2
    slip: float = 0.1


def bkt_fit_skill(obs: list[np.ndarray], forgets: bool, iters: int = 60, restarts: int = 3,
                  seed: int = 0, max_gs: float = 0.4, tol: float | None = 1e-5) -> tuple[BKTParams, float]:
    """一个技能的 BKT：Baum-Welch，序列按长度降序、逐步只算还没结束的序列。返回参数和对数似然。"""
    obs = [o for o in obs if len(o)]
    if not obs:
        return BKTParams(), 0.0
    obs.sort(key=len, reverse=True)
    lens = np.array([len(o) for o in obs])
    T = lens[0]
    m = len(obs)
    O = np.zeros((m, T))
    for i, o in enumerate(obs):
        O[i, : len(o)] = o
    active = np.array([(lens > t).sum() for t in range(T)])  # 第 t 步还有几条序列
    rng = np.random.default_rng(seed)
    best, best_ll = None, -np.inf
    for r in range(restarts):
        if r == 0:
            p = BKTParams(forget=0.02 if forgets else 0.0)
        else:
            p = BKTParams(prior=rng.uniform(0.05, 0.9), learn=rng.uniform(0.01, 0.4),
                          forget=rng.uniform(0.0, 0.1) if forgets else 0.0,
                          guess=rng.uniform(0.05, 0.35), slip=rng.uniform(0.02, 0.3))
        ll_prev = -np.inf
        for _ in range(iters):
            e1 = np.where(O == 1, 1 - p.slip, p.slip)  # P(o | 会)
            e0 = np.where(O == 1, p.guess, 1 - p.guess)  # P(o | 不会)
            a1 = np.zeros((m, T))
            a0 = np.zeros((m, T))
            c = np.zeros((m, T))
            pi1 = np.full(m, p.prior)
            for t in range(T):
                k = active[t]
                if t == 0:
                    f1, f0 = pi1[:k] * e1[:k, 0], (1 - pi1[:k]) * e0[:k, 0]
                else:
                    prev1 = a1[:k, t - 1]
                    pr1 = prev1 * (1 - p.forget) + (1 - prev1) * p.learn
                    f1, f0 = pr1 * e1[:k, t], (1 - pr1) * e0[:k, t]
                s = f1 + f0
                c[:k, t] = s
                a1[:k, t], a0[:k, t] = f1 / s, f0 / s
            ll = float(np.log(c[c > 0]).sum())
            # 后向
            b1 = np.ones((m, T))
            b0 = np.ones((m, T))
            for t in range(T - 2, -1, -1):
                k = active[t + 1]
                nb1 = e1[:k, t + 1] * b1[:k, t + 1]
                nb0 = e0[:k, t + 1] * b0[:k, t + 1]
                b1[:k, t] = ((1 - p.forget) * nb1 + p.forget * nb0) / c[:k, t + 1]
                b0[:k, t] = (p.learn * nb1 + (1 - p.learn) * nb0) / c[:k, t + 1]
            mask = np.arange(T)[None, :] < lens[:, None]
            g1 = a1 * b1 * mask
            g0 = a0 * b0 * mask
            norm = g1 + g0
            norm[norm == 0] = 1
            g1, g0 = g1 / norm, g0 / norm
            # 转移的期望次数（t → t+1）
            k_mask = mask[:, 1:]
            x01 = a0[:, :-1] * p.learn * e1[:, 1:] * b1[:, 1:] / np.where(c[:, 1:] == 0, 1, c[:, 1:]) * k_mask
            x10 = a1[:, :-1] * p.forget * e0[:, 1:] * b0[:, 1:] / np.where(c[:, 1:] == 0, 1, c[:, 1:]) * k_mask
            from0 = (g0[:, :-1] * k_mask).sum()
            from1 = (g1[:, :-1] * k_mask).sum()
            prior = float(g1[:, 0].mean())
            learn = float(x01.sum() / max(from0, 1e-9))
            forget = float(x10.sum() / max(from1, 1e-9)) if forgets else 0.0
            guess = float((g0 * O).sum() / max(g0.sum(), 1e-9))
            slip = float((g1 * (1 - O) * mask).sum() / max(g1.sum(), 1e-9))
            p = BKTParams(
                prior=min(max(prior, 1e-4), 1 - 1e-4),
                learn=min(max(learn, 1e-4), 1 - 1e-4),
                forget=min(max(forget, 0.0), 0.5),
                guess=min(max(guess, 1e-4), max_gs),
                slip=min(max(slip, 1e-4), max_gs),
            )
            if tol is not None and ll - ll_prev < tol * abs(ll):
                break
            ll_prev = ll
        if ll > best_ll:
            best, best_ll = p, ll
    return best, best_ll


def bkt_fit_all(per_kc: dict[str, list[np.ndarray]], forgets: bool, iters: int = 40, restarts: int = 2,
                seed: int = 0, max_gs: float = 0.4) -> dict[str, BKTParams]:
    """所有技能一起做 Baum-Welch（和 bkt_fit_skill 同一套公式，只是把所有技能的序列放在一起向量化，
    参数按行取各自技能的；M 步用 bincount 按技能汇总）。每个技能取几次重启里似然最高的那组。"""
    names = list(per_kc)
    rows, kc = [], []
    for j, k in enumerate(names):
        for o in per_kc[k]:
            if len(o):
                rows.append(o)
                kc.append(j)
    order = np.argsort([-len(o) for o in rows], kind="stable")
    rows = [rows[i] for i in order]
    kc_row = np.array(kc)[order]
    lens = np.array([len(o) for o in rows])
    T = int(lens[0])
    K = len(names)
    active = [int((lens > t).sum()) for t in range(T)]
    obs = [np.array([rows[i][t] for i in range(active[t])], float) for t in range(T)]
    n_seq = np.bincount(kc_row, minlength=K).astype(float)
    rng = np.random.default_rng(seed)
    best = {k: None for k in names}
    best_ll = np.full(K, -np.inf)
    for r in range(restarts):
        if r == 0:
            P = {"prior": np.full(K, 0.3), "learn": np.full(K, 0.1), "forget": np.full(K, 0.02 if forgets else 0.0),
                 "guess": np.full(K, 0.2), "slip": np.full(K, 0.1)}
        else:
            P = {"prior": rng.uniform(0.05, 0.9, K), "learn": rng.uniform(0.01, 0.4, K),
                 "forget": rng.uniform(0.0, 0.1, K) if forgets else np.zeros(K),
                 "guess": rng.uniform(0.05, 0.35, K), "slip": rng.uniform(0.02, 0.3, K)}
        ll_kc = np.zeros(K)
        for _ in range(iters):
            pr = {name: v[kc_row] for name, v in P.items()}
            e1 = [np.where(obs[t] == 1, 1 - pr["slip"][: active[t]], pr["slip"][: active[t]]) for t in range(T)]
            e0 = [np.where(obs[t] == 1, pr["guess"][: active[t]], 1 - pr["guess"][: active[t]]) for t in range(T)]
            a1, c = [], []
            for t in range(T):
                k = active[t]
                if t == 0:
                    p1 = pr["prior"][:k]
                else:
                    prev = a1[t - 1][:k]
                    p1 = prev * (1 - pr["forget"][:k]) + (1 - prev) * pr["learn"][:k]
                f1, f0 = p1 * e1[t], (1 - p1) * e0[t]
                s = f1 + f0
                c.append(s)
                a1.append(f1 / s)
            ll_kc = np.zeros(K)
            for t in range(T):
                ll_kc += np.bincount(kc_row[: active[t]], np.log(c[t]), minlength=K)
            b1 = [None] * T
            b0 = [None] * T
            b1[T - 1] = np.ones(active[T - 1])
            b0[T - 1] = np.ones(active[T - 1])
            S = {n: np.zeros(K) for n in ("prior", "from0", "from1", "x01", "x10", "g0", "g0o", "g1", "g1n")}
            for t in range(T - 2, -1, -1):
                k, kn = active[t], active[t + 1]
                nb1 = e1[t + 1] * b1[t + 1]
                nb0 = e0[t + 1] * b0[t + 1]
                bb1 = np.ones(k)
                bb0 = np.ones(k)
                F, L = pr["forget"][:kn], pr["learn"][:kn]
                bb1[:kn] = ((1 - F) * nb1 + F * nb0) / c[t + 1]
                bb0[:kn] = (L * nb1 + (1 - L) * nb0) / c[t + 1]
                b1[t], b0[t] = bb1, bb0
            for t in range(T):
                k = active[t]
                a0t = 1 - a1[t]
                g1 = a1[t] * b1[t]
                g0 = a0t * b0[t]
                z = g1 + g0
                g1, g0 = g1 / z, g0 / z
                idx = kc_row[:k]
                if t == 0:
                    S["prior"] += np.bincount(idx, g1, minlength=K)
                S["g0"] += np.bincount(idx, g0, minlength=K)
                S["g0o"] += np.bincount(idx, g0 * obs[t], minlength=K)
                S["g1"] += np.bincount(idx, g1, minlength=K)
                S["g1n"] += np.bincount(idx, g1 * (1 - obs[t]), minlength=K)
                if t + 1 < T and active[t + 1]:
                    kn = active[t + 1]
                    idn = kc_row[:kn]
                    S["from0"] += np.bincount(idn, g0[:kn], minlength=K)
                    S["from1"] += np.bincount(idn, g1[:kn], minlength=K)
                    S["x01"] += np.bincount(idn, a0t[:kn] * pr["learn"][:kn] * e1[t + 1] * b1[t + 1] / c[t + 1],
                                            minlength=K)
                    if forgets:
                        S["x10"] += np.bincount(idn, a1[t][:kn] * pr["forget"][:kn] * e0[t + 1] * b0[t + 1]
                                                / c[t + 1], minlength=K)
            eps = 1e-9
            P = {
                "prior": np.clip(S["prior"] / np.maximum(n_seq, eps), 1e-4, 1 - 1e-4),
                "learn": np.clip(S["x01"] / np.maximum(S["from0"], eps), 1e-4, 1 - 1e-4),
                "forget": np.clip(S["x10"] / np.maximum(S["from1"], eps), 0.0, 0.5) if forgets else np.zeros(K),
                "guess": np.clip(S["g0o"] / np.maximum(S["g0"], eps), 1e-4, max_gs),
                "slip": np.clip(S["g1n"] / np.maximum(S["g1"], eps), 1e-4, max_gs),
            }
        better = ll_kc > best_ll
        for j in np.flatnonzero(better):
            best[names[j]] = BKTParams(*(float(P[f][j]) for f in ("prior", "learn", "forget", "guess", "slip")))
        best_ll = np.where(better, ll_kc, best_ll)
    return best


class BKTModel(Model):
    """每个技能独立的 BKT。一题几个技能：各自用同一个答案更新；预测方式：
    `mean` 各技能预测的平均（pyKT 的"晚融合"）；`core` 只用第一个技能；`conj` 合取（几个都会才"会"，见设计 2.4）。
    `guess_by_type`：选择题的蒙对概率不低于 0.25（填空按拟合值）。"""

    def __init__(self, forgets=False, fuse="mean", restarts=3, guess_floor_choice: float | None = None,
                 max_len: int = 200):
        self.forgets, self.fuse, self.restarts = forgets, fuse, restarts
        self.max_len = max_len  # 拟合时每个学生每个技能最多用前 200 次（太长的序列只拖慢 EM）
        self.gfloor = guess_floor_choice
        self.params: dict[str, BKTParams] = {}
        self.name = f"bkt{'+forget' if forgets else ''}-{fuse}"
        self.default = BKTParams()

    def fit(self, train: Sequence[Seq]) -> None:
        per: dict[str, list[list[int]]] = {}
        for seq in train:
            cur: dict[str, list[int]] = {}
            for s in seq:
                ks = s.skills[:1] if self.fuse == "core" else s.skills
                for k in ks:
                    cur.setdefault(k, []).append(s.correct)
            for k, v in cur.items():
                per.setdefault(k, []).append(v)
        self.params = bkt_fit_all(
            {k: [np.array(v[: self.max_len], float) for v in seqs] for k, seqs in per.items()},
            self.forgets,
            restarts=self.restarts,
        )
        ps = list(self.params.values())
        if ps:
            self.default = BKTParams(*(float(np.median([getattr(p, f) for p in ps]))
                                       for f in ("prior", "learn", "forget", "guess", "slip")))

    def _p(self, k):
        return self.params.get(k, self.default)

    def run(self, seq: Seq) -> list[float]:
        L: dict[str, float] = {}
        out = []
        for s in seq:
            ks = s.skills[:1] if self.fuse == "core" else s.skills
            ls, gs, ss = [], [], []
            for k in ks:
                p = self._p(k)
                g = max(p.guess, self.gfloor) if (self.gfloor is not None and s.choice) else p.guess
                ls.append(L.get(k, p.prior))
                gs.append(g)
                ss.append(p.slip)
            if self.fuse == "conj" and len(ks) > 1:
                g, sl = float(np.mean(gs)), float(np.mean(ss))
                pall = float(np.prod(ls))
                out.append(g + (1 - g - sl) * pall)
                # 精确后验：每个技能"会"的后验，对其余技能的状态求和（k ≤ 3，最多 8 种组合）
                obs = s.correct
                lik_all = (1 - sl) if obs else sl
                lik_not = g if obs else (1 - g)
                post = []
                for i in range(len(ks)):
                    others = float(np.prod([ls[j] for j in range(len(ks)) if j != i]))
                    num = ls[i] * (others * lik_all + (1 - others) * lik_not)
                    den = pall * lik_all + (1 - pall) * lik_not
                    post.append(num / den)
                newl = post
            else:
                preds = [l_ * (1 - sl) + (1 - l_) * g for l_, g, sl in zip(ls, gs, ss, strict=True)]
                out.append(float(np.mean(preds)))
                newl = []
                for l_, g, sl in zip(ls, gs, ss, strict=True):
                    if s.correct:
                        newl.append(l_ * (1 - sl) / (l_ * (1 - sl) + (1 - l_) * g))
                    else:
                        newl.append(l_ * sl / (l_ * sl + (1 - l_) * (1 - g)))
            for k, post_l in zip(ks, newl, strict=True):
                p = self._p(k)
                L[k] = post_l * (1 - p.forget) + (1 - post_l) * p.learn
        return out


# ------------------------------------------------------------------ PFA（Pavlik 等 2009）


class PFAModel(Model):
    """logit P = Σ_技能 (β_k + γ_k·做对次数_k + ρ_k·做错次数_k) [+ 题目难度]；逻辑回归在训练学生上拟合。"""

    def __init__(self, item_effect=False, C=1.0):
        self.item_effect, self.C = item_effect, C
        self.name = "pfa+item" if item_effect else "pfa"
        self.skills: dict[str, int] = {}
        self.items: dict[str, int] = {}
        self.clf: LogisticRegression | None = None

    def _rows(self, seq: Seq, grow: bool):
        succ: dict[str, int] = {}
        fail: dict[str, int] = {}
        rows = []
        for s in seq:
            feats = []
            for k in s.skills:
                if k not in self.skills:
                    if not grow:
                        continue
                    self.skills[k] = len(self.skills)
                j = self.skills[k]
                feats.append((3 * j, 1.0))
                feats.append((3 * j + 1, float(succ.get(k, 0))))
                feats.append((3 * j + 2, float(fail.get(k, 0))))
            if self.item_effect:
                if s.item not in self.items and grow:
                    self.items[s.item] = len(self.items)
                if s.item in self.items:
                    feats.append((-1 - self.items[s.item], 1.0))
            rows.append(feats)
            for k in s.skills:
                if s.correct:
                    succ[k] = succ.get(k, 0) + 1
                else:
                    fail[k] = fail.get(k, 0) + 1
        return rows

    def _matrix(self, rows):
        base = 3 * len(self.skills)
        data, ri, ci = [], [], []
        for r, feats in enumerate(rows):
            for c, v in feats:
                ri.append(r)
                ci.append(c if c >= 0 else base + (-1 - c))
                data.append(v)
        return sparse.csr_matrix((data, (ri, ci)), shape=(len(rows), base + len(self.items)))

    def fit(self, train: Sequence[Seq]) -> None:
        rows, y = [], []
        for seq in train:
            rows.extend(self._rows(seq, True))
            y.extend(s.correct for s in seq)
        X = self._matrix(rows)
        self.clf = LogisticRegression(C=self.C, max_iter=3000)
        self.clf.fit(X, np.array(y))

    def run(self, seq: Seq) -> list[float]:
        X = self._matrix(self._rows(seq, False))
        return list(self.clf.predict_proba(X)[:, 1])


ModelFactory = Callable[[], Model]
