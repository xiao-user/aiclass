"""课堂协议的判分用例和网关 judge 一致（大屏端本地判分读同一份用例）。不一致时跑
`uv run python -m aigateway.practice.classroom_contract --write` 重新生成，再跑大屏端的测试。"""

import json

import pytest

from aigateway.practice.classroom_contract import CONTRACT, expected, main

CASES = json.loads(CONTRACT.read_text(encoding="utf-8"))["judgeCases"]


@pytest.mark.parametrize("case", CASES, ids=lambda c: f"{c['kind']}:{c['key']}:{c['answer']}")
def test_contract_matches_gateway_judge(case: dict) -> None:
    assert expected(case) is case["correct"]


def test_check_command_reports_consistency(capsys) -> None:
    assert main([]) == 0
    assert "一致" in capsys.readouterr().out
