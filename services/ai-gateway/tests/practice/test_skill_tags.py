"""题库的细分知识点标签：读文件容错（没有文件、坏行都不影响运行），格式见 docs/tech/question-bank.md。"""

import json
import logging

from aigateway.config import Settings
from aigateway.practice import TAGS_FILE, SkillTag, load_skill_tags
from aigateway.practice.skill_tags import chapter_of


def write(path, *rows):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(
        "\n".join(
            row if isinstance(row, str) else json.dumps(row, ensure_ascii=False) for row in rows
        ),
        "utf-8",
    )
    return path


def test_the_chapter_is_whatever_comes_before_the_first_dot():
    assert chapter_of("m9a-circle.perpendicular-diameter") == "m9a-circle"
    assert chapter_of("m7a-rational") == "m7a-rational"  # 没有点：整个就是章
    assert (
        SkillTag("m8a-fraction.simplify", ("m8a-polynomial-mult.factor",)).chapter == "m8a-fraction"
    )


def test_good_rows_become_tags_keyed_by_problem_id(tmp_path):
    path = write(
        tmp_path / "skill_tags.jsonl",
        {"id": "p1", "core": "m9a-circle.chord", "uses": ["m9a-circle.arc"], "why": "垂径定理"},
        {"id": "p2", "core": "m9a-circle.arc"},  # 没有 uses、没有 why
        {"id": "p3", "core": "m9a-circle.arc", "uses": None},
    )
    tags = load_skill_tags(path)
    assert tags == {
        "p1": SkillTag("m9a-circle.chord", ("m9a-circle.arc",)),
        "p2": SkillTag("m9a-circle.arc", ()),
        "p3": SkillTag("m9a-circle.arc", ()),
    }


def test_uses_has_no_repeats_and_never_repeats_the_core(tmp_path):
    path = write(
        tmp_path / "skill_tags.jsonl",
        {
            "id": "p1",
            "core": "m9a-circle.chord",
            "uses": ["m9a-circle.arc", "m9a-circle.chord", "m9a-circle.arc", "m8a-triangle.area"],
        },
    )
    assert load_skill_tags(path)["p1"].uses == ("m9a-circle.arc", "m8a-triangle.area")


def test_no_file_means_no_tags(tmp_path):
    assert load_skill_tags(tmp_path / "nothing-here" / "skill_tags.jsonl") == {}


def test_a_directory_instead_of_a_file_is_not_an_error(tmp_path):
    (tmp_path / "skill_tags.jsonl").mkdir()
    assert load_skill_tags(tmp_path / "skill_tags.jsonl") == {}


def test_bad_rows_are_skipped_and_counted_but_do_not_stop_the_good_ones(tmp_path, caplog):
    path = write(
        tmp_path / "skill_tags.jsonl",
        {"id": "ok-1", "core": "m9a-circle.chord"},
        "{这不是 JSON",
        "",  # 空行不算坏行
        {"core": "m9a-circle.chord"},  # 缺 id
        {"id": "no-core"},  # 缺 core
        {"id": "no-dot", "core": "m9a-circle"},  # core 不是细则 id
        {"id": 7, "core": "m9a-circle.chord"},  # id 不是字符串
        {"id": "core-not-text", "core": ["m9a-circle.chord"]},
        ["not", "an", "object"],
        {"id": "ok-2", "core": "m8a-fraction.simplify", "uses": ["m8a-fraction.add", 3, None]},
    )
    with caplog.at_level(logging.WARNING, logger="aigateway.practice.skill_tags"):
        tags = load_skill_tags(path)
    assert set(tags) == {"ok-1", "ok-2"}
    assert tags["ok-2"].uses == ("m8a-fraction.add",)  # 不是字符串的 uses 项丢掉
    assert "skipped 7 malformed rows" in caplog.text


def test_the_default_location_is_the_tags_subfolder_of_the_bank(tmp_path):
    # 题库目录下的 *.jsonl 会被当成题目读，所以标签文件必须放在子目录里
    assert TAGS_FILE.parts == ("tags", "skill_tags.jsonl")
    assert Settings(_env_file=None).bank_dir.joinpath(TAGS_FILE).is_file()
