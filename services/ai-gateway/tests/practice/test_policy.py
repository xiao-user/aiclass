"""AI 精准推题的策略：用一张小的合成图谱和题库，把模拟真实题库时发现的每个坑固定下来。

图谱（括号里是年级）：
  A 有理数(7) → B 运算(7) → C 因式分解(8) → D 分式(8)
                              C → E 方程(9) → F 二次函数(9)；G 概率(9) 没有前置
"""

from aigateway.content import KnowledgePoint
from aigateway.practice.policy import Graph, Item, Recommender, Student, _View, stem_key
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
