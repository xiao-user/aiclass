"""补充统计：原始标签口径的三档齐全数、修正 kp 标错能救回多少细则、uses 能多撑几组、预计答对率分布。"""

from __future__ import annotations

import json
import sys
from collections import Counter, defaultdict

from bank_load import load, skills

S = sys.argv[1]
service, points, tags = load()
items = service._items  # noqa: SLF001
by_id = {i.id: i for i in items}
skill_rows = skills()
sids = [s["id"] for s in skill_rows]
skill_kp = {s["id"]: s["kp"] for s in skill_rows}

# 原始标签口径：所有标签行（包括 kp 标错的、题不在练习里的）
raw_d = defaultdict(Counter)
for pid, tag in tags.items():
    it = by_id.get(pid)
    if it is None:
        continue
    raw_d[tag.core][it.difficulty] += 1
raw_all3 = [s for s in sids if all(raw_d[s][d] > 0 for d in (1, 2, 3))]
print("原始标签口径 主考题三档都有:", len(raw_all3))

# 练习口径
core = defaultdict(list)
for it in items:
    if it.core and not it.mistagged:
        core[it.core].append(it)
prac_zero = {s for s in sids if not core[s]}

# kp 标错的题：按标签 core 的章归位，能救回多少
mis = defaultdict(list)
for it in items:
    if it.mistagged:
        tag = tags[it.id]
        mis[tag.core].append(it)
gain = {s: len(mis[s]) for s in sids if mis[s]}
recovered_zero = [s for s in prac_zero if mis[s]]
lt5_before = [s for s in sids if len(core[s]) < 5]
lt5_after = [s for s in sids if len(core[s]) + len(mis[s]) < 5]
print("kp 标错的题", sum(1 for i in items if i.mistagged), "涉及细则", len(gain))
print("修正后 0 道主考题的细则从", len(prac_zero), "降到", len(prac_zero) - len(recovered_zero))
print("修正后 <5 道的细则从", len(lt5_before), "降到", len(lt5_after))

# 预计答对率：场景 1 / 2 的原始结果
for name in ("skill", "chapter"):
    raw = json.load(open(f"{S}/sim_{name}_raw.json"))
    by_level = defaultdict(list)
    by_level_first = defaultdict(list)
    for key, rows in raw.items():
        level = key.split("|")[1]
        for r in rows:
            if r.get("empty"):
                continue
            by_level[level].append(r["pred"])
            if r["set"] == 1:
                by_level_first[level].append(r["pred"])
    for level, preds in by_level.items():
        below = sum(1 for p in preds if p < 0.65) / len(preds)
        above = sum(1 for p in preds if p > 0.80) / len(preds)
        preds.sort()
        print(
            name,
            level,
            f"组数 {len(preds)}  预计答对率中位 {preds[len(preds)//2]:.2f}  <0.65 占 {below:.0%}  >0.80 占 {above:.0%}",
        )

# 每章：弱 / 中等学生各几组之后难度开始偏离、非选择题用完（场景 2，能力不变）
raw = json.load(open(f"{S}/sim_chapter_raw.json"))
table = {}
for key, rows in raw.items():
    kp, level = key.split("|")
    off = next((r["set"] for r in rows if r.get("empty") or r["off"] > 0), None)
    nc = next((r["set"] for r in rows if r.get("empty") or r["nonchoice"] == 0), None)
    n = len([r for r in rows if not r.get("empty")])
    table.setdefault(kp, {})[level] = (off, nc, n)
json.dump(table, open(f"{S}/chapter_table.json", "w"), ensure_ascii=False, indent=1)
