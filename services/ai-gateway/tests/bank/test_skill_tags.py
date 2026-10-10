"""题库题的细分知识点标签（content/bank/tags/）：和题库、技能表对得上。

标签是 AI 逐题标出来的数据文件，这里只查结构，不判断标得对不对（规则和核对结果见 docs/tech/question-bank.md）：
- 每条的题 id 在题库里，技能 id 在 skill_graph.json（和客户端共用的内容文件）里
- 一个 core，0～2 个 uses，uses 不含 core、不重复；why 不超过 40 字
- 同一道题不会既在"已标"又在"没标"里；不要求题库里的每道题都有标签（重新导入新题后不该让测试变红）

用的是仓库里真实的数据文件；文件不在（比如只拉了代码）就跳过。
"""

import json
from collections import Counter
from pathlib import Path

import pytest

BANK_DIR = Path(__file__).parents[2] / "content" / "bank"
TAGS = BANK_DIR / "tags" / "skill_tags.jsonl"
SKIPPED = BANK_DIR / "tags" / "skill_tags_skipped.jsonl"
BANK = BANK_DIR / "cmm_math_junior.jsonl"


def read_lines(path: Path) -> list[dict]:
    if not path.is_file():
        pytest.skip(f"{path.name} 不在")
    return [json.loads(line) for line in path.read_text("utf-8").splitlines() if line.strip()]


@pytest.fixture(scope="module")
def tags() -> list[dict]:
    return read_lines(TAGS)


@pytest.fixture(scope="module")
def skipped() -> list[dict]:
    return read_lines(SKIPPED)


@pytest.fixture(scope="module")
def problem_ids() -> set[str]:
    return {record["id"] for record in read_lines(BANK)}


@pytest.fixture
def skill_ids(content_dir: Path) -> set[str]:
    path = content_dir / "skill_graph.json"
    if not path.is_file():
        pytest.skip("skill_graph.json 不在")
    return {skill["id"] for skill in json.loads(path.read_text("utf-8"))["skills"]}


def test_every_tag_points_at_a_real_problem_and_real_skills(tags, problem_ids, skill_ids):
    for tag in tags:
        assert tag["id"] in problem_ids, tag["id"]
        assert tag["core"] in skill_ids, (tag["id"], tag["core"])
        for use in tag["uses"]:
            assert use in skill_ids, (tag["id"], use)


def test_one_core_at_most_two_uses_and_a_short_reason(tags):
    for tag in tags:
        assert set(tag) == {"id", "core", "uses", "why"}, tag["id"]
        assert len(tag["uses"]) <= 2, tag["id"]
        assert tag["core"] not in tag["uses"], tag["id"]
        assert len(set(tag["uses"])) == len(tag["uses"]), tag["id"]
        assert 0 < len(tag["why"]) <= 40, tag["id"]


def test_a_problem_appears_once_and_never_both_tagged_and_skipped(tags, skipped, problem_ids):
    tagged = Counter(tag["id"] for tag in tags)
    left_out = Counter(item["id"] for item in skipped)
    assert [i for i, n in tagged.items() if n > 1] == []
    assert [i for i, n in left_out.items() if n > 1] == []
    assert set(tagged) & set(left_out) == set()
    assert set(left_out) <= problem_ids
    assert all(item["reason"].strip() for item in skipped)
