"""题库的细分知识点标签：每道题 1 个主要考的细则（core）和 0～2 个解答里用到的细则（uses）。

数据在 `content/bank/tags/skill_tags.jsonl`（格式和来历见 docs/tech/question-bank.md「细分知识点标签」）。
只有「练这个细则」用它；文件不存在、某一行坏了都不影响运行，退化成按整章选题。
"""

from __future__ import annotations

import json
import logging
from dataclasses import dataclass
from pathlib import Path

log = logging.getLogger(__name__)

# 相对于题库目录（settings.bank_dir）
TAGS_FILE = Path("tags") / "skill_tags.jsonl"


def chapter_of(skill: str) -> str:
    """细则 id 是 `<章级知识点 id>.<英文名>`，点号前面就是它所在的章。"""
    return skill.split(".", 1)[0]


@dataclass(frozen=True)
class SkillTag:
    core: str
    uses: tuple[str, ...] = ()

    @property
    def chapter(self) -> str:
        """主要考的细则所在的章级知识点。"""
        return chapter_of(self.core)


def load_skill_tags(path: Path) -> dict[str, SkillTag]:
    """题号 → 标签。没有这个文件就是空表；坏的行跳过（数一数，记一条日志）。"""
    if not path.is_file():
        return {}
    tags: dict[str, SkillTag] = {}
    bad = 0
    try:
        lines = path.read_text("utf-8").splitlines()
    except OSError as error:
        log.warning("could not read %s: %s", path, error)
        return {}
    for line in lines:
        if not line.strip():
            continue
        try:
            row = json.loads(line)
            problem_id, core = row["id"], row["core"]
            uses = row.get("uses") or []
            if not (isinstance(problem_id, str) and isinstance(core, str) and "." in core):
                raise ValueError("bad id or core")
            tags[problem_id] = SkillTag(
                core, tuple(u for u in dict.fromkeys(uses) if isinstance(u, str) and u != core)
            )
        except (ValueError, KeyError, TypeError):
            bad += 1
    if bad:
        log.warning("skipped %d malformed rows in %s", bad, path)
    return tags
