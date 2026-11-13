"""加载网关练习用的题库，和 PracticeService 完全同一条路径（只读）。"""

from __future__ import annotations

import json
from pathlib import Path

from aigateway.bank import load_bank_dir
from aigateway.bank.search import LocalQuestionBank
from aigateway.config import Settings
from aigateway.content import load_knowledge_points
from aigateway.practice import TAGS_FILE, PracticeService, load_skill_tags

SETTINGS = Settings(_env_file=None)


def load(blocked: frozenset[str] = frozenset()):
    bank = LocalQuestionBank(load_bank_dir(SETTINGS.bank_dir))
    points = load_knowledge_points(SETTINGS.content_dir)
    tags = load_skill_tags(SETTINGS.bank_dir / TAGS_FILE)
    service = PracticeService(bank, points, blocked=blocked, skill_tags=tags)
    return service, points, tags


def skills() -> list[dict]:
    data = json.loads((Path(SETTINGS.content_dir) / "skill_graph.json").read_text("utf-8"))
    return data["skills"]
