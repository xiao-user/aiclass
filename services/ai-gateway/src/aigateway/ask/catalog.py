"""知识点目录：章级知识点（knowledge_points.json）+ 细分知识点（skill_graph.json），和客户端是同一份文件。

答疑 Agent 用它定位学生问的是哪个知识点、看这个细则的说明和常见易错、沿着前置关系找最弱的前置
（docs/tech/ask-agent.md 第 6 节）。只读，按内容目录缓存。
"""

from __future__ import annotations

import json
from collections.abc import Iterable
from dataclasses import dataclass
from functools import cached_property, lru_cache
from pathlib import Path

from ..protocol.tutor import KnowledgeState

# 和客户端 MasteryModel.weakMastery、讲题背景的"薄弱"同一条线：证据 ≥ 2 次、掌握度 < 60%
WEAK_MASTERY = 0.6
WEAK_EVIDENCE = 2


@dataclass(frozen=True)
class Chapter:
    id: str
    name: str
    term: str  # 七上、七下……
    prerequisites: tuple[str, ...]


@dataclass(frozen=True)
class SkillPoint:
    id: str  # <章的编号>.<英文名>
    kp: str
    name: str
    definition: str
    pitfalls: tuple[str, ...]
    examples: tuple[str, ...]
    requires: tuple[str, ...]
    confused: tuple[str, ...]

    @property
    def short_id(self) -> str:
        return self.id.split(".", 1)[1]


class Catalog:
    def __init__(self, chapters: Iterable[Chapter], skills: Iterable[SkillPoint]) -> None:
        self.chapters = {c.id: c for c in chapters}
        self.skills = {s.id: s for s in skills}

    @staticmethod
    @lru_cache(maxsize=4)
    def load(content_dir: Path) -> Catalog:
        points = json.loads((content_dir / "knowledge_points.json").read_text("utf-8"))["points"]
        skills = json.loads((content_dir / "skill_graph.json").read_text("utf-8"))["skills"]
        return Catalog(
            (
                Chapter(
                    p["id"],
                    p["name"],
                    str(p.get("chapter") or "").split(" ")[0],
                    tuple(p.get("prerequisiteIds") or ()),
                )
                for p in points
            ),
            (
                SkillPoint(
                    s["id"],
                    s["kp"],
                    s["name"],
                    s.get("definition", ""),
                    tuple(s.get("pitfalls") or ()),
                    tuple(s.get("examples") or ()),
                    tuple(s.get("requires") or ()),
                    tuple(s.get("confusedWith") or ()),
                )
                for s in skills
            ),
        )

    def problems(self) -> list[str]:
        """两份文件对不上的地方（启动时检查；有就不开放答疑）。"""
        out = [
            f"{s.id}: unknown chapter {s.kp}"
            for s in self.skills.values()
            if s.kp not in self.chapters
        ]
        out += [
            f"{s.id}: unknown skill {ref}"
            for s in self.skills.values()
            for ref in (*s.requires, *s.confused)
            if ref not in self.skills
        ]
        out += [
            f"{c.id}: unknown prerequisite {p}"
            for c in self.chapters.values()
            for p in c.prerequisites
            if p not in self.chapters
        ]
        return out

    # ------------------------------------------------------------ 查找

    def skills_of(self, kp: str) -> list[SkillPoint]:
        return [s for s in self.skills.values() if s.kp == kp]

    def resolve(self, kp: str | None, skill: str | None) -> tuple[str | None, str | None]:
        """模型写的焦点 → 目录里的编号。细则可以写完整编号，也可以写章内的短编号；对不上的当没写。"""
        kp = (kp or "").strip() or None
        skill = (skill or "").strip() or None
        found = None
        if skill is not None:
            found = self.skills.get(skill)
            if found is None and kp is not None:
                found = self.skills.get(f"{kp}.{skill}")
            if found is not None and kp is not None and found.kp != kp and kp in self.chapters:
                found = None  # 细则不属于写的那一章：以章为准
        if found is not None:
            return found.kp, found.id
        return (kp if kp in self.chapters else None), None

    def ancestors(self, kp: str) -> list[str]:
        """全部前置（一路往回追），编号排序；目录里万一有环也不会死循环。"""
        seen: set[str] = set()
        stack = list(self.chapters[kp].prerequisites) if kp in self.chapters else []
        while stack:
            node = stack.pop()
            if node == kp or node in seen or node not in self.chapters:
                continue
            seen.add(node)
            stack.extend(self.chapters[node].prerequisites)
        return sorted(seen)

    def weakest_prerequisite(self, kp: str, states: dict[str, KnowledgeState]) -> str | None:
        """卡点：有证据证明偏弱的前置里最弱的那个；一样弱时取编号靠前的（同客户端 KpGraph.weakAncestor）。"""
        weakest, lowest = None, float("inf")
        for node in self.ancestors(kp):
            state = states.get(node)
            if state is None or state.evidence_count < WEAK_EVIDENCE:
                continue
            if state.mastery < WEAK_MASTERY and state.mastery < lowest:
                weakest, lowest = node, state.mastery
        return weakest

    # ------------------------------------------------------------ 给模型看

    @cached_property
    def outline(self) -> str:
        """整张目录：每行一章，后面是它的细则（短编号 + 名字）。每一轮都一样，能命中输入缓存。"""
        lines = []
        for chapter in self.chapters.values():
            skills = "｜".join(f"{s.short_id} {s.name}" for s in self.skills_of(chapter.id))
            term = f"（{chapter.term}）" if chapter.term else ""
            lines.append(f"{chapter.id} {chapter.name}{term}：{skills}")
        return "\n".join(lines)

    def name(self, node: str) -> str:
        if node in self.chapters:
            return self.chapters[node].name
        if node in self.skills:
            return self.skills[node].name
        return node

    def detail(self, skill_id: str) -> str:
        """一个细则的详情：说明、常见易错、例子、先学、易混，和同一章的其他细则。"""
        skill = self.skills[skill_id]
        chapter = self.chapters.get(skill.kp)
        others = "、".join(s.name for s in self.skills_of(skill.kp) if s.id != skill.id)
        parts = [
            f"{skill.id} {skill.name}（{chapter.name if chapter else skill.kp}）：{skill.definition}",
            "常见易错：" + ("；".join(skill.pitfalls) or "（没有记录）"),
        ]
        if skill.examples:
            parts.append("例子（只是题型）：" + "；".join(skill.examples))
        if skill.requires:
            parts.append("先学：" + "、".join(f"{r} {self.name(r)}" for r in skill.requires))
        if skill.confused:
            parts.append("容易混淆：" + "、".join(f"{r} {self.name(r)}" for r in skill.confused))
        if others:
            parts.append("同一章的其他细则：" + others)
        return "\n".join(parts)
