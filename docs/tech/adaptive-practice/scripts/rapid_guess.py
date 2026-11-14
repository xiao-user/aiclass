"""阶段 3：答得太快的作答是不是"蒙的"（设计 2.3 的阈值）。ASSISTments 2009 有首次作答用时（ms_first_response）。

做法：每道题用训练学生的用时中位数；一次作答的用时低于"这道题中位数的 10%"且低于 3 秒，算"太快"（Wise 等的 NT10 做法，推断）。
看太快的作答答对率是否接近蒙对的水平，以及它们在下一次同技能作答的预测里是否有用（太快的对，下一题的对错和它关系弱）。
用法：python -I rapid_guess.py <工作目录> <输出.json>
"""

from __future__ import annotations

import json
import sys
from pathlib import Path

import pandas as pd

work, out = Path(sys.argv[1]), Path(sys.argv[2])
df = pd.read_pickle(work / "assist2009.pkl")
df = df[df["ms_first_response"] > 0].copy()
train = df[df["split"] != "test"]
med = train.groupby("problem_id")["ms_first_response"].median()
df["median_ms"] = df["problem_id"].map(med)
df = df.dropna(subset=["median_ms"])
df["fast"] = (df["ms_first_response"] < 0.1 * df["median_ms"]) & (df["ms_first_response"] < 3000)
df["choice"] = df["answer_type"].isin(["choose_1", "choose_n"])

res = {"作答": len(df), "太快的比例": round(float(df["fast"].mean()), 4), "按题型": {}}
for name, part in (("选择题", df[df["choice"]]), ("填空/代数", df[~df["choice"]])):
    res["按题型"][name] = {
        "作答": len(part),
        "太快的比例": round(float(part["fast"].mean()), 4),
        "太快的答对率": round(float(part.loc[part["fast"], "correct"].mean()), 3),
        "其余的答对率": round(float(part.loc[~part["fast"], "correct"].mean()), 3),
    }

# 太快的那次答对，下一次同技能作答答对的概率；和正常答对的比（证据价值）
df = df.sort_values(["user_id", "order_id"])
df["next_correct"] = df.groupby(["user_id", "skill_id"])["correct"].shift(-1)
nxt = df.dropna(subset=["next_correct"])
res["下一次同技能答对率"] = {
    "这次正常答对": round(float(nxt[(~nxt["fast"]) & (nxt["correct"] == 1)]["next_correct"].mean()), 3),
    "这次太快答对": round(float(nxt[(nxt["fast"]) & (nxt["correct"] == 1)]["next_correct"].mean()), 3),
    "这次正常答错": round(float(nxt[(~nxt["fast"]) & (nxt["correct"] == 0)]["next_correct"].mean()), 3),
    "这次太快答错": round(float(nxt[(nxt["fast"]) & (nxt["correct"] == 0)]["next_correct"].mean()), 3),
}
out.write_text(json.dumps(res, ensure_ascii=False, indent=1), "utf-8")
print(json.dumps(res, ensure_ascii=False, indent=1))
