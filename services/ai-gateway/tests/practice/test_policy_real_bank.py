"""用真实题库验证三种学生的推题（模拟时的三个场景，docs/product/04-learning-system.md 5.6）。

只断言结构（谁出现、谁不出现、答对率区间），不断言具体题号：题库重新导入后题号可能变。
"""

import json

import pytest

from aigateway.bank import load_bank_dir
from aigateway.bank.search import LocalQuestionBank
from aigateway.config import Settings
from aigateway.content import load_knowledge_points
from aigateway.practice import TAGS_FILE, PracticeService, load_skill_tags
from aigateway.protocol.base import Grade
from aigateway.protocol.practice import MasteryItem, RecommendRequest


@pytest.fixture(scope="module")
def practice():
    settings = Settings(_env_file=None)
    bank = LocalQuestionBank(load_bank_dir(settings.bank_dir))
    return PracticeService(
        bank,
        load_knowledge_points(settings.content_dir),
        skill_tags=load_skill_tags(settings.bank_dir / TAGS_FILE),
    )


def ask(practice, grade, mastery=(), due=(), kinds=("mixed",), **options):
    request = RecommendRequest(
        grade=grade,
        mastery=[MasteryItem(kp=kp, theta=t, n=n) for kp, (t, n) in dict(mastery).items()],
        due=list(due),
        kinds=list(kinds),
        **options,
    )
    return practice.recommend(request)


def test_the_bank_is_big_enough_to_recommend_from(practice):
    assert len(practice) > 2500
    stats = {s.kp: s for s in practice.kp_stats()}
    assert len(stats) == 31 and all(s.total >= 30 for s in stats.values())


def test_a_new_seventh_grader_gets_a_diagnostic_across_the_seventh_grade_chapters(practice):
    (pset,) = ask(practice, Grade.grade7)
    assert pset.kind == "diagnostic" and 4 <= len(pset.problems) <= 6
    kps = [p.focus_kp for p in pset.problems]
    assert len(set(kps)) == len(kps) and all(kp.startswith(("m7a", "m7b")) for kp in kps)
    assert len({p.id for p in pset.problems}) == len(pset.problems)


def test_a_ninth_grader_with_a_weak_foundation_gets_it_fixed_first(practice):
    mastery = {
        "m9a-quadratic-eq": (1.5, 8),
        "m8a-polynomial-mult": (-0.2, 6),
        "m9a-quadratic-function": (0.5, 5),
        "m8b-radical": (0.9, 4),
        "m8b-linear-function": (1.1, 5),
        "m9a-rotation": (-0.6, 3),
        "m7a-rational-ops": (2.0, 9),
    }
    (pset,) = ask(practice, Grade.grade9, mastery, due=["m8b-radical", "m7a-rational-ops"])
    focus = {p.focus_kp for p in pset.problems if p.role in ("focus", "prerequisite")}
    # 因式分解是一元二次方程和二次函数的地基：必须在里面；旋转（35%）和它不相干，也是弱点
    assert "m8a-polynomial-mult" in focus and "m9a-rotation" in focus
    review = {p.focus_kp for p in pset.problems if p.role == "review"}
    assert review == {"m8b-radical", "m7a-rational-ops"}
    assert any(p.role == "challenge" for p in pset.problems)
    assert 0.6 <= pset.predicted_success <= 0.85
    assert len(pset.problems) == 8 and len({p.id for p in pset.problems}) == 8


def test_chapter_practice_finds_a_weak_foundation_across_the_added_cross_chapter_edges(practice):
    # 圆 ← 勾股定理 ← 二次根式 ← 整式的乘法与因式分解：后两段是补齐章级图时加的
    mastery = {"m8a-polynomial-mult": (-0.6, 6), "m9a-circle": (0.2, 4)}
    (pset,) = ask(practice, Grade.grade9, mastery, kinds=("chapter",), kp="m9a-circle", size=5)
    assert {p.focus_kp for p in pset.problems} == {"m9a-circle"}
    prerequisite = [r for r in pset.reasons if r.code == "prerequisite"]
    assert [(r.kp, r.other_kp) for r in prerequisite] == [("m8a-polynomial-mult", "m9a-circle")]


def test_an_eighth_grader_is_not_sent_ahead_to_ninth_grade_chapters(practice):
    mastery = {
        "m8a-triangle": (1.6, 10),
        "m8a-congruent": (1.4, 9),
        "m7b-parallel-lines": (1.8, 8),
        "m8a-polynomial-mult": (1.2, 7),
        "m8a-fraction": (0.2, 4),
        "m7a-rational": (2.2, 10),
    }
    sets = ask(practice, Grade.grade8, mastery, kinds=("mixed", "challenge"))
    assert sets
    for pset in sets:
        assert not any(p.focus_kp.startswith("m9") for p in pset.problems)
    assert sets[0].problems[0].focus_kp == "m8a-fraction"  # 分式 55% 是已知弱点
    assert 0.6 <= sets[0].predicted_success <= 0.85


def test_chapter_practice_gives_a_set_for_every_point(practice):
    for stat in practice.kp_stats():
        (pset,) = ask(practice, Grade.grade9, kinds=("chapter",), kp=stat.kp, size=5)
        assert pset.kind == "chapter" and 1 <= len(pset.problems) <= 5
        assert {p.focus_kp for p in pset.problems} == {stat.kp}


# ---------------------------------------------------------------- 练这个细则（真题库 + 真标签）


@pytest.fixture(scope="module")
def skills():
    """技能表里的 285 个细分知识点：细则 id → 所在章。"""
    settings = Settings(_env_file=None)
    rows = json.loads((settings.content_dir / "skill_graph.json").read_text("utf-8"))["skills"]
    return {row["id"]: row["kp"] for row in rows}


@pytest.fixture(scope="module")
def tier_of(practice, skills):
    """(细则, 题号) → 0 主要考它、1 解答里用到它、2 其余；标错章的题是 None（不参与细则练习）。"""
    items = {it.id: it for it in practice._items}

    def tier(skill: str, problem_id: str) -> int | None:
        it = items[problem_id]
        if it.mistagged:
            return None
        return 0 if it.core == skill else 1 if skill in it.uses else 2

    return tier


def skill_set(practice, skill, *, size=6, grade=Grade.grade9, **options):
    chapter = skill.split(".", 1)[0]
    return ask(practice, grade, kinds=("chapter",), kp=chapter, skill=skill, size=size, **options)


def tagged_count(practice, skill):
    """这个细则在这一章里有多少道可用的题标着它（主要考的 + 用到的）。"""
    chapter = skill.split(".", 1)[0]
    return sum(
        1
        for it in practice._items
        if chapter in it.kps and not it.mistagged and (it.core == skill or skill in it.uses)
    )


def test_most_skills_have_tagged_problems_and_the_wrong_chapter_ones_are_rehomed(practice, skills):
    # 标签文件没读到的话，下面所有细则都会退成整章；这里先确认它真的读进来了
    tagged = [s for s in skills if tagged_count(practice, s)]
    assert len(skills) == 285 and len(tagged) > 200
    # 题库 kp 标错的题（2026-11-12 起）按标签归到 core 所在的章，参加「练这个细则」，不再搁着
    assert len(practice._rehomed) >= 150
    assert not any(it.mistagged for it in practice._items)
    moved = [it for it in practice._items if it.id in practice._rehomed]
    assert all(it.core is not None and it.kps[0] == it.core.split(".")[0] for it in moved)


def test_a_skill_with_plenty_of_problems_gives_a_set_that_is_all_about_it(practice, tier_of):
    skill = "m9a-circle.perpendicular-diameter"  # 主要考它的 48 道、用到它的 18 道
    (pset,) = skill_set(practice, skill)
    assert pset.kind == "chapter" and pset.skill == skill and pset.skill_matched == 6
    assert len(pset.problems) == 6 and {p.focus_kp for p in pset.problems} == {"m9a-circle"}
    assert [tier_of(skill, p.id) for p in pset.problems] == [0] * 6
    # 没有作答记录的九年级学生：这一章是 40%，没练过，所以没有"地基不牢"的提示
    assert [r.model_dump(exclude_none=True) for r in pset.reasons] == [
        {"code": "skill", "kp": "m9a-circle", "skill": skill, "mastery": 40}
    ]


def test_a_skill_set_does_not_repeat_what_was_just_done_and_a_new_seed_changes_it(practice):
    skill = "m9a-circle.perpendicular-diameter"
    (first,) = skill_set(practice, skill)
    (again,) = skill_set(practice, skill)
    assert first == again
    (next_group,) = skill_set(practice, skill, seen=[p.id for p in first.problems])
    assert next_group.skill_matched == 6
    assert not {p.id for p in first.problems} & {p.id for p in next_group.problems}
    (other,) = skill_set(practice, skill, seed=1)
    assert [p.id for p in other.problems] != [p.id for p in first.problems]


def test_a_skill_nothing_is_tagged_with_falls_back_to_the_chapter_and_says_so(practice, skills):
    nothing = sorted(s for s in skills if not tagged_count(practice, s))
    if not nothing:
        pytest.skip("每个细则都有题标着了，没有可退回整章的细则")
    for skill in nothing[:5]:
        chapter = skills[skill]
        (pset,) = skill_set(practice, skill)
        assert pset.skill is None and pset.skill_matched == 0, skill
        assert {p.focus_kp for p in pset.problems} == {chapter} and 1 <= len(pset.problems) <= 6
        assert all(r.code != "skill" for r in pset.reasons)


def test_a_skill_that_is_only_used_never_the_main_point_still_gets_a_set(practice, skills):
    chapter_items = lambda s: [it for it in practice._items if skills[s] in it.kps]  # noqa: E731
    used_only = sorted(
        s
        for s in skills
        if tagged_count(practice, s) and not any(it.core == s for it in chapter_items(s))
    )
    if not used_only:
        pytest.skip("没有只被用到、从来不是主要考点的细则")
    skill = used_only[0]
    (pset,) = skill_set(practice, skill)
    assert pset.skill == skill and 1 <= pset.skill_matched <= tagged_count(practice, skill)


def test_every_skill_in_the_skill_table_gets_an_honest_set(practice, skills, tier_of):
    """285 个细则逐个练一遍：标记、顺序、不用标错章的题、理由都对得上。"""
    for skill, chapter in sorted(skills.items()):
        (pset,) = skill_set(practice, skill)
        problems = [p.id for p in pset.problems]
        assert 1 <= len(problems) <= 6 and len(set(problems)) == len(problems), skill
        assert {p.focus_kp for p in pset.problems} == {chapter}, skill
        tiers = [tier_of(skill, i) for i in problems]
        if tagged_count(practice, skill) == 0:
            assert pset.skill is None and pset.skill_matched == 0, skill
            assert all(r.code != "skill" for r in pset.reasons), skill
            continue
        assert pset.skill == skill, skill
        assert pset.skill_matched == sum(t in (0, 1) for t in tiers) >= 1, skill
        assert None not in tiers, skill  # 标错章的题一道也不能有
        # 先主要考它的，再用到它的，再整章补的（最后一题可能为了搭一道非选择题换过）
        assert tiers[:-1] == sorted(tiers[:-1]), (skill, tiers)
        assert pset.reasons[0].code == "skill" and pset.reasons[0].skill == skill, skill
        assert pset.reasons[0].kp == chapter, skill
        assert all(r.code != "skill" for r in pset.reasons[1:]), skill


def test_a_skill_set_is_not_asked_for_other_kinds(practice):
    skill = "m9a-circle.perpendicular-diameter"
    mixed = ask(practice, Grade.grade9, {"m9a-circle": (0.0, 5)}, kinds=("mixed",), skill=skill)
    plain = ask(practice, Grade.grade9, {"m9a-circle": (0.0, 5)}, kinds=("mixed",))
    assert mixed == plain and all(p.skill is None for p in mixed)


def test_a_quadratic_problem_tagged_as_a_coordinate_skill_stays_out_of_seventh_grade(practice):
    """cmm-49：九年级的二次函数题，标签的 core 是七年级的"点的平移"，解答还用到二次函数（2026-11-13 复查时发现）。"""
    skill = "m7b-coordinate.translate-points"
    request = {"kinds": ("chapter",), "kp": "m7b-coordinate", "skill": skill, "size": 12}
    (seventh,) = ask(practice, Grade.grade7, {"m7b-coordinate": (0.0, 4)}, **request)
    assert "cmm-49" not in {p.id for p in seventh.problems}
    (ninth,) = ask(practice, Grade.grade9, {"m7b-coordinate": (0.0, 4)}, **request)
    assert "cmm-49" in {p.id for p in ninth.problems}
