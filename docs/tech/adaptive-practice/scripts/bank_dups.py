"""阶段 1：题库里的重复题、换数题、同前缀题，以及能追溯到原卷的题（只读题库文件）。

用法（仓库根目录）：python3 docs/tech/adaptive-practice/scripts/bank_dups.py
"""

from __future__ import annotations

import collections
import json
import re
import unicodedata
from pathlib import Path

BANK = Path("services/ai-gateway/content/bank/cmm_math_junior.jsonl")
rows = [json.loads(line) for line in BANK.read_text("utf-8").splitlines() if line.strip()]


def norm(text: str) -> str:
    text = unicodedata.normalize("NFKC", text)
    return "".join(c for c in text if c.isalnum()).lower()


def groups(key) -> tuple[int, int]:
    found = collections.defaultdict(list)
    for r in rows:
        found[key(r)].append(r["id"])
    dup = [ids for ids in found.values() if len(ids) > 1]
    return len(dup), sum(len(ids) for ids in dup)


report = {
    "题数": len(rows),
    "题干 + 选项完全相同（组, 题）": groups(
        lambda r: norm(r["stem"]) + "|" + "|".join(norm(o["text"]) for o in r.get("options") or [])
    ),
    "题干相同（组, 题）": groups(lambda r: norm(r["stem"])),
    "题干只差数字（换数，组, 题）": groups(lambda r: re.sub(r"\d+", "#", norm(r["stem"]))),
    # policy.stem_key：一组里去重用的前 14 个字母数字
    "前 14 个字符相同（组, 题）": groups(
        lambda r: "".join([c for c in r["stem"] if c.isalnum()][:14]).lower()
    ),
}
origins = [r["source"].get("origin") for r in rows if r["source"].get("origin")]
report["带原卷出处的题"] = len(origins)
report["其中中考"] = sum("中考" in o for o in origins)
report["出处举例"] = collections.Counter(origins).most_common(5)
print(json.dumps(report, ensure_ascii=False, indent=1))
