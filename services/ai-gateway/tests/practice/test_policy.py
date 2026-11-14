"""AI 精准推题的策略：用一张小的合成图谱和题库，把模拟真实题库时发现的每个坑固定下来。

图谱（括号里是年级）：
  A 有理数(7) → B 运算(7) → C 因式分解(8) → D 分式(8)
                              C → E 方程(9) → F 二次函数(9)；G 概率(9) 没有前置
"""

from dataclasses import replace

from aigateway.content import KnowledgePoint
from aigateway.practice.policy import (
    Graph,
    Item,
    Recommender,
    Student,
    _View,
    ideal_difficulty,
    stem_key,
)
from aigateway.protocol.practice import Reason

POINTS = [
    KnowledgePoint("A", "有理数", "grade7"),
    KnowledgePoint("B", "运算", "grade7", None, ("A",)),
    KnowledgePoint("C", "因式分解", "grade8", None, ("B",)),
    KnowledgePoint("D", "分式", "grade8", None, ("C",)),
    KnowledgePoint("E", "方程", "grade9", None, ("C",)),
    KnowledgePoint("F", "二次函数", "grade9", None, ("E",)),
    KnowledgePoint("G", "概率", "grade9"),
]
GRADE = {p.id: p.grade for p in POINTS}
GRAPH = Graph(POINTS)


def bank(per_kp: int = 15, extra: list[Item] | None = None) -> list[Item]:
    """每个知识点 per_kp 道题：难度 1/2/3 轮着来，题型以选择为主、每 5 道有一道填空，每 4 道有一道带图。"""
    items: list[Item] = []
    for p in POINTS:
        for i in range(per_kp):
            items.append(
                Item(
                    id=f"{p.id}{i}",
                    kps=(p.id,),
                    difficulty=i % 3 + 1,
                    type="fill" if i % 5 == 4 else "choice",
                    figures=i % 4 == 3,
                    stem_key=stem_key(f"{p.name}的第{i}道题 {p.id}"),
                    grade=p.grade or "grade8",
                )
            )
    return items + (extra or [])


def student(grade: str, state: dict | None = None, due=(), seen=()) -> Student:
    return Student(
        grade=grade,
        mastery={kp: (theta, n) for kp, (theta, n) in (state or {}).items()},
        due=frozenset(due),
        seen=frozenset(seen),
    )


def recommend(stu: Student, kinds=("mixed",), *, items=None, **options):
    return Recommender(GRAPH, items if items is not None else bank()).recommend(
        stu, list(kinds), **options
    )


def focus_kps(pset) -> set[str]:
    return {p.focus_kp for p in pset.problems}


def one(sets):
    assert len(sets) == 1
    return sets[0]


# ---------------------------------------------------------------- 冷启动


def test_without_any_evidence_the_first_set_is_a_diagnostic_over_the_current_grade():
    pset = one(recommend(student("grade8")))
    assert pset.kind == "diagnostic" and pset.reasons == [Reason(code="diagnostic")]
    # 当前年级（八年级）的章，每章一题；不是更高年级的
    assert focus_kps(pset) == {"C", "D"} and len(pset.problems) == 2
    assert all(p.role == "probe" for p in pset.problems)


def test_a_seventh_grader_is_never_sent_to_ninth_grade_content():
    # 第一版曾给七年级新生推了九年级的"概率初步"（G 没有前置、缺口又大）
    for kind in ("mixed", "diagnostic", "challenge"):
        for pset in recommend(student("grade7", {"A": (0.0, 1)}), [kind]):
            assert focus_kps(pset) <= {"A", "B"}, (kind, focus_kps(pset))


def test_higher_grade_points_stay_out_of_the_default_recommendation_even_when_empty_elsewhere():
    only_high = [i for i in bank() if i.grade == "grade9"]
    assert recommend(student("grade8", {"C": (0.0, 3)}), items=only_high) == []


# ---------------------------------------------------------------- 谁排在前面


def test_known_weakness_outranks_a_chapter_the_student_has_never_tried():
    # 分式 55%（做过 4 次）比"没练过的新章"优先
    stu = student("grade8", {"D": (0.2, 4), "C": (1.2, 7), "B": (2.2, 10)})
    pset = one(recommend(stu))
    assert pset.problems[0].focus_kp == "D" and pset.reasons[0].code == "weak"
    assert pset.reasons[0].kp == "D" and pset.reasons[0].mastery == 55


def test_due_reviews_take_review_slots_and_never_the_focus():
    stu = student("grade9", {"F": (0.5, 5), "E": (1.5, 8), "C": (1.0, 5)}, due=["E"])
    pset = one(recommend(stu))
    roles = {p.id: p.role for p in pset.problems}
    assert any(p.role == "review" and p.focus_kp == "E" for p in pset.problems)
    assert not any(p.role in ("focus", "prerequisite") and p.focus_kp == "E" for p in pset.problems)
    assert len(roles) == len(pset.problems)


def test_fixing_a_foundation_that_holds_up_weak_points_gets_priority():
    # 因式分解 C（45%）拖着二次函数 F（62%）：补地基有杠杆，比只盯 F 划算
    stu = student("grade9", {"F": (0.5, 5), "E": (1.5, 8), "C": (-0.2, 6), "G": (0.8, 4)})
    pset = one(recommend(stu))
    assert "C" in focus_kps(pset)
    assert any(r.code == "weak" and r.kp == "C" and r.mastery == 45 for r in pset.reasons)


def test_the_two_weakest_points_share_the_focus_instead_of_five_in_a_row():
    stu = student("grade9", {"F": (-0.4, 5), "G": (-0.5, 5), "E": (1.6, 8), "C": (1.6, 8)})
    pset = one(recommend(stu))
    focus = [p for p in pset.problems if p.role == "focus"]
    assert len({p.focus_kp for p in focus}) == 2
    assert max(sum(p.focus_kp == k for p in focus) for k in {p.focus_kp for p in focus}) <= 3
    assert len({p.focus_kp for p in pset.problems}) >= 3  # 加上补位和挑战，一组里至少涉及三个知识点


def test_a_far_upstream_point_nobody_has_practiced_is_not_blamed_for_weak_downstream_points():
    # 下游很多点偏弱，但上游的 A（有理数）一次都没练过：不能拿它当元凶去摸底
    stu = student("grade9", {"F": (-0.3, 6), "E": (0.2, 6), "C": (0.0, 5)})
    pset = one(recommend(stu))
    assert "A" not in focus_kps(pset)


def test_a_weak_foundation_several_hops_back_is_found():
    stu = student("grade9", {"F": (0.2, 6), "E": (1.0, 6), "C": (-0.6, 4), "B": (1.5, 5)})
    view = _View(GRAPH, stu)
    has = {p.id: True for p in POINTS}
    # F 的前置是 E，E 的前置是 C：C 隔了两跳，只有它既有证据又偏弱
    assert view.weak_ancestor("F", has) == "C"
    # 没有证据的前置不算弱：B 只有 1 次作答
    thin = _View(GRAPH, student("grade9", {"F": (0.2, 6), "C": (-1.0, 1)}))
    assert thin.weak_ancestor("F", has) is None


def test_chapter_practice_points_out_a_weak_foundation_without_changing_the_set():
    stu = student("grade9", {"F": (0.2, 6), "E": (1.0, 6), "C": (-0.6, 4)})
    pset = one(recommend(stu, ["chapter"], kp="F"))
    assert focus_kps(pset) == {"F"} and pset.kind == "chapter"
    hint = [r for r in pset.reasons if r.code == "prerequisite"]
    assert hint and hint[0].kp == "C" and hint[0].other_kp == "F"


# ---------------------------------------------------------------- 选题


def test_difficulty_follows_the_students_level_toward_about_seventy_percent():
    for theta, expected in ((-0.8, 1), (0.0, 1), (1.0, 2), (2.0, 3)):
        stu = student("grade8", {"C": (theta, 6), "B": (2.0, 9)})
        pset = one(recommend(stu, ["chapter"], kp="C", size=4))
        levels = [p.difficulty for p in pset.problems]
        assert max(set(levels), key=levels.count) == expected, (theta, levels)
        # 题库只有 3 档难度，最低一档对水平很低的学生也只有 60% 上下
        assert 0.55 <= pset.predicted_success <= 0.9


def test_no_problem_is_repeated_inside_a_set_or_across_the_sets_of_one_request():
    shared = Item("X1", ("C", "E"), 2, "choice", False, stem_key("同一道题"), "grade8")
    stu = student("grade9", {"F": (0.2, 6), "E": (1.8, 9), "C": (0.0, 6)})
    sets = recommend(stu, ["mixed", "challenge"], items=bank(extra=[shared]))
    ids = [p.id for pset in sets for p in pset.problems]
    assert len(ids) == len(set(ids))


def test_problems_with_the_same_opening_are_not_both_in_one_set():
    twins = [
        Item(
            f"T{i}", ("B",), 1, "choice", False, stem_key("两个有理数的和为零则这两个数"), "grade7"
        )
        for i in range(6)
    ]
    stu = student("grade7", {"A": (1.0, 5), "B": (-0.5, 5)})
    pset = one(recommend(stu, ["chapter"], kp="B", items=twins))
    assert len(pset.problems) == 1


def test_recently_seen_problems_are_not_offered_again():
    stu = student("grade8", {"D": (0.2, 4), "C": (1.2, 7)})
    first = one(recommend(stu))
    again = one(
        recommend(student("grade8", dict(stu.mastery), seen=[p.id for p in first.problems]))
    )
    assert not {p.id for p in first.problems} & {p.id for p in again.problems}


def test_non_choice_problems_are_mixed_in_when_the_bank_has_them():
    stu = student("grade8", {"D": (0.2, 4), "C": (1.2, 7)})
    pset = one(recommend(stu, ["chapter"], kp="D", size=6))
    assert any(p.type != "choice" for p in pset.problems)


def test_figures_are_not_more_than_half_of_a_group():
    stu = student("grade8", {"D": (1.0, 4), "C": (1.2, 7)})
    pset = one(recommend(stu, ["chapter"], kp="D", size=6))
    assert sum(p.figures for p in pset.problems) <= 3


# ---------------------------------------------------------------- 确定性、换一组


def test_same_request_gives_the_same_set_and_a_new_seed_gives_another_group():
    stu = student("grade9", {"F": (-0.4, 5), "G": (-0.5, 5), "E": (1.6, 8), "C": (1.6, 8)})
    a = one(recommend(stu, seed=0))
    assert a == one(recommend(stu, seed=0))
    b = one(recommend(stu, seed=1))
    assert a.id != b.id and [p.id for p in a.problems] != [p.id for p in b.problems]
    # 「换一组」连点三次，重点在前三名弱点里轮着来
    assert len({one(recommend(stu, seed=s)).focus_kp for s in range(3)}) >= 2


# ---------------------------------------------------------------- 挑战、屏蔽、边界


def test_challenge_needs_a_point_the_student_is_already_stable_on():
    assert recommend(student("grade8", {"C": (0.0, 5)}), ["challenge"]) == []
    stu = student("grade8", {"C": (2.0, 8), "B": (2.4, 9), "D": (0.0, 3)})
    pset = one(recommend(stu, ["challenge"]))
    assert pset.kind == "challenge" and all(p.role == "challenge" for p in pset.problems)
    assert pset.reasons[0].code == "challenge"
    # 比"巩固"的题更难一点
    mixed = one(recommend(stu, ["chapter"], kp="C"))
    assert sum(p.difficulty for p in pset.problems) / len(pset.problems) >= sum(
        p.difficulty for p in mixed.problems
    ) / len(mixed.problems)


def test_blocked_problems_are_never_offered():
    items = bank()
    blocked = {i.id for i in items if i.kps == ("D",)}
    stu = student("grade8", {"D": (0.2, 4), "C": (1.2, 7)})
    pset = one(Recommender(GRAPH, items, blocked).recommend(stu, ["mixed"]))
    assert not {p.id for p in pset.problems} & blocked


def test_nothing_to_recommend_gives_an_empty_list_not_an_error():
    assert recommend(student("grade8", {"C": (0.0, 3)}), items=[]) == []
    assert recommend(student("grade8"), ["chapter"], kp="no-such-point") == []


def test_unknown_points_in_the_students_state_are_ignored():
    stu = student("grade8", {"Z9": (-5.0, 99), "C": (0.0, 4)})
    assert one(recommend(stu)).problems


def test_reasons_are_codes_not_chinese_sentences():
    stu = student("grade9", {"F": (0.2, 6), "C": (-0.6, 4), "E": (1.0, 6)}, due=["E"])
    pset = one(recommend(stu))
    for reason in pset.reasons:
        assert reason.code in {"weak", "prerequisite", "probe", "review", "challenge", "diagnostic"}
        assert reason.kp is None or reason.kp in GRADE


# ---------------------------------------------------------------- 练这个细则（题库的细分知识点标签）

SKILL = "C.factor"

# C 章 15 道题的标签：C0～C2 主要考 C.factor；C3～C5 主要考 C.cross、解答里用到 C.factor；
# C6 主要考 C.cross；C7、C8 主要考 C.cross、解答里用到 C.helper（所以 C.helper 只有"用到"）；其余没有标签
TAGS = {
    **{f"C{i}": ("C.factor", ()) for i in (0, 1, 2)},
    **{f"C{i}": ("C.cross", ("C.factor",)) for i in (3, 4, 5)},
    "C6": ("C.cross", ()),
    **{f"C{i}": ("C.cross", ("C.helper",)) for i in (7, 8)},
}
FACTOR_CORE = ["C0", "C1", "C2"]
FACTOR_USES = ["C3", "C4", "C5"]
FACTOR_ALL = {*FACTOR_CORE, *FACTOR_USES}


def tagged_bank(mistagged=()) -> list[Item]:
    items = []
    for it in bank():
        if it.id in mistagged:
            it = replace(it, mistagged=True)  # 和网关一样：标错的题不带标签
        elif it.id in TAGS:
            it = replace(it, core=TAGS[it.id][0], uses=TAGS[it.id][1])
        items.append(it)
    return items


# 因式分解 C 能力 0（50%），地基 B 很稳：目标难度最接近 1 档，其次 2、3 档
STEADY = {"C": (0.0, 6), "B": (2.0, 9)}


def practice_skill(skill, *, state=STEADY, size=6, items=None, seed=0, **student_options):
    stu = student("grade8", state, **student_options)
    items = tagged_bank() if items is None else items
    return recommend(stu, ["chapter"], kp="C", skill=skill, size=size, items=items, seed=seed)


def test_a_skill_set_takes_the_core_problems_first_then_the_ones_that_use_it_then_fills_up():
    pset = one(practice_skill(SKILL, size=8))
    ids = [p.id for p in pset.problems]
    assert len(ids) == 8 and pset.kind == "chapter" and pset.focus_kp == "C"
    # 每一层里面仍然按难度挑：这个学生最合适的是 1 档，然后 2 档、3 档
    assert ids[:6] == [*FACTOR_CORE, *FACTOR_USES]
    assert not FACTOR_ALL & set(ids[6:]) and len(set(ids)) == 8
    assert pset.skill == SKILL and pset.skill_matched == 6
    # 整章补的两题还是这一章的、还是 1 档（离目标最近）
    assert all(p.kp == ["C"] and p.difficulty == 1 for p in pset.problems[6:])


def test_inside_each_tier_the_difficulty_still_follows_the_student():
    strong = {"C": (2.0, 8), "B": (2.4, 9)}
    pset = one(practice_skill(SKILL, state=strong, size=6))
    ids = [p.id for p in pset.problems]
    # 能力高：难的先来（C2 是 3 档、C0 是 1 档）；用到它的也一样（C5 是 3 档）
    assert ids[:3] == ["C2", "C1", "C0"] and ids[3:] == ["C5", "C4", "C3"]
    assert pset.skill_matched == 6


def test_a_skill_that_is_only_used_never_the_main_point_still_gets_its_problems_first():
    pset = one(practice_skill("C.helper", size=5))
    ids = [p.id for p in pset.problems]
    assert ids[:2] == ["C7", "C8"] and pset.skill == "C.helper" and pset.skill_matched == 2
    assert len(ids) == 5 and not {"C7", "C8"} & set(ids[2:])


def test_the_skill_reason_comes_first_and_a_weak_foundation_is_pointed_out_after_it():
    pset = one(practice_skill(SKILL))
    assert pset.reasons == [Reason(code="skill", kp="C", skill=SKILL, mastery=50)]
    weak_foundation = {"C": (0.0, 6), "B": (-0.6, 4)}
    pset = one(practice_skill(SKILL, state=weak_foundation))
    assert pset.reasons == [
        Reason(code="skill", kp="C", skill=SKILL, mastery=50),
        Reason(code="prerequisite", kp="B", mastery=35, other_kp="C", other_mastery=50),
    ]


def test_nothing_tagged_with_the_skill_gives_the_plain_chapter_set_and_says_so():
    plain = one(practice_skill(None, size=6))
    for skill in ("C.unknown", "C.", "C.helper-x"):
        pset = one(practice_skill(skill, size=6))
        assert pset.skill is None and pset.skill_matched == 0, skill
        assert pset.kind == "chapter" and pset.focus_kp == "C" and len(pset.problems) == 6
        assert pset.reasons == plain.reasons and all(r.code != "skill" for r in pset.reasons)
        assert sorted(p.difficulty for p in pset.problems) == sorted(
            p.difficulty for p in plain.problems
        )


def test_a_skill_that_belongs_to_another_chapter_or_is_no_skill_at_all_is_not_used():
    for skill in ("B.factor", "CD.factor", "C", "factor", ""):
        pset = one(practice_skill(skill))
        assert pset.skill is None and pset.skill_matched == 0, skill
        assert not any(r.code == "skill" for r in pset.reasons)
    # 这一章的题解答里用到了别的章的细则（标签允许这样）：练那个细则不是练这一章，不当细则的组
    uses_b = [
        replace(it, uses=("B.ops",)) if it.id in ("C9", "C10") else it for it in tagged_bank()
    ]
    pset = one(practice_skill("B.ops", items=uses_b))
    assert pset.skill is None and pset.skill_matched == 0
    # 别的章的题上标了 C.factor 也不会被拿来练 C 章：只在这一章的题里选
    stray = replace(
        Item("B3", ("B",), 1, "choice", False, stem_key("别的章的一道题"), "grade7"),
        core="B.ops",
        uses=(SKILL,),
    )
    pset = one(practice_skill(SKILL, items=[*tagged_bank(), stray]))
    assert "B3" not in {p.id for p in pset.problems}


def test_problems_whose_chapter_label_is_wrong_never_join_a_skill_set_even_to_fill_up():
    wrong = {"C0", "C1", "C2"}  # 主要考 C.factor 的三道题，题库给的 kp 标错了
    usable = {i.id for i in tagged_bank() if i.kps == ("C",)} - wrong
    pset = one(practice_skill(SKILL, size=12, items=tagged_bank(mistagged=wrong)))
    ids = [p.id for p in pset.problems]
    assert set(ids) == usable and len(ids) == 12  # 15 道里剩下的 12 道全在，标错的一道也没有
    assert ids[:3] == FACTOR_USES and pset.skill_matched == 3  # 只剩"用到"的 3 道标着它


def test_problems_already_done_are_skipped_inside_a_skill_set():
    pset = one(practice_skill(SKILL, size=6, seen=["C0", "C3"]))
    ids = [p.id for p in pset.problems]
    assert ids[:4] == ["C1", "C2", "C4", "C5"] and "C0" not in ids and "C3" not in ids
    assert pset.skill == SKILL and pset.skill_matched == 4


def test_when_every_tagged_problem_is_done_the_set_is_the_plain_chapter_set_not_a_fake_skill_set():
    pset = one(practice_skill(SKILL, size=6, seen=FACTOR_ALL))
    assert pset.skill is None and pset.skill_matched == 0 and len(pset.problems) == 6
    assert not FACTOR_ALL & {p.id for p in pset.problems}
    assert all(r.code != "skill" for r in pset.reasons)


def test_the_skill_is_only_for_chapter_sets_other_kinds_are_exactly_what_they_were():
    stu = student("grade9", {"F": (-0.4, 5), "G": (-0.5, 5), "E": (1.6, 8), "C": (1.6, 8)})
    items = tagged_bank()
    with_skill = recommend(stu, ["mixed", "challenge"], items=items, skill=SKILL)
    assert with_skill == recommend(stu, ["mixed", "challenge"], items=items)
    assert all(p.skill is None and p.skill_matched == 0 for p in with_skill)
    # 不给章就没法练它的细则
    assert recommend(stu, ["chapter"], items=items, skill=SKILL) == []


def test_a_skill_in_an_unknown_or_empty_chapter_gives_nothing_not_an_error():
    stu = student("grade8", STEADY)
    assert recommend(stu, ["chapter"], kp="no-such-point", skill="no-such-point.x") == []
    assert recommend(stu, ["chapter"], kp="C", skill=SKILL, items=[]) == []


def test_a_skill_set_never_has_more_matched_problems_than_the_size():
    many = [
        replace(it, core=SKILL) if it.kps == ("C",) and int(it.id[1:]) < 12 else it for it in bank()
    ]
    for size in (3, 5, 8):
        pset = one(practice_skill(SKILL, size=size, items=many))
        assert len(pset.problems) == size and pset.skill_matched == size


def test_a_skill_set_is_the_same_every_time_and_a_new_seed_gives_another_group():
    many = [
        replace(it, core=SKILL) if it.kps == ("C",) and int(it.id[1:]) < 12 else it for it in bank()
    ]
    first = one(practice_skill(SKILL, size=3, items=many))
    assert first == one(practice_skill(SKILL, size=3, items=many))
    groups = {
        tuple(p.id for p in one(practice_skill(SKILL, size=3, items=many, seed=s)).problems)
        for s in range(6)
    }
    assert len(groups) > 1
    assert all(set(g) <= {i.id for i in many if i.core == SKILL} for g in groups)


def test_mixing_in_a_non_choice_problem_never_swaps_a_skill_problem_for_a_chapter_one():
    # 细则的题全是选择题；整章里有填空题（C4、C9、C14）但没标 C.factor：不为了题型搭配把细则的题换掉
    core = {"C0", "C1", "C2", "C3", "C5", "C6", "C7", "C8"}
    items = [replace(it, core=SKILL) if it.id in core else it for it in bank()]
    pset = one(practice_skill(SKILL, size=4, items=items))
    assert [p.type for p in pset.problems] == ["choice"] * 4
    assert pset.skill_matched == 4 and {p.id for p in pset.problems} <= core


def test_a_non_choice_problem_is_still_mixed_in_when_the_skill_has_one():
    # 四道 2 档的选择题 + 一道 1 档的填空题（C9）：目标是 2 档，四道选择题先选满，再把最后一道换成填空题
    core = {"C1", "C7", "C10", "C13", "C9"}
    items = [replace(it, core=SKILL) if it.id in core else it for it in bank()]
    pset = one(practice_skill(SKILL, state={"C": (0.85, 6), "B": (2.0, 9)}, size=4, items=items))
    assert "C9" in {p.id for p in pset.problems}
    assert pset.skill_matched == 4 and {p.id for p in pset.problems} <= core


def test_an_ordinary_chapter_request_ignores_the_tags_completely():
    plain_bank = bank()
    stu = student("grade8", STEADY)
    assert recommend(stu, ["chapter"], kp="C", items=tagged_bank()) == recommend(
        stu, ["chapter"], kp="C", items=plain_bank
    )


# ---------------------------------------------------------------- 细则练习的带图上限、推题缺口日志用的"偏离目标难度"（2026-11-12）


def figure_skill_bank() -> tuple[list[Item], set[str]]:
    """C0～C5 主要考 C.geometry、都带图；这一章别的题都不带图（几何细则的题几乎都带图）。"""
    figured = {f"C{i}" for i in range(6)}
    items = []
    for it in bank():
        if it.id in figured:
            it = replace(it, figures=True, core="C.geometry")
        elif it.kps == ("C",):
            it = replace(it, figures=False)
        items.append(it)
    return items, figured


def test_a_skill_whose_problems_all_have_figures_fills_its_set_before_taking_chapter_problems():
    items, figured = figure_skill_bank()
    pset = one(practice_skill("C.geometry", size=6, items=items))
    assert {p.id for p in pset.problems} == figured
    assert pset.skill_matched == 6 and all(p.figures for p in pset.problems)


def test_the_held_back_skill_problems_still_come_when_every_chapter_problem_is_done():
    items, figured = figure_skill_bank()
    others = {it.id for it in items if it.kps == ("C",)} - figured
    pset = one(practice_skill("C.geometry", size=6, items=items, seen=others))
    assert {p.id for p in pset.problems} == figured


def test_an_ordinary_chapter_set_still_keeps_figures_to_half_even_on_that_bank():
    items, _ = figure_skill_bank()
    pset = one(recommend(student("grade8", STEADY), ["chapter"], kp="C", size=6, items=items))
    assert sum(p.figures for p in pset.problems) <= 3


def test_the_ideal_band_is_the_one_whose_difficulty_is_nearest_to_seventy_percent():
    assert ideal_difficulty(-1.0) == 1  # b* = -1.85：比最容易的一档还低，也只能是 1 档
    assert ideal_difficulty(0.3) == 1  # b* = -0.55
    assert ideal_difficulty(0.85) == 2  # b* = 0
    assert ideal_difficulty(2.0) == 3  # b* = 1.15
    assert ideal_difficulty(0.0, offset=0.9) == 2  # 挑战位往难里挪 0.9


def test_off_target_counts_the_problems_that_are_not_in_the_nearest_band():
    stu = student("grade8", STEADY)  # C 能力 0：目标 1 档
    full = Recommender(GRAPH, bank())
    pset = one(full.recommend(stu, ["chapter"], kp="C", size=4))
    assert full.off_target(stu, pset) == 0
    no_easy = Recommender(
        GRAPH, [it for it in bank() if not (it.kps == ("C",) and it.difficulty == 1)]
    )
    pset = one(no_easy.recommend(stu, ["chapter"], kp="C", size=4))
    assert all(p.difficulty == 2 for p in pset.problems)
    assert no_easy.off_target(stu, pset) == 4


def test_a_diagnostic_set_is_never_counted_as_off_target():
    stu = student("grade8")
    rec = Recommender(GRAPH, bank())
    pset = one(rec.recommend(stu, ["diagnostic"]))
    assert rec.off_target(stu, pset) == 0


# ---------------------------------------------------------------- 不推超出年级的题（2026-11-13）


def over_grade_bank() -> list[Item]:
    """B（七年级）的前 6 道题解答要用到九年级的细则（required=2），其余照常。"""
    return [
        replace(it, required=2) if it.kps == ("B",) and int(it.id[1:]) < 6 else it for it in bank()
    ]


def test_a_problem_that_needs_a_higher_grade_skill_is_not_given_to_a_lower_grade_student():
    items = over_grade_bank()
    needs_ninth = {it.id for it in items if it.required == 2}
    stu = student("grade7", {"B": (0.0, 4)})
    pset = one(recommend(stu, ["chapter"], kp="B", size=9, items=items))
    assert len(pset.problems) == 9 and not needs_ninth & {p.id for p in pset.problems}
    # 九年级的学生回头练七年级的这一章：可以拿到
    ninth = one(
        recommend(student("grade9", {"B": (0.0, 4)}), ["chapter"], kp="B", size=15, items=items)
    )
    assert needs_ninth <= {p.id for p in ninth.problems}


def test_previewing_a_higher_grade_chapter_still_has_its_problems():
    items = [replace(it, required=2) if it.kps == ("E",) else it for it in bank()]
    pset = one(recommend(student("grade7"), ["chapter"], kp="E", size=6, items=items))
    assert len(pset.problems) == 6 and {p.focus_kp for p in pset.problems} == {"E"}


def test_mixed_sets_also_leave_out_problems_above_the_students_grade():
    items = over_grade_bank()
    needs_ninth = {it.id for it in items if it.required == 2}
    stu = student("grade7", {"B": (-1.0, 6), "A": (1.5, 8)})
    for seed in range(3):
        pset = one(recommend(stu, ["mixed"], items=items, seed=seed))
        assert not needs_ninth & {p.id for p in pset.problems}
