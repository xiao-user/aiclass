#!/usr/bin/env python3
"""从国家中小学智慧教育平台「同步课程」的公开章节目录，生成初中各科的知识点目录。

只存章节标题和层级（不存课文、插图、PDF），输出 apps/pad/assets/data/subjects/<科目>.json，
客户端和网关读同一份。数学不在这里：它用教研整理过的 knowledge_points.json / skill_graph.json。
说明见 docs/tech/multi-subject.md 第 2 节。只用标准库，运行：

    python3 -I tools/catalog/import_textbooks.py --cache <下载目录>     # 下载过的清单和目录不再下载
    python3 -I tools/catalog/import_textbooks.py --cache <下载目录> --survey   # 只列出每个条目怎么归类

下载的 JSON 是外来数据：只当数据读（json.loads），不执行；缓存目录单独放，不要放脚本。
"""

from __future__ import annotations

import argparse
import json
import re
import sys
import urllib.request
from dataclasses import dataclass, field
from datetime import date
from pathlib import Path
from typing import Any

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "apps" / "pad" / "assets" / "data" / "subjects"

INDEX_URL = (
    "https://s-file-1.ykt.cbern.com.cn/zxx/ndrs/national_lesson/teachingmaterials/version/"
    "data_version.json"
)
TREE_URL = "https://s-file-1.ykt.cbern.com.cn/zxx/ndrs/national_lesson/trees/{id}.json"
SOURCE = "国家中小学智慧教育平台·同步课程的教材章节目录（basic.smartedu.cn）"

# 科目：平台上的学科名、版本、知识点编号的前缀
SUBJECTS: dict[str, tuple[str, str, str]] = {
    "chinese": ("语文", "统编版", "cn"),
    "english": ("英语", "人教版", "en"),
    "physics": ("物理", "人教版", "ph"),
    "chemistry": ("化学", "人教版", "ch"),
    "biology": ("生物学", "人教版", "bio"),
    "history": ("历史", "统编版", "his"),
    "geography": ("地理", "人教版", "geo"),
    "morality": ("道德与法治", "统编版", "mor"),
}
GRADES = {"七年级": ("grade7", "七"), "八年级": ("grade8", "八"), "九年级": ("grade9", "九")}
TERMS = {"上册": ("a", "上"), "下册": ("b", "下"), "全一册": ("f", "全")}

# 不是知识的栏目：只显示，不出题（标题里含这些词）
DISPLAY_ONLY = (
    "写作",
    "口语交际",
    "综合性学习",
    "专题学习活动",
    "阅读综合实践",
    "整本书阅读",
    "名著导读",
    "课外古诗词诵读",
    "跨学科实践",
    "跨学科主题学习",
    "活动课",
    "实验活动",
    "项目式学习",
    "综合实践",
    "探究实践",
    "Project",
    "Reading Plus",
    "复习",
    "单元思考与行动",
)
# 只是分组的栏目：往下取它的子节点；它自己不显示
GROUPS = ("阅读",)
TASK = re.compile(r"^任务[一二三四五六七八九十]+")
# 开头的引言单元不算一章（只有一两页，没有可出题的知识）
INTRO = re.compile(r"^(绪言|绪论|序言|前言|致同学们|开学第一课)")
NUMBERED_UNIT = re.compile(
    r"^(第[一二三四五六七八九十百零\d]+(?:单元|章|部分)|(?:Starter\s+)?Unit\s*\d+|主题[一二三四五六七八九十]+)\s*(.*)$"
)
LESSON_NO = re.compile(
    r"^(?:第\s*[一二三四五六七八九十百零\d]+\s*(?:课|节|框)|课题\s*\d+|\d+\s*\*?)\s*"
)
# 生物学的「单元」下面还有「章」：章才是章级知识点（和数学、物理一样），节是细则
KP_DEPTH = {"biology": 2}


@dataclass
class Book:
    id: str
    title: str
    subject: str
    grade: str  # grade7 …
    grade_cn: str  # 七 …
    term: str  # a / b / f
    term_cn: str  # 上 / 下 / 全
    edition: str  # new（新教材）/ current（只有现行版）


@dataclass
class Skill:
    id: str
    kp: str
    name: str
    practice: bool
    group: str | None = None


@dataclass
class Point:
    id: str
    name: str
    grade: str
    chapter: str
    skills: list[Skill] = field(default_factory=list)


def fetch(url: str, cache: Path | None) -> Any:
    name = url.rsplit("/", 1)[-1]
    if "/trees/" in url:
        name = "tree-" + name
    path = cache / name if cache else None
    if path is not None and path.is_file():
        return json.loads(path.read_text("utf-8"))
    with urllib.request.urlopen(url, timeout=60) as response:  # noqa: S310 — 固定的 https 地址
        raw = response.read()
    if path is not None:
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(raw)
    return json.loads(raw.decode("utf-8"))


def tags(item: dict[str, Any]) -> dict[str, list[str]]:
    result: dict[str, list[str]] = {}
    for tag in item.get("tag_list") or []:
        result.setdefault(str(tag.get("tag_dimension_id")), []).append(str(tag.get("tag_name")))
    return result


def pick_books(items: list[dict[str, Any]]) -> list[Book]:
    """每科每册取新教材；没有新教材的册（九年级下册）取现行版。英语九年级新版只出了上册，现行的是全一册，
    两本内容重叠，只取新版上册。"""
    found: dict[tuple[str, str, str], list[tuple[str, dict[str, Any]]]] = {}
    for item in items:
        t = tags(item)
        if (t.get("zxxxd") or [""])[0] != "初中":
            continue
        name = (t.get("zxxxk") or [""])[0]
        subject = next((s for s, (n, _, _) in SUBJECTS.items() if n == name), None)
        if subject is None or (t.get("zxxbb") or [""])[0] != SUBJECTS[subject][1]:
            continue
        grade = (t.get("zxxnj") or [""])[0]
        term = (t.get("zxxcc") or [""])[0]
        if grade not in GRADES or term not in TERMS:
            continue
        status = (t.get("zxxxjjc") or [""])[0]
        if status == "旧教材":
            continue
        edition = "new" if status == "新教材" else "current"
        found.setdefault((subject, grade, term), []).append((edition, item))
    books: list[Book] = []
    for (subject, grade, term), options in sorted(found.items()):
        options.sort(key=lambda o: o[0] != "new")  # 新教材在前
        edition, item = options[0]
        if subject == "english" and grade == "九年级" and term == "全一册" and (
            (subject, grade, "上册") in found
        ):
            continue
        g, g_cn = GRADES[grade]
        tm, tm_cn = TERMS[term]
        books.append(Book(item["id"], item["title"], subject, g, g_cn, tm, tm_cn, edition))
    order = {"grade7": 0, "grade8": 1, "grade9": 2}
    term_order = {"a": 0, "f": 1, "b": 2}
    books.sort(key=lambda b: (b.subject, order[b.grade], term_order[b.term]))
    return books


def clean(title: str) -> str:
    return re.sub(r"\s+", " ", title.replace("　", " ")).strip()


def display_only(title: str) -> bool:
    return any(word in title for word in DISPLAY_ONLY)


def chapter_parts(title: str) -> tuple[str, str]:
    """「第一章 机械运动」→（第一章, 机械运动）；「Unit 1 You and Me」→（Unit 1, You and Me）。"""
    matched = NUMBERED_UNIT.match(title)
    if not matched:
        return "", title
    number, rest = matched[1].strip(), matched[2].strip()
    return number, rest


def lesson_name(title: str) -> str:
    """「第一节 长度和时间的测量」→「长度和时间的测量」；「3* 雨的四季」→「雨的四季」。"""
    name = LESSON_NO.sub("", title).strip()
    return name or title


def collect(node: dict[str, Any], group: str | None, out: list[tuple[str, bool, str | None]]) -> None:
    """一章下面的条目：分组栏目（阅读、任务一……）往下取；其余每个节点是一个细则，更深的课时不单列。"""
    for child in node.get("child_nodes") or []:
        title = clean(str(child.get("title") or ""))
        if not title:
            continue
        children = child.get("child_nodes") or []
        is_group = title in GROUPS or TASK.match(title) or (display_only(title) and children)
        if is_group and children:
            collect(child, title, out)
            continue
        practice = not display_only(title) and not (group and display_only(group))
        # 活动·探究单元里没有课文的任务（任务二、任务三……）是活动，不出题
        if TASK.match(title) and not children:
            practice = False
        out.append((title, practice, group))


def build(subject: str, books: list[Book], trees: dict[str, Any]) -> dict[str, Any]:
    _, edition_name, prefix = SUBJECTS[subject]
    points: list[Point] = []
    for book in books:
        roots = trees[book.id]
        chapters = [r for r in roots if isinstance(r, dict)] if isinstance(roots, list) else []
        for _ in range(KP_DEPTH.get(subject, 1) - 1):
            chapters = [c for r in chapters for c in (r.get("child_nodes") or [])]
        index = 0
        for root in chapters:
            title = clean(str(root.get("title") or ""))
            # 引言不算一章；跨学科主题学习、综合实践项目这类和章并列的活动也不算
            if not title or INTRO.match(title) or display_only(title):
                continue
            entries: list[tuple[str, bool, str | None]] = []
            collect(root, None, entries)
            if not entries:  # 没有分节的章：整章就是一个细则
                entries = [(chapter_parts(title)[1] or title, True, None)]
            index += 1
            kp_id = f"{prefix}{book.grade[-1]}{book.term}-{index}"
            number, rest = chapter_parts(title)
            # 章节名里第二段是"第几章"（客户端按空格切），英文的 Unit 1 用不换行空格连起来
            number_key = number.replace(" ", " ") if number else f"第{index}部分"
            name = rest or title
            # 语文的单元没有标题（"第一单元"、"第五单元 活动·探究"）：用前两篇课文当名字，学生认得出是哪个单元
            if subject == "chinese" and (not rest or "活动" in rest):
                lessons = [lesson_name(e) for e, practice, _ in entries if practice]
                if lessons:
                    name = "、".join(lessons[:2]) + ("等" if len(lessons) > 2 else "")
            chapter = f"{book.grade_cn}{book.term_cn} {number_key}" + (f" {rest}" if rest else "")
            point = Point(kp_id, name, book.grade, chapter)
            seen: set[str] = set()
            for n, (entry, practice, group) in enumerate(entries, start=1):
                skill_name = lesson_name(entry)
                if skill_name in seen:  # 同一章里重名的条目（"阅读综合实践"出现两次）只留一个
                    continue
                seen.add(skill_name)
                point.skills.append(Skill(f"{kp_id}.{n}", kp_id, skill_name, practice, group))
            points.append(point)
    return {
        "version": 1,
        "subject": subject,
        "edition": edition_name,
        "source": SOURCE,
        "fetchedAt": date.today().isoformat(),
        "note": "只有章节标题和层级，没有教研核对；一章 = 一个章级知识点，节 / 课 = 细则；"
        "practice 为 false 的条目只显示、不出题；同一科的章之间不写先后依赖（教材只给顺序）",
        "books": [
            {
                "id": b.id,
                "title": b.title,
                "grade": b.grade,
                "term": b.term,
                "edition": b.edition,
            }
            for b in books
        ],
        "points": [
            {
                "id": p.id,
                "name": p.name,
                "grade": p.grade,
                "chapter": p.chapter,
                "subject": subject,
            }
            for p in points
        ],
        "skills": [
            {
                "id": s.id,
                "kp": s.kp,
                "name": s.name,
                "practice": s.practice,
                **({"group": s.group} if s.group else {}),
            }
            for p in points
            for s in p.skills
        ],
    }


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("--cache", type=Path, help="下载缓存目录（外来数据，单独放）")
    parser.add_argument("--survey", action="store_true", help="只列出每个条目怎么归类，不写文件")
    args = parser.parse_args()

    index = fetch(INDEX_URL, args.cache)
    items: list[dict[str, Any]] = []
    for url in index["urls"]:
        items.extend(fetch(url, args.cache))
    books = pick_books(items)
    trees = {b.id: fetch(TREE_URL.format(id=b.id), args.cache) for b in books}

    by_subject: dict[str, list[Book]] = {}
    for book in books:
        by_subject.setdefault(book.subject, []).append(book)
    for subject in SUBJECTS:
        data = build(subject, by_subject.get(subject, []), trees)
        if args.survey:
            print(f"== {subject}: {len(data['books'])} 册 {len(data['points'])} 章 {len(data['skills'])} 条")
            kps = {p["id"]: p for p in data["points"]}
            current = None
            for s in data["skills"]:
                if s["kp"] != current:
                    current = s["kp"]
                    print(f"  [{current}] {kps[current]['chapter']}  ｜ {kps[current]['name']}")
                mark = "练" if s["practice"] else "··"
                print(f"      {mark} {s['name']}" + (f"  ({s['group']})" if s.get("group") else ""))
            continue
        OUT.mkdir(parents=True, exist_ok=True)
        path = OUT / f"{subject}.json"
        path.write_text(json.dumps(data, ensure_ascii=False, indent=1) + "\n", "utf-8")
        print(f"{path.relative_to(ROOT)}: {len(data['points'])} 章、{len(data['skills'])} 条")
    return 0


if __name__ == "__main__":
    sys.exit(main())
