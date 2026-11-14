"""阶段 3 · V1：自己写的 BKT（kt_lib.py）和参考实现 pyBKT 1.4.3 对照。

1. 预测一致：用 pyBKT 拟合出的参数，跑我们的前向，逐行和 pyBKT 自己的预测比，最大差 < 1e-6 才算一致
2. 拟合一致：同一份数据，我们的 EM 和 pyBKT 各拟合一次，用同一个前向算两组参数的对数似然，差 < 0.1%

数据：ASSISTments 2009 训练学生里作答最多的 3 个单技能（每行只有一个技能），带遗忘和不带遗忘各一次。
用法：python run（脚本目录下）bkt_crosscheck.py <工作目录> <输出.json>
"""

from __future__ import annotations

import json
import sys
from pathlib import Path

import numpy as np
import pandas as pd
from pyBKT.models import Model

from kt_lib import BKTParams, bkt_fit_skill

def main() -> None:
    work, out = Path(sys.argv[1]), Path(sys.argv[2])
    # pyBKT 1.4.3 要 numpy 1.x（numpy 2 下它的 EM 会报错），所以这个脚本在单独的环境里跑，读 CSV（pandas 版本不同读不了 pickle）
    df = pd.read_csv(work / "assist2009.csv", dtype={"user_id": str, "skill_id": str, "problem_id": str})
    df = df[(df["split"] != "test") & ~df["skill_id"].str.contains("_")].copy()
    top = df["skill_id"].value_counts().head(3).index.tolist()


    def forward(p: BKTParams, seqs: list[np.ndarray]) -> tuple[list[np.ndarray], float]:
        preds, ll = [], 0.0
        for o in seqs:
            L, ps = p.prior, []
            for x in o:
                pc = L * (1 - p.slip) + (1 - L) * p.guess
                ps.append(pc)
                ll += np.log(pc if x else 1 - pc)
                post = L * (1 - p.slip) / pc if x else L * p.slip / (1 - pc)
                L = post * (1 - p.forget) + (1 - post) * p.learn
            preds.append(np.array(ps))
        return preds, ll


    report = {"skills": top, "cases": []}
    for forgets in (False, True):
        for skill in top:
            part = df[df["skill_id"] == skill].sort_values(["user_id", "order_id"])
            data = pd.DataFrame(
                {
                    "order_id": part["order_id"].values,
                    "user_id": part["user_id"].values,
                    "skill_name": part["skill_id"].values,
                    "correct": part["correct"].astype(int).values,
                }
            )
            ref = Model(seed=42, num_fits=2, parallel=False)  # 单进程：pyBKT 每次迭代都重开进程池，太慢
            ref.fit(data=data, forgets=forgets)
            prm = ref.params().reset_index()

            def val(name):
                return float(prm.loc[prm["param"] == name, "value"].iloc[0])

            ref_p = BKTParams(
                prior=val("prior"),
                learn=val("learns"),
                forget=val("forgets") if forgets else 0.0,
                guess=val("guesses"),
                slip=val("slips"),
            )
            ref_pred = ref.predict(data=data)["correct_predictions"].values
            seqs = [g["correct"].astype(int).values for _, g in data.groupby("user_id", sort=False)]
            ours_pred, ll_ref = forward(ref_p, seqs)
            diff = float(np.max(np.abs(np.concatenate(ours_pred) - ref_pred)))
            mine, _ = bkt_fit_skill([s.astype(float) for s in seqs], forgets, iters=200, restarts=5, max_gs=0.999)
            _, ll_mine = forward(mine, seqs)
            report["cases"].append(
                {
                    "skill": skill,
                    "forgets": forgets,
                    "rows": len(data),
                    "max_abs_pred_diff_same_params": diff,
                    "loglik_pybkt_params": round(ll_ref, 3),
                    "loglik_our_fit": round(ll_mine, 3),
                    "loglik_rel_diff": round((ll_mine - ll_ref) / abs(ll_ref), 6),
                    "pybkt": ref_p.__dict__,
                    "ours": mine.__dict__,
                }
            )
            print(json.dumps(report["cases"][-1]), flush=True)
    out.write_text(json.dumps(report, indent=1), "utf-8")


if __name__ == "__main__":  # pyBKT 用多进程拟合，子进程会重新导入这个文件
    main()
