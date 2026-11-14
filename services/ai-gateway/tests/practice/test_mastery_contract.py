"""和客户端共用的数值用例（mastery_contract.json）：答对概率的公式和年级先验。

客户端 `apps/pad/lib/features/learning/domain/mastery_model.dart` 读同一份文件；
改任何一边的常数，两边的测试会一起失败，提醒同步。
"""

import json
from pathlib import Path

import pytest

from aigateway.content import KnowledgePoint
from aigateway.practice import elo
from aigateway.practice.policy import GRADE_RANK, Graph, Student, _View, success_probability

from .make_mastery_contract import build

CONTRACT = json.loads((Path(__file__).parent / "mastery_contract.json").read_text(encoding="utf-8"))


@pytest.mark.parametrize("case", CONTRACT["successProbability"], ids=lambda c: str(c))
def test_success_probability_matches_contract(case: dict) -> None:
    assert success_probability(case["theta"], case["difficulty"], case["type"]) == pytest.approx(
        case["expected"], abs=1e-6
    )


@pytest.mark.parametrize("case", CONTRACT["prior"], ids=lambda c: str(c))
def test_prior_matches_contract(case: dict) -> None:
    points = [KnowledgePoint("k", "点", case["point"])]
    view = _View(Graph(points), Student(grade=case["student"]))
    assert view.prior("k") == case["expected"]


# ---------------------------------------------------------------- AI 精准学第一版（elo 一节）

ELO = CONTRACT["elo"]


def test_the_elo_section_is_up_to_date():
    """改了 practice/elo.py 就要重新生成：uv run python -m tests.practice.make_mastery_contract"""
    assert build() == ELO


@pytest.mark.parametrize("case", CONTRACT["prior"], ids=lambda c: str(c))
def test_elo_prior_is_the_same_grade_prior(case: dict) -> None:
    rank = GRADE_RANK[case["student"]]
    assert elo.prior(rank, GRADE_RANK[case["point"]]) == case["expected"]


@pytest.mark.parametrize("case", ELO["predict"], ids=lambda c: str(c))
def test_elo_predict_matches_contract(case: dict) -> None:
    assert elo.predict(case["theta"], case["b"], case["type"]) == pytest.approx(
        case["expected"], abs=1e-9
    )


@pytest.mark.parametrize("case", ELO["mastered"] + ELO["spinning"], ids=lambda c: str(c))
def test_elo_stop_rules_match_contract(case: dict) -> None:
    recent = [elo.Observation(o["correct"], o["heavy"], o["days"]) for o in case["recent"]]
    rule = elo.mastered if case in ELO["mastered"] else elo.spinning
    assert rule(case["theta"], recent) is case["expected"]
