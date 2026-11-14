"""逐题推题在真实题库上（AI 精准学第一版）：哪些细则能开、选一题多快、一组练下来不重复不凑数。

只断言结构和数量级，不断言具体题号：题库重新导入后题号可能变。
"""

import random
import time

import pytest

from aigateway.bank import load_bank_dir
from aigateway.bank.search import LocalQuestionBank
from aigateway.config import Settings
from aigateway.content import load_knowledge_points
from aigateway.practice import TAGS_FILE, PracticeService, elo, load_skill_tags
from aigateway.protocol.practice import NextRequest, Observation, SkillStateIn


@pytest.fixture(scope="module")
def practice():
    settings = Settings(_env_file=None)
    bank = LocalQuestionBank(load_bank_dir(settings.bank_dir))
    return PracticeService(
        bank,
        load_knowledge_points(settings.content_dir),
        skill_tags=load_skill_tags(settings.bank_dir / TAGS_FILE),
    )


def test_about_140_skills_have_enough_problems_for_a_ninth_grader(practice):
    counts = {g: len(practice.supported_skills(g)) for g in ("grade7", "grade8", "grade9")}
    assert counts["grade7"] < counts["grade8"] < counts["grade9"]
    assert 120 <= counts["grade9"] <= 160 and counts["grade7"] >= 25


def test_picking_one_problem_takes_well_under_100_ms(practice):
    """网关选题 P95 ≤ 100 ms（任务书的预算）。每个能开的细则各问三种学情。"""
    took = []
    for skill in practice.supported_skills("grade9"):
        kp = skill.split(".")[0]
        for state in (
            [],
            [SkillStateIn(id=skill, theta=1.0, n=6)],
            [
                SkillStateIn(
                    id=skill,
                    theta=-1.0,
                    n=8,
                    recent=[Observation(correct=False, heavy=True, days=0)] * 8,
                )
            ],
        ):
            request = NextRequest(grade="grade9", kp=kp, skill=skill, skills=state)
            start = time.perf_counter()
            practice.next(request)
            took.append(time.perf_counter() - start)
    took.sort()
    assert took[int(len(took) * 0.95)] < 0.1


def test_a_simulated_student_never_sees_a_repeat_or_a_problem_outside_the_band(practice):
    rng = random.Random(3)
    for skill in practice.supported_skills("grade9"):
        kp = skill.split(".")[0]
        true_theta = rng.uniform(-1.5, 2.5)
        theta, n, recent, done = 0.0, 0.0, [], []
        groups = practice._adaptive.groups
        for _ in range(12):
            response = practice.next(
                NextRequest(
                    grade="grade9",
                    kp=kp,
                    skill=skill,
                    skills=[SkillStateIn(id=skill, theta=theta, n=n, recent=recent[-12:])],
                    seen=done,
                    done=done,
                    size=12,
                )
            )
            if response.action != "item":
                assert response.action == "stop"
                break
            problem = response.problem
            assert problem.id not in done
            assert groups[problem.id] not in {groups[i] for i in done}
            if response.reason.code == "skill":
                assert elo.BAND[0] <= problem.predicted <= elo.BAND[1]
            else:
                assert problem.predicted > elo.BAND[1]
            correct = rng.random() < elo.predict(true_theta, problem.b, problem.type.value)
            y, w = elo.observe("independent" if correct else "wrong")
            theta, n = elo.update_student(theta, n, y, problem.predicted, w)
            heavy = elo.is_heavy(problem.type.value, problem.difficulty)
            recent.append(Observation(correct=correct, heavy=heavy, days=0))
            done.append(problem.id)
