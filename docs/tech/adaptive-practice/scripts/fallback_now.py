"""阶段 1：现在的兜底率和选题耗时（只读题库，复用 docs/tech/ai-item-generation/scripts/simulate.py 的模拟学生）。

兜底的三种（按一道被选中的题算）：
- 偏离目标难度：难度档不是离 b* = θ̂ − 0.85（挑战 +0.9）最近的那一档
- 整章补位：「练这个细则」里，这道题既不是主要考它（core）也没用到它（uses）
- 没有细则题：「练这个细则」整组退回整章（响应里没有 skill）

用法（在 services/ai-gateway 下；模拟学生的代码在 ai-item-generation 的脚本目录里）：
  PYTHONPATH=../../docs/tech/ai-item-generation/scripts uv run --no-sync \
    python ../../docs/tech/adaptive-practice/scripts/fallback_now.py /tmp/fallback_now.json
2026-11-13 的结果在 ../results/fallback_now-2026-11-13.json（工作区含另一会话未提交的"不推超出年级的题"）。
"""

from __future__ import annotations

import json
import statistics
import sys
import time
from collections import Counter

OUT = sys.argv[1]
sys.argv = [sys.argv[0], OUT + ".unused"]  # simulate.py 在导入时读 sys.argv[1]
import simulate as S  # noqa: E402

timings: list[float] = []
_orig_recommend = S.service.recommend


def timed(req):
    t0 = time.perf_counter()
    out = _orig_recommend(req)
    timings.append((time.perf_counter() - t0) * 1000)
    return out


S.service.recommend = timed  # type: ignore[method-assign]


def rate(n: int, d: int) -> float:
    return round(n / d, 3) if d else 0.0


result: dict = {}

# ---- 场景 1：连续练同一细则（每组 6 题），前 1 / 3 / 10 组
s1 = S.skill_repeat(0.0, max_sets=10)
for upto in (1, 3, 10):
    items = chapter = off = sets = noskill = 0
    by_level = {}
    for level in S.LEVELS:
        li = lc = lo = 0
        for s in S.skill_rows:
            for r in s1[(s["id"], level)][:upto]:
                if r.get("empty"):
                    continue
                sets += 1
                noskill += not r.get("skill")
                li += r["size"]
                lc += r.get("chapter", 0)
                lo += r.get("off", 0)
        by_level[level] = {"整章补位": rate(lc, li), "偏离难度": rate(lo, li)}
        items += li
        chapter += lc
        off += lo
    result[f"细则·前{upto}组"] = {
        "题数": items,
        "整章补位占比": rate(chapter, items),
        "偏离目标难度占比": rate(off, items),
        "整组没有细则题的组占比": rate(noskill, sets),
        "按学生": by_level,
    }

# ---- 场景 2：连续练同一章，前 1 / 3 / 10 组
s2 = S.chapter_repeat(0.0, max_sets=10)
for upto in (1, 3, 10):
    items = off = far = 0
    by_level = {}
    for level in S.LEVELS:
        li = lo = 0
        for p in S.points:
            for r in s2[(p.id, level)][:upto]:
                if r.get("empty"):
                    continue
                li += r["size"]
                lo += r["off"]
                far += r["far"]
        by_level[level] = rate(lo, li)
        items += li
        off += lo
    result[f"整章·前{upto}组"] = {
        "题数": items,
        "偏离目标难度占比": rate(off, items),
        "偏离两档占比": rate(far, items),
        "按学生": by_level,
    }

# ---- 场景 3：每天一组为你推荐，60 天
s3 = S.mixed_daily(0.0, days=60)
items = off = 0
cells: Counter[str] = Counter()
per = {}
for key, rows in s3.items():
    rows = [r for r in rows if not r.get("diagnostic") and not r.get("empty")]
    li = sum(r["size"] for r in rows)
    lo = sum(r["off"] for r in rows)
    per[f"{key[0]}-{key[1]}"] = rate(lo, li)
    items += li
    off += lo
    for r in rows:
        cells.update(r.get("cells", {}))
result["为你推荐·60天"] = {
    "题数": items,
    "偏离目标难度占比": rate(off, items),
    "按年级和学生": per,
    "最常缺的格": cells.most_common(8),
}

timings.sort()
result["选题耗时ms"] = {
    "次数": len(timings),
    "P50": round(statistics.median(timings), 2),
    "P95": round(timings[int(0.95 * (len(timings) - 1))], 2),
    "P99": round(timings[int(0.99 * (len(timings) - 1))], 2),
    "最大": round(timings[-1], 2),
    "说明": "进程内直接调 PracticeService.recommend（含缺口日志），不含 HTTP；本机 Mac，不是低配设备",
}
json.dump(result, open(OUT, "w"), ensure_ascii=False, indent=1)
print(json.dumps(result, ensure_ascii=False, indent=1))
