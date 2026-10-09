"""读取与客户端共用的内容文件（apps/pad/assets/data/）：示例题讲题脚本、知识点目录。"""

from __future__ import annotations

import json
from dataclasses import dataclass
from functools import lru_cache
from pathlib import Path

from ..protocol.problem import Problem
from ..tutor.script import TutorScript


@dataclass(frozen=True)
class ScriptedProblem:
    """带教研讲题脚本的题目（题库中的一条）。"""

    problem: Problem
    script: TutorScript


@dataclass(frozen=True)
class KnowledgePoint:
    id: str
    name: str
    grade: str | None = None
    chapter: str | None = None
    prerequisites: tuple[str, ...] = ()  # 前置知识点的 id（练习的推题要沿着它往回追）


@lru_cache(maxsize=4)
def load_scripted_problems(content_dir: Path) -> tuple[ScriptedProblem, ...]:
    data = json.loads((content_dir / "demo_tutor_scripts.json").read_text("utf-8"))
    return tuple(
        ScriptedProblem(
            Problem.model_validate(item["problem"]), TutorScript.from_json(item["tutor"])
        )
        for item in data["problems"]
    )


@lru_cache(maxsize=4)
def load_knowledge_points(content_dir: Path) -> tuple[KnowledgePoint, ...]:
    data = json.loads((content_dir / "knowledge_points.json").read_text("utf-8"))
    return tuple(
        KnowledgePoint(
            p["id"],
            p["name"],
            p.get("grade"),
            p.get("chapter"),
            tuple(p.get("prerequisiteIds", ())),
        )
        for p in data["points"]
    )
