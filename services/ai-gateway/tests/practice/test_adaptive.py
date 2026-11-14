"""逐题推题（AI 精准学第一版）：用一个小的合成题库把选题和停止的规则固定下来（docs/tech/adaptive-practice.md 第 12 节）。"""

import random
from dataclasses import replace

import pytest

from aigateway.content import KnowledgePoint
from aigateway.practice import elo
from aigateway.practice.adaptive import (
    MIN_GROUPS,
    AdaptivePolicy,
    Candidate,
    NextQuery,
    SkillState,
    group_key,
    score,
)
from aigateway.practice.calibration import ItemDifficulty
from aigateway.practice.elo import Observation
from aigateway.practice.policy import Graph, Item

POINTS = [
    KnowledgePoint("m7a-eq", "一元一次方程", "grade7"),
    KnowledgePoint("m8a-tri", "三角形", "grade8"),
    KnowledgePoint("m9a-fn", "二次函数", "grade9"),
]
GRAPH = Graph(POINTS)
SKILL = "m7a-eq.solve"


def item(i: int, *, difficulty: int = 1, kind: str = "fill", **fields) -> Item:
    base = Item(
        id=f"q{i}",
        kps=("m7a-eq",),
        difficulty=difficulty,
        type=kind,
        figures=False,
        stem_key=f"k{i}",
        grade="grade7",
        core=SKILL,
        required=0,
    )
    return replace(base, **fields)


def bank(count: int = 14, **fields) -> list[Item]:
    """count 道这个细则的题，每道自成一组；难度 1、2、3 轮着来，每 3 道有一道选择题。"""
    return [
        item(i, difficulty=i % 3 + 1, kind="choice" if i % 3 == 2 else "fill", **fields)
        for i in range(count)
    ]


def policy(items: list[Item], groups: dict[str, str] | None = None) -> AdaptivePolicy:
    groups = groups if groups is not None else {it.id: f"g-{it.id}" for it in items}
    return AdaptivePolicy(GRAPH, items, groups, ItemDifficulty())


def ask(p: AdaptivePolicy, *, theta: float | None = None, recent=(), grade="grade7", **fields):
    skills = {} if theta is None else {SKILL: SkillState(theta, len(recent), tuple(recent))}
    return p.next(NextQuery(grade=grade, kp="m7a-eq", skill=SKILL, skills=skills, **fields))


# ---------------------------------------------------------------- 开不开逐题模式


def test_a_skill_needs_ten_groups_of_problems():
    assert ask(policy(bank(MIN_GROUPS))).action == "item"
    assert ask(policy(bank(MIN_GROUPS - 1))).action == "unsupported"
    # 只换了数字的题算一组：14 道题只有 5 组就不够
    items = bank(14)
    assert (
        ask(policy(items, {it.id: f"g{i % 5}" for i, it in enumerate(items)})).action
        == "unsupported"
    )


def test_unknown_skills_and_skills_of_another_chapter_are_unsupported():
    p = policy(bank())
    base = NextQuery(grade="grade7", kp="m7a-eq", skill=SKILL, skills={})
    assert p.next(replace(base, skill="m7a-eq.nothing")).action == "unsupported"
    assert p.next(replace(base, kp="m8a-tri")).action == "unsupported"
    assert p.next(replace(base, kp="no-such-kp")).action == "unsupported"


def test_problems_above_the_grade_do_not_count_and_are_never_served():
    items = bank(12)
    hard = [replace(it, required=2) for it in items[:4]]  # 解答要九年级的知识
    p = policy(hard + items[4:])
    assert ask(p).action == "unsupported"  # 七年级只剩 8 组
    assert ask(p, grade="grade9").action == "item"  # 九年级学生练七年级的章：都能出
    p = policy(hard + bank(14)[4:] + [item(20 + i) for i in range(4)])
    for _ in range(30):
        decision = ask(p, seed=_)
        assert decision.candidate is None or decision.candidate.item.required <= 0


# ---------------------------------------------------------------- 选题


def test_it_picks_a_problem_in_the_band_closest_to_the_target_and_prefers_non_choice():
    p = policy(bank())
    decision = ask(p, theta=0.4)
    assert decision.action == "item" and decision.reason == "skill"
    c = decision.candidate
    low, high = elo.BAND
    assert low <= c.p <= high
    assert c.p == pytest.approx(elo.predict(0.4, c.b, c.item.type))
    assert 0 < decision.probability <= 1
    # 被抽中的在前 3 名里，前 3 名按分数排
    ranked = decision.ranked
    assert c in ranked[:3] and [score(x) for x in ranked] == sorted(
        map(score, ranked), reverse=True
    )
    # 同样的预计答对率，填空题比选择题分高
    fill, choice = item(0, kind="fill"), item(1, kind="choice")
    assert score(Candidate(fill, 0.7, 0.0, 0.0)) > score(Candidate(choice, 0.7, 0.0, 0.0))


def test_the_same_request_gives_the_same_problem_and_a_new_seed_can_differ():
    p = policy(bank(30))
    first = ask(p, theta=0.4)
    assert ask(p, theta=0.4).candidate == first.candidate
    picks = {ask(p, theta=0.4, seed=s).candidate.item.id for s in range(40)}
    assert len(picks) > 1


def test_seen_problems_and_their_group_are_never_served_again():
    items = bank(14)
    groups = {it.id: f"g-{it.id}" for it in items}
    groups["q13"] = groups["q1"]  # q13 和 q1 只差数字
    p = policy(items, groups)
    for seed in range(50):
        decision = ask(p, theta=0.4, seen=frozenset({"q1", "q4"}), done=("q4",), seed=seed)
        assert decision.candidate.item.id not in {"q1", "q4", "q13"}


def test_when_everything_left_is_too_easy_it_confirms_with_the_hardest_one():
    p = policy(bank())
    decision = ask(p, theta=4.0)
    assert decision.action == "item" and decision.reason == "confirm"
    assert decision.candidate.p > elo.BAND[1]
    assert decision.candidate.p == min(c.p for c in decision.ranked)


def test_it_never_fills_up_with_problems_that_are_too_hard():
    p = policy(bank())
    decision = ask(p, theta=-4.0)
    assert decision.action == "stop" and decision.stop == "too_hard"
    assert decision.candidate is None and all(c.p < elo.BAND[0] for c in decision.ranked)


def test_running_out_of_unseen_problems_stops_the_set():
    items = bank(12)
    decision = ask(policy(items), theta=0.4, seen=frozenset(it.id for it in items))
    assert decision.action == "stop" and decision.stop == "exhausted"


def test_suspended_problems_are_skipped():
    p = policy(bank(12))
    every = frozenset(f"q{i}" for i in range(12))
    assert p.next(NextQuery("grade7", "m7a-eq", SKILL, {}), every).stop == "exhausted"


def test_a_full_set_stops():
    decision = ask(policy(bank()), theta=0.4, done=("q1", "q2", "q3"), size=3)
    assert decision.action == "stop" and decision.stop == "size"


def test_mastery_and_spinning_stop_the_set():
    heavy = Observation(True, True, 0.0)
    mastered = ask(policy(bank()), theta=1.6, recent=[heavy] * 5)
    assert mastered.action == "stop" and mastered.stop == "mastered"
    wrong = Observation(False, True, 1.0)
    spinning = ask(policy(bank()), theta=0.0, recent=[wrong] * 10)
    assert spinning.action == "stop" and spinning.stop == "spinning"
    # 3 天以前的不算：过几天再来又能练
    old = Observation(False, True, 5.0)
    assert ask(policy(bank()), theta=0.0, recent=[old] * 10).action == "item"


def test_a_problem_with_several_skills_is_predicted_from_their_average():
    other = "m7a-eq.check"
    items = [*bank(12), item(30, difficulty=2, uses=(other,))]
    p = policy(items)
    skills = {SKILL: SkillState(1.0), other: SkillState(-1.0)}
    seen = frozenset(f"q{i}" for i in range(12))
    decision = p.next(NextQuery("grade7", "m7a-eq", SKILL, skills, seen=seen))
    assert decision.candidate.item.id == "q30"
    assert decision.candidate.theta == pytest.approx(0.0)
    assert decision.candidate.p == pytest.approx(elo.predict(0.0, 0.0, "fill"))


def test_skills_without_state_start_from_the_grade_prior():
    p = policy(bank())
    decision = ask(p)  # 七年级学生、七年级的细则：−0.4
    assert decision.candidate.theta == pytest.approx(elo.prior(0, 0))
    decision = ask(p, grade="grade9")  # 九年级学生练七年级的细则：0.8
    assert decision.candidate.theta == pytest.approx(elo.prior(2, 0))


def test_calibrated_difficulty_changes_the_prediction():
    items = bank(12)
    p = policy(items)
    for _ in range(30):  # q0 谁做都错：越来越难
        p.difficulty.update("q0", 1, "fill", correct=False, theta=0.4)
    assert p.difficulty.b("q0", 1) > elo.BAND[1]
    decision = ask(p, theta=0.4, seen=frozenset(f"q{i}" for i in range(1, 12)))
    assert decision.stop == "too_hard"


# ---------------------------------------------------------------- 分组、校准


def test_group_key_puts_number_swaps_and_duplicates_together_but_keeps_options_apart():
    assert group_key("解方程 2x + 3 = 11") == group_key("解方程 5x+7=12")
    assert group_key("解方程：2x + 3 = 11") == group_key("解方程 2x + 3 = 11")  # 标点、空白不算
    assert group_key("下列计算正确的是", ["a²·a³=a⁵", "a+a=a²"]) != group_key(
        "下列计算正确的是", ["(a²)³=a⁶", "a÷a=0"]
    )
    assert group_key("ｘ＋１") == group_key("x+2")  # 全角半角一样


def test_calibration_moves_difficulty_the_right_way_and_replays_to_the_same_values():
    live = ItemDifficulty()
    rows = []
    rng = random.Random(1)
    for i in range(200):
        item_id = f"q{i % 7}"
        correct = rng.random() < 0.6
        theta = round(rng.uniform(-2, 2), 4)
        live.update(item_id, 2, "fill", correct=correct, theta=theta)
        rows.append({"id": item_id, "correct": correct, "theta": theta, "cal": True})
    rows.append({"id": "q1", "correct": True, "theta": 0.5})  # 没有 cal 的行不算
    rows.append({"id": "gone", "correct": True, "theta": 0.5, "cal": True})  # 题已经不在了
    replayed = ItemDifficulty()
    assert replayed.replay(rows, lambda i: None if i == "gone" else (2, "fill")) == 200
    for i in range(7):
        assert replayed.b(f"q{i}", 2) == live.b(f"q{i}", 2)
    easy = ItemDifficulty()
    easy.update("x", 2, "fill", correct=True, theta=0.0)
    assert easy.b("x", 2) < 0 < ItemDifficulty().b("y", 3)


# ---------------------------------------------------------------- 性质：随机练一万次


def test_random_practice_never_repeats_never_serves_outside_the_band_and_stays_bounded():
    """V5：随机学生、随机作答、随机分组，一万步里不出重复的题和同组的题，不出区间外的题（确认题除外）。"""
    rng = random.Random(7)
    steps = 0
    while steps < 10_000:
        count = rng.randint(10, 40)
        items = [
            item(
                i,
                difficulty=rng.randint(1, 3),
                kind=rng.choice(["fill", "choice", "solve"]),
                required=rng.choice([0, 0, 0, 1, None]),
            )
            for i in range(count)
        ]
        groups = {it.id: f"g{rng.randint(0, count)}" for it in items}
        p = policy(items, groups)
        theta, n, recent = rng.uniform(-3, 3), 0.0, []
        seen: set[str] = set()
        for _ in range(rng.randint(1, 40)):
            decision = p.next(
                NextQuery(
                    "grade7",
                    "m7a-eq",
                    SKILL,
                    {SKILL: SkillState(theta, n, tuple(recent))},
                    seen=frozenset(seen),
                    size=12,
                    seed=steps,
                )
            )
            steps += 1
            if decision.action != "item":
                assert decision.action in ("stop", "unsupported")
                break
            c = decision.candidate
            assert c.item.id not in seen
            assert groups[c.item.id] not in {groups[i] for i in seen}
            assert c.item.required is None or c.item.required <= 0
            if decision.reason == "skill":
                assert elo.BAND[0] <= c.p <= elo.BAND[1]
            else:
                assert c.p > elo.BAND[1]
            correct = rng.random() < c.p
            y, w = elo.observe("independent" if correct else "wrong", fast=rng.random() < 0.1)
            theta, n = elo.update_student(theta, n, y, c.p, w)
            assert -elo.THETA_LIMIT <= theta <= elo.THETA_LIMIT
            recent = [*recent, Observation(y == 1.0, elo.is_heavy(c.item.type, c.item.difficulty))][
                -12:
            ]
            seen.add(c.item.id)
