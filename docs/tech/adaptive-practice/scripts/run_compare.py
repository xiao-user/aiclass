"""阶段 3 · V2：几种掌握度模型在同样的学生切分上比预测（kt_lib.py 的模型）。

ASSISTments 2009：prep_assist2009.py 的输出，按 pyKT 的切分（20% 学生测试，其余 5 折训练）。
XES3G5M：官方发布的 pyKT 处理后数据，fold = -1 的 3,613 个学生是测试集（question_level/test_quelevel.csv），
训练集由 train_valid_sequences_quelevel.csv 里同一学生的各段按顺序拼回去。

用法：python -I run_compare.py assist2009 <工作目录> <输出.json>
      python -I run_compare.py xes3g5m <XES3G5M 目录> <输出.json> [--time]
`--time`：XES3G5M 再按时间切分：所有学生在时间分位点之前的作答拟合，之后的作答评测（状态带过去）。
"""

from __future__ import annotations

import ast
import json
import sys
import time
from pathlib import Path

import numpy as np
import pandas as pd

from kt_lib import BKTModel, CurrentModel, EloModel, PFAModel, Step, bootstrap, metrics, predict_all

DATASET, SRC, OUT = sys.argv[1], Path(sys.argv[2]), Path(sys.argv[3])
TIME_SPLIT = "--time" in sys.argv


def load_assist(work: Path):
    df = pd.read_pickle(work / "assist2009.pkl")
    seqs: dict[str, list[Step]] = {}
    split: dict[str, str] = {}
    for row in df.itertuples(index=False):
        seqs.setdefault(row.user_id, []).append(
            Step(
                item=str(row.problem_id),
                skills=tuple(str(row.skill_id).split("_")),
                correct=int(row.correct),
                choice=row.answer_type in ("choose_1", "choose_n"),
                extra={"ms": row.ms_first_response, "hints": row.hint_count, "template": row.template_id},
            )
        )
        split[row.user_id] = row.split
    train = [s for u, s in seqs.items() if split[u] != "test"]
    test = [s for u, s in seqs.items() if split[u] == "test"]
    return train, test


def load_xes(root: Path):
    qmeta = json.loads((root / "metadata/questions.json").read_text("utf-8"))
    choice = {int(q): v.get("type") == "单选" for q, v in qmeta.items()}

    def parse(row, mask=None):
        qs = row["questions"].split(",")
        cs = row["concepts"].split(",")
        rs = row["responses"].split(",")
        ts = row["timestamps"].split(",")
        ms = mask.split(",") if mask is not None else ["1"] * len(qs)
        out = []
        for q, c, r, t, m in zip(qs, cs, rs, ts, ms, strict=True):
            if q == "-1" or m == "-1" or r == "-1":
                continue
            out.append(Step(item=q, skills=tuple(c.split("_")), correct=int(r), choice=choice.get(int(q), False),
                            t=int(t) / 1000))
        return out

    train_rows = pd.read_csv(root / "question_level/train_valid_sequences_quelevel.csv", dtype=str)
    train: dict[str, list[Step]] = {}
    for _, row in train_rows.iterrows():
        train.setdefault(row["uid"], []).extend(parse(row, row["selectmasks"]))
    test_rows = pd.read_csv(root / "question_level/test_quelevel.csv", dtype=str)
    test = [parse(row) for _, row in test_rows.iterrows()]
    return list(train.values()), test


if DATASET == "assist2009":
    train, test = load_assist(SRC)
else:
    train, test = load_xes(SRC)

if TIME_SPLIT:
    # 按时间：所有学生的作答里取 80% 分位的时间点，之前的拟合，之后的评测（同一学生之前的作答作为状态带过去）
    every = train + test
    cut = float(np.percentile([s.t for seq in every for s in seq], 80))
    train = [[s for s in seq if s.t < cut] for seq in every]
    train = [t for t in train if t]
    test = [seq for seq in every if any(s.t >= cut for s in seq)]
    print(f"time split at {cut:.0f}: {len(train)} train seqs, {len(test)} test seqs")

print(f"{DATASET}: {len(train)} train students, {len(test)} test students, "
      f"{sum(map(len, train))} / {sum(map(len, test))} answers")

ABLATION = "--elo-ablation" in sys.argv
models = [
    CurrentModel(),
    EloModel(),
    BKTModel(fuse="mean"),
    BKTModel(fuse="core"),
    BKTModel(fuse="conj"),
    BKTModel(forgets=True, fuse="mean"),
    PFAModel(),
    PFAModel(item_effect=True),
]
if DATASET == "xes3g5m":
    models.insert(2, EloModel(time_decay_days=30.0))
    models[2].name = "elo+decay30"

if ABLATION:  # 题目难度校准的作用：不校准 / 每题只用前 5、20 次作答 / 不限
    models = [CurrentModel()]
    for cap in (0, 5, 20, None):
        m = EloModel(max_item_updates=cap)
        m.name = f"elo-题目难度用{'全部' if cap is None else cap}次作答"
        models.append(m)

preds: dict[str, np.ndarray] = {}
y = groups = None
result: dict[str, object] = {"dataset": DATASET, "time_split": TIME_SPLIT, "models": {}}
for model in models:
    t0 = time.time()
    model.fit(train)
    fit_s = time.time() - t0
    yy, pp, gg = predict_all(model, test)
    if TIME_SPLIT:  # 只评测时间点之后的作答
        keep = np.array([s.t >= cut for seq in test for s in seq])
        yy, pp, gg = yy[keep], pp[keep], gg[keep]
    y, groups = yy, gg
    preds[model.name] = pp
    m = metrics(yy, pp)
    m["fit_seconds"] = round(fit_s, 1)
    result["models"][model.name] = m
    print(model.name, json.dumps(m), flush=True)

# 参照：自己的 DKT（dkt_repro.py 存的题目级预测，测试学生、题目顺序和这里一致）。只当参照，不上线
dkt_file = Path.home() / "aiclass-kt/work/dkt_assist2009_question_preds.npy"  # dkt_repro.py 写的（二进制，不放进仓库）
if DATASET == "assist2009" and not TIME_SPLIT and dkt_file.exists():
    pp = np.load(dkt_file)
    if len(pp) == len(y):
        preds["dkt (参照)"] = pp
        result["models"]["dkt (参照)"] = metrics(y, pp)
        print("dkt (参照)", json.dumps(result["models"]["dkt (参照)"]), flush=True)

result["bootstrap"] = bootstrap(groups, y, preds, baseline="current", reps=300)
OUT.write_text(json.dumps(result, ensure_ascii=False, indent=1), "utf-8")
print("written", OUT)
