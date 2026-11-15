"""读取与客户端共用的内容文件（apps/pad/assets/data/）：示例题讲题脚本、知识点目录、别的科目的目录。"""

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


# ---------------------------------------------------------------- 别的科目（docs/tech/multi-subject.md）

SUBJECTS_DIR = "subjects"


@dataclass(frozen=True)
class SubjectSkill:
    """别的科目的细则：一课、一节。practice 为 False 的（写作、综合性学习这类）只显示、不出题。"""

    id: str
    kp: str
    name: str
    practice: bool = True
    group: str | None = None  # 语文的栏目（阅读、课外古诗词诵读……）；别的科目没有


@dataclass(frozen=True)
class SubjectBook:
    grade: str
    term: str  # a 上册、b 下册、f 全一册
    title: str  # 「初中语文统编版七年级上册」


@dataclass(frozen=True)
class SubjectCatalog:
    """一科的目录（apps/pad/assets/data/subjects/<科目>.json）：章 = 章级知识点，节 / 课 = 细则；章之间没有先后依赖。"""

    subject: str
    edition: str  # 人教版、统编版
    books: tuple[SubjectBook, ...]
    points: tuple[KnowledgePoint, ...]
    skills: tuple[SubjectSkill, ...]

    def book_of(self, point: KnowledgePoint) -> SubjectBook | None:
        """这一章在哪一册：知识点编号里带着年级和册（`cn7a-1` 是七年级上册）。"""
        term = point.id.split("-", 1)[0][-1:]
        return next((b for b in self.books if b.grade == point.grade and b.term == term), None)


def _book_title(title: str) -> str:
    return title.removeprefix("新教材-").replace(" ", "").strip()


@lru_cache(maxsize=4)
def load_subject_catalogs(content_dir: Path) -> tuple[SubjectCatalog, ...]:
    """数学之外各科的目录；目录不在（老的部署）就是空，别的科目没有按需出题，数学照常。"""
    directory = content_dir / SUBJECTS_DIR
    if not directory.is_dir():
        return ()
    catalogs: list[SubjectCatalog] = []
    for path in sorted(directory.glob("*.json")):
        data = json.loads(path.read_text("utf-8"))
        catalogs.append(
            SubjectCatalog(
                subject=data["subject"],
                edition=data.get("edition", ""),
                books=tuple(
                    SubjectBook(b["grade"], b["term"], _book_title(b["title"]))
                    for b in data.get("books", ())
                ),
                points=tuple(
                    KnowledgePoint(p["id"], p["name"], p.get("grade"), p.get("chapter"))
                    for p in data["points"]
                ),
                skills=tuple(
                    SubjectSkill(
                        s["id"], s["kp"], s["name"], bool(s.get("practice", True)), s.get("group")
                    )
                    for s in data.get("skills", ())
                ),
            )
        )
    return tuple(catalogs)
