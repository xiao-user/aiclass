"""ASSISTments 2009 技能练习（修正版）的清洗：照 pyKT 的标准流程（读了 pyKT 源码，自己实现，没有运行它的代码）。

pyKT（arXiv 2206.11460 第 3.3.2 节；源码 pykt/preprocess/assist2009_preprocess.py、split_datasets.py）：
1. 按字符串读入；去掉 user_id、problem_id、skill_id、correct、order_id 有空的行
2. 每个学生按 order_id 排序（同序号按文件里的顺序）
3. 作答少于 3 次的学生去掉
4. 多技能的题（skill_id 形如 "1_13"）按技能展开，一个技能一条
5. 学生随机打乱（pandas sample, random_state=1024），前 20% 是测试集；其余再打乱（同一种子）分 5 折

输出（一个学生一组，按时间排）：<out>/assist2009.pkl，<out>/assist2009_stats.json。
用法：python -I prep_assist2009.py <修正版 csv> <输出目录>
"""

from __future__ import annotations

import json
import sys
from pathlib import Path

import pandas as pd

src, out = Path(sys.argv[1]), Path(sys.argv[2])
out.mkdir(parents=True, exist_ok=True)

# answer_text 里有不是 UTF-8 的字节，用不到这一列，替换掉就行
raw = pd.read_csv(src, dtype=str, encoding="utf-8", encoding_errors="replace")
stats: dict[str, object] = {
    "原始行数": len(raw),
    "原始学生": raw["user_id"].nunique(),
    "原始题目": raw["problem_id"].nunique(),
}
raw["tmp_index"] = range(len(raw))
df = raw.dropna(subset=["user_id", "problem_id", "skill_id", "correct", "order_id"]).copy()
stats["去空行后"] = len(df)

df["order_id"] = df["order_id"].astype(int)
df = df.sort_values(["user_id", "order_id", "tmp_index"], kind="stable")

# 学生的顺序 = 在文件里第一次出现的顺序（pyKT 的 groupby(sort=False)），打乱前要和它一样
first_seen = raw.drop_duplicates("user_id")["user_id"].tolist()
counts = df.groupby("user_id").size()
users = [u for u in first_seen if counts.get(u, 0) >= 3]
df = df[df["user_id"].isin(set(users))]
stats["至少 3 次作答的学生"] = len(users)
stats["题目级作答"] = len(df)
stats["题目"] = df["problem_id"].nunique()
skills = df["skill_id"].str.split("_")
stats["技能"] = len({s for row in skills for s in row})
stats["技能级作答（展开后）"] = int(skills.str.len().sum())
stats["每题平均技能数"] = round(
    df.drop_duplicates("problem_id")["skill_id"].str.split("_").str.len().mean(), 4
)

# pyKT 的切分：用户表打乱，前 20% 测试；其余打乱后 5 折
order = pd.DataFrame({"user_id": users}).sample(frac=1.0, random_state=1024)
n_test = int(len(order) * 0.2)
test_users = set(order["user_id"].iloc[:n_test])
rest = order.iloc[n_test:].sample(frac=1.0, random_state=1024)
fold_of = {}
per = int(len(rest) * 0.2)
for i, u in enumerate(rest["user_id"]):
    fold_of[u] = min(i // per, 4) if per else 0
df["split"] = df["user_id"].map(lambda u: "test" if u in test_users else f"fold{fold_of[u]}")

keep = [
    "user_id",
    "order_id",
    "problem_id",
    "skill_id",
    "correct",
    "original",
    "attempt_count",
    "ms_first_response",
    "hint_count",
    "answer_type",
    "template_id",
    "split",
]
df = df[keep].copy()
for c in ("correct", "original", "attempt_count", "ms_first_response", "hint_count"):
    df[c] = pd.to_numeric(df[c], errors="coerce")
df.to_pickle(out / "assist2009.pkl")
stats["测试学生"] = len(test_users)
stats["训练学生（5 折）"] = len(rest)
(out / "assist2009_stats.json").write_text(json.dumps(stats, ensure_ascii=False, indent=1), "utf-8")
print(json.dumps(stats, ensure_ascii=False, indent=1))
