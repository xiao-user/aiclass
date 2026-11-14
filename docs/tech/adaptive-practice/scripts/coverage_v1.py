"""第一版逐题模式覆盖哪些细则（adaptive-practice.md 12.3）：每个细则有几组题、够不够、缺几组。

用网关自己的 AdaptivePolicy（和线上同一条规则：core + uses、去掉错标的和超出年级的、按「同一组」去重），
超出年级按"学生年级 = 这一章的年级"算。题不够的细则交给 AI 补题（ai-item-generation.md）。

在 services/ai-gateway 下运行：
    uv run --no-sync python ../../docs/tech/adaptive-practice/scripts/coverage_v1.py <输出.json>
"""

from __future__ import annotations

import json
import sys
from collections import defaultdict
from pathlib import Path

from aigateway.bank import load_bank_dir
from aigateway.bank.search import LocalQuestionBank
from aigateway.config import Settings
from aigateway.content import load_knowledge_points
from aigateway.practice import TAGS_FILE, PracticeService, load_skill_tags
from aigateway.practice.adaptive import MIN_GROUPS


def main(out: Path) -> None:
    settings = Settings(_env_file=None)
    bank = LocalQuestionBank(load_bank_dir(settings.bank_dir))
    service = PracticeService(
        bank,
        load_knowledge_points(settings.content_dir),
        skill_tags=load_skill_tags(settings.bank_dir / TAGS_FILE),
    )
    policy = service._adaptive  # noqa: SLF001 — 统计脚本，直接用线上那一份
    skills = json.loads((settings.content_dir / "skill_graph.json").read_text("utf-8"))["skills"]

    rows = []
    for skill in skills:
        kp = skill["kp"]
        ceiling = policy.graph.grade_rank(kp) if kp in policy.graph else 2
        items = [
            i
            for i in policy.by_skill.get(skill["id"], ())
            if i.required is None or i.required <= ceiling
        ]
        groups = len({policy.group_of(i.id) for i in items})
        rows.append(
            {
                "id": skill["id"],
                "kp": kp,
                "name": skill["name"],
                "problems": len(items),
                "groups": groups,
                "supported": groups >= MIN_GROUPS,
                "missing": max(0, MIN_GROUPS - groups),
            }
        )

    by_kp: dict[str, list[dict]] = defaultdict(list)
    for row in rows:
        by_kp[row["kp"]].append(row)
    chapters = [
        {
            "kp": kp,
            "skills": len(group),
            "supported": sum(r["supported"] for r in group),
            "missingGroups": sum(r["missing"] for r in group),
        }
        for kp, group in by_kp.items()
    ]
    chapters.sort(key=lambda c: (c["supported"] / c["skills"], -c["missingGroups"]))
    summary = {
        "说明": "第一版逐题模式的覆盖（门槛：至少 10 组，按这一章的年级去掉超出年级的题）；由 scripts/coverage_v1.py 生成",
        "skills": len(rows),
        "supported": sum(r["supported"] for r in rows),
        "unsupported": sum(not r["supported"] for r in rows),
        "empty": sum(r["groups"] == 0 for r in rows),
        "supportedByGrade": {
            grade: len(service.supported_skills(grade)) for grade in ("grade7", "grade8", "grade9")
        },
    }
    out.write_text(
        json.dumps(
            {
                "summary": summary,
                "chapters": chapters,
                "unsupported": sorted(
                    (r for r in rows if not r["supported"]), key=lambda r: (-r["missing"], r["id"])
                ),
                "supported": sorted((r for r in rows if r["supported"]), key=lambda r: r["id"]),
            },
            ensure_ascii=False,
            indent=1,
        )
        + "\n",
        "utf-8",
    )
    print(json.dumps(summary, ensure_ascii=False), flush=True)
    for c in chapters[:8]:
        print(c, flush=True)


if __name__ == "__main__":
    main(Path(sys.argv[1]))
