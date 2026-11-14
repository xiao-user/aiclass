"""AI 精准学第一版的细则掌握度（Elo）：证据怎么记、更新往哪边走、什么时候停（docs/tech/adaptive-practice.md 12.2）。"""

import math

import pytest

from aigateway.practice import elo
from aigateway.practice.elo import Observation


def test_prediction_has_a_guessing_floor_only_for_choice_problems():
    assert elo.predict(-6, 0, "choice") == pytest.approx(0.25, abs=0.01)
    assert elo.predict(-6, 0, "fill") == pytest.approx(0, abs=0.01)
    assert elo.predict(0, 0, "fill") == 0.5
    assert elo.predict(math.log(4), 0, "fill") == pytest.approx(0.8)


def test_hint_then_right_counts_as_not_right_and_tutoring_or_skipping_is_no_evidence():
    assert elo.observe("independent") == (1.0, 1.0)
    assert elo.observe("independent", fast=True) == (1.0, elo.FAST_CORRECT_WEIGHT)
    assert elo.observe("helped") == (0.0, 1.0)
    assert elo.observe("wrong", fast=True) == (0.0, 1.0)  # 太快答错照样算错
    assert elo.observe("tutored") is None and elo.observe("skipped") is None


def test_updates_move_toward_the_answer_and_shrink_with_evidence():
    up, n = elo.update_student(0.0, 0.0, 1.0, 0.5)
    down, _ = elo.update_student(0.0, 0.0, 0.0, 0.5)
    assert up == 0.5 and down == -0.5 and n == 1.0
    late, _ = elo.update_student(0.0, 40.0, 1.0, 0.5)
    assert 0 < late < up
    half, n_half = elo.update_student(0.0, 0.0, 1.0, 0.5, 0.5)
    assert half == 0.25 and n_half == 0.5
    assert elo.update_student(5.99, 0, 1, 0)[0] == elo.THETA_LIMIT
    b, m = elo.update_item(0.0, 0.0, 1.0, 0.5)  # 答对了：这道题比估的容易
    assert b < 0 and m == 1


def test_mastery_needs_both_the_estimate_and_enough_weighty_evidence():
    heavy, light = Observation(True, True), Observation(True, False)
    assert elo.mastered(1.4, [heavy, heavy, light, light, light])
    assert not elo.mastered(1.38, [heavy, heavy, light, light, light])
    assert not elo.mastered(3.0, [heavy, heavy, light, light])  # 不到 5 次
    assert not elo.mastered(3.0, [light] * 6)  # 只做对容易的选择题
    assert not elo.mastered(3.0, [heavy, heavy, heavy, heavy, Observation(False, True)])


def test_spinning_counts_only_the_last_three_days():
    wrong = Observation(False, True, 1.0)
    assert elo.spinning(0.0, [wrong] * 10)
    assert not elo.spinning(0.0, [wrong] * 9)
    assert not elo.spinning(0.0, [Observation(False, True, 4.0)] * 10)


@pytest.mark.parametrize(
    ("student", "point", "expected"), [(1, 0, 0.8), (1, 1, -0.4), (1, 2, -1.6)]
)
def test_prior_is_the_grade_prior(student, point, expected):
    assert elo.prior(student, point) == expected
