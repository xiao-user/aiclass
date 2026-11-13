"""A. 缺口表第一部分：题库里 细则 × 难度 × 题型 各有多少题。

口径和网关「练这个细则」一致：只数练习能用的题（PracticeService 收进来的），
题库 kp 标错的题（mistagged）不算细则的题。另外给一份"原始标签"口径做对照。
"""

from __future__ import annotations

import json
import sys
from collections import Counter, defaultdict

from bank_load import load, skills

OUT = sys.argv[1]

service, points, tags = load()
items = service._items  # noqa: SLF001  只读
skill_rows = skills()
skill_ids = [s["id"] for s in skill_rows]
skill_kp = {s["id"]: s["kp"] for s in skill_rows}
kp_name = {p.id: p.name for p in points}
kp_grade = {p.id: p.grade for p in points}

print("练习可用题", len(items))
print("题型", Counter(i.type for i in items))
print("难度", Counter(i.difficulty for i in items))
print("带图", sum(i.figures for i in items))
print("有标签(可用于细则)", sum(1 for i in items if i.core), "mistagged", sum(i.mistagged for i in items))

# ---- 章 × 难度 × 题型
chapter = {}
for kp in [p.id for p in points]:
    rows = [i for i in items if kp in i.kps]
    grid = Counter((i.difficulty, i.type) for i in rows)
    chapter[kp] = {
        "name": kp_name[kp],
        "grade": kp_grade[kp],
        "total": len(rows),
        "first_kp": sum(1 for i in rows if i.kps[0] == kp),
        "grid": {f"d{d}-{t}": grid[(d, t)] for d in (1, 2, 3) for t in ("choice", "fill", "solve")},
        "d": {d: sum(1 for i in rows if i.difficulty == d) for d in (1, 2, 3)},
        "nonchoice": sum(1 for i in rows if i.type != "choice"),
        "figures": sum(1 for i in rows if i.figures),
    }

# ---- 细则 × 难度 × 题型（练习口径：core，排除 mistagged，题要在细则所在章里）
core_rows: dict[str, list] = defaultdict(list)
uses_rows: dict[str, list] = defaultdict(list)
for i in items:
    if i.mistagged:
        continue
    if i.core:
        core_rows[i.core].append(i)
    for u in i.uses:
        uses_rows[u].append(i)

# 练习口径下"用到它"的题必须也在细则所在章（policy._skill_tiers 只在这一章里选）
def in_chapter(rows, sid):
    kp = skill_kp[sid]
    return [i for i in rows if kp in i.kps]

skill = {}
for sid in skill_ids:
    core = in_chapter(core_rows.get(sid, []), sid)
    uses = [i for i in in_chapter(uses_rows.get(sid, []), sid) if i.core != sid]
    grid = Counter((i.difficulty, i.type) for i in core)
    skill[sid] = {
        "kp": skill_kp[sid],
        "core": len(core),
        "uses": len(uses),
        "core_d": {d: sum(1 for i in core if i.difficulty == d) for d in (1, 2, 3)},
        "core_nonchoice": sum(1 for i in core if i.type != "choice"),
        "grid": {f"d{d}-{t}": grid[(d, t)] for d in (1, 2, 3) for t in ("choice", "fill", "solve")},
        "core_figures": sum(1 for i in core if i.figures),
    }

# ---- 原始标签口径（不管 mistagged、不管在不在练习里）
raw_core = Counter()
for pid, tag in tags.items():
    raw_core[tag.core] += 1

zero = [s for s in skill_ids if skill[s]["core"] == 0]
lt5 = [s for s in skill_ids if skill[s]["core"] < 5]
all3 = [s for s in skill_ids if all(skill[s]["core_d"][d] > 0 for d in (1, 2, 3))]
raw_zero = [s for s in skill_ids if raw_core[s] == 0]
raw_lt5 = [s for s in skill_ids if raw_core[s] < 5]
zero_core_and_uses = [s for s in zero if skill[s]["uses"] == 0]
lt5_with_uses = [s for s in lt5 if skill[s]["core"] + skill[s]["uses"] >= 5]

print("\n== 细则（练习口径：core，排除 kp 标错，在本章）==")
print("细则总数", len(skill_ids))
print("0 道主考题", len(zero), " 其中 uses 也为 0:", len(zero_core_and_uses))
print("<5 道主考题", len(lt5), " 加上 uses 后 >=5:", len(lt5_with_uses))
print("主考题三档都有", len(all3))
print("原始标签口径: 0 道", len(raw_zero), " <5 道", len(raw_lt5))

# 分布
buckets = Counter()
for s in skill_ids:
    c = skill[s]["core"]
    b = "0" if c == 0 else "1-4" if c < 5 else "5-9" if c < 10 else "10-19" if c < 20 else "20+"
    buckets[b] += 1
print("主考题数分布", dict(sorted(buckets.items())))

# 细则 × 难度 空格数
empty_cells = Counter()
for s in skill_ids:
    for d in (1, 2, 3):
        if skill[s]["core_d"][d] == 0:
            empty_cells[d] += 1
print("细则在某档没有主考题的个数（d1,d2,d3）", dict(empty_cells))
nonchoice0 = [s for s in skill_ids if skill[s]["core_nonchoice"] == 0]
print("没有一道非选择主考题的细则", len(nonchoice0))

few_nonchoice = [kp for kp, v in chapter.items() if v["nonchoice"] < 10]
print("\n章：填空+解答 <10 道", [(kp, chapter[kp]["name"], chapter[kp]["nonchoice"]) for kp in few_nonchoice])
print("章题数范围", min(v["total"] for v in chapter.values()), max(v["total"] for v in chapter.values()))
print("章 × 难度 最少的格", sorted(((v["d"][d], kp, d) for kp, v in chapter.items() for d in (1, 2, 3)))[:8])

# 每个章：没有主考题的细则
by_kp_zero = Counter(skill_kp[s] for s in zero)
by_kp_lt5 = Counter(skill_kp[s] for s in lt5)
print("\n各章 0 道主考题的细则数", dict(by_kp_zero.most_common()))
print("各章 <5 道主考题的细则数", dict(by_kp_lt5.most_common()))

json.dump(
    {
        "chapter": chapter,
        "skill": skill,
        "zero": zero,
        "lt5": lt5,
        "all3": all3,
        "raw_core": raw_core,
        "skill_names": {s["id"]: s["name"] for s in skill_rows},
        "kp_name": kp_name,
    },
    open(OUT, "w"),
    ensure_ascii=False,
    indent=1,
    default=dict,
)
