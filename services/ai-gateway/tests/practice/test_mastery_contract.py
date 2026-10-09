"""和客户端共用的数值用例（mastery_contract.json）：答对概率的公式和年级先验。

客户端 `apps/pad/lib/features/learning/domain/mastery_model.dart` 读同一份文件；
改任何一边的常数，两边的测试会一起失败，提醒同步。
"""

import json
from pathlib import Path

import pytest

from aigateway.content import KnowledgePoint
from aigateway.practice.policy import Graph, Student, _View, success_probability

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
