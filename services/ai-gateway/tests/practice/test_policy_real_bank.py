"""用真实题库验证三种学生的推题（模拟时的三个场景，docs/product/04-learning-system.md 5.6）。

只断言结构（谁出现、谁不出现、答对率区间），不断言具体题号：题库重新导入后题号可能变。
"""

import pytest

from aigateway.bank import load_bank_dir
from aigateway.bank.search import LocalQuestionBank
from aigateway.content import load_knowledge_points
from aigateway.practice import PracticeService
from aigateway.protocol.base import Grade
from aigateway.protocol.practice import MasteryItem, RecommendRequest


@pytest.fixture(scope="module")
def practice():
    from aigateway.config import Settings

    settings = Settings(_env_file=None)
    bank = LocalQuestionBank(load_bank_dir(settings.bank_dir))
    return PracticeService(bank, load_knowledge_points(settings.content_dir))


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
        "m9a-circle": (-0.6, 3),
        "m7a-rational-ops": (2.0, 9),
    }
    (pset,) = ask(practice, Grade.grade9, mastery, due=["m8b-radical", "m7a-rational-ops"])
    focus = {p.focus_kp for p in pset.problems if p.role in ("focus", "prerequisite")}
    # 因式分解是一元二次方程和二次函数的地基：必须在里面；圆（35%）也是弱点
    assert "m8a-polynomial-mult" in focus and "m9a-circle" in focus
    review = {p.focus_kp for p in pset.problems if p.role == "review"}
    assert review == {"m8b-radical", "m7a-rational-ops"}
    assert any(p.role == "challenge" for p in pset.problems)
    assert 0.6 <= pset.predicted_success <= 0.85
    assert len(pset.problems) == 8 and len({p.id for p in pset.problems}) == 8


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
