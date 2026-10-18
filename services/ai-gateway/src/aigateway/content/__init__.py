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


@dataclass(frozen=True)
class SkillPoint:
    """细分知识点（skill_graph.json）：只给收尾按确认的误解选一个用，不参与学情。"""

    id: str
    kp: str
    name: str
    pitfalls: tuple[str, ...] = ()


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
def load_skill_points(content_dir: Path) -> tuple[SkillPoint, ...]:
    """细分知识点目录；文件不在（老的部署）时为空，收尾就不选细则，功能照常。"""
    path = content_dir / "skill_graph.json"
    if not path.exists():
        return ()
    data = json.loads(path.read_text("utf-8"))
    return tuple(
        SkillPoint(
            s["id"],
            s["kp"],
            s["name"],
            tuple(s.get("pitfalls", ())),
        )
        for s in data.get("skills", ())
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
