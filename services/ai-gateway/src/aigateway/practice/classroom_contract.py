"""课堂协议的判分用例（packages/classroom-protocol/contract/contract-samples.json 的 judgeCases）由网关的 judge 生成。

大屏端中枢的本地判分（apps/board/src/main/hub/core/judge.ts）读同一份用例；网关改了判分规则，跑一遍这个命令
重新生成 correct，大屏端的测试就会提醒同步（同 tests/practice/mastery_contract.json 的做法）。

    uv run python -m aigateway.practice.classroom_contract           # 只检查，不一致时退出码 1
    uv run python -m aigateway.practice.classroom_contract --write   # 按 judge 改写 correct
"""

from __future__ import annotations

import json
import sys
from pathlib import Path
from typing import Literal, cast

from ..bank import Reference
from .judge import judge

CONTRACT = (
    Path(__file__).resolve().parents[5]
    / "packages/classroom-protocol/contract/contract-samples.json"
)

Kind = Literal["choice", "number", "expression"]


def expected(case: dict) -> bool:
    return judge(Reference(cast(Kind, case["kind"]), case["key"]), case["answer"])


def stale(cases: list[dict]) -> list[dict]:
    """和网关 judge 不一致的用例。"""
    return [case for case in cases if expected(case) is not case["correct"]]


def main(argv: list[str] | None = None) -> int:
    write = "--write" in (argv if argv is not None else sys.argv[1:])
    data = json.loads(CONTRACT.read_text(encoding="utf-8"))
    wrong = stale(data["judgeCases"])
    if not wrong:
        print(f"judgeCases 和网关 judge 一致（{len(data['judgeCases'])} 条）")
        return 0
    for case in wrong:
        print(
            f"不一致：{case['kind']} key={case['key']!r} answer={case['answer']!r} 文件={case['correct']}"
        )
    if not write:
        return 1
    for case in data["judgeCases"]:
        case["correct"] = expected(case)
    CONTRACT.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(
        f"已按网关 judge 改写 {len(wrong)} 条；再跑大屏端测试（apps/board: npm test）看本地判分要不要跟着改"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
