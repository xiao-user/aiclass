"""等价覆盖全量 pytest 的有界分组验证，避免单进程累计对象/GC 干扰退出。

运行：services/ai-gateway/.venv/bin/python docs/reviews/2026-11-02-agent-harness-independent-validation/verify_gateway.py
每组是普通 pytest 子进程；只有全部有真实 exit=0 才成功。
"""

from __future__ import annotations

import json
import os
import subprocess
import sys
import time
from pathlib import Path

review = Path(__file__).resolve().parent
root = review.parents[2]
gateway = root / "services/ai-gateway"
python = str(gateway / ".venv/bin/python")
logs = review / "checks"
logs.mkdir(exist_ok=True)
results = []


def run(label, command, timeout=180, env=None):
    started = time.monotonic()
    with (logs / f"{label}.log").open("w") as log:
        try:
            code = subprocess.run(
                command,
                cwd=gateway,
                stdout=log,
                stderr=subprocess.STDOUT,
                timeout=timeout,
                env=env,
                check=False,
            ).returncode
        except subprocess.TimeoutExpired:
            code = "timeout"
    result = {
        "label": label,
        "command": command,
        "exit": code,
        "seconds": round(time.monotonic() - started, 2),
        "log": f"checks/{label}.log",
    }
    results.append(result)
    (review / "verification.json").write_text(
        json.dumps(results, ensure_ascii=False, indent=2) + "\n"
    )
    print(json.dumps(result, ensure_ascii=False), flush=True)
    return code


if run("lint", ["make", "lint"]) != 0:
    sys.exit(1)
if run("collection", [python, "-m", "pytest", "--collect-only", "-q"], 60) != 0:
    sys.exit(1)
lines = (logs / "collection.log").read_text().splitlines()
nodes = [line for line in lines if line.startswith("tests/") and "::" in line]
files = sorted({node.split("::", 1)[0] for node in nodes})
if not nodes:
    raise SystemExit("No tests collected")
api = [p for p in files if p.startswith("tests/api/")]
groups = [api[i : i + 4] for i in range(0, len(api), 4)]
other = sorted(
    {p.rsplit("/", 1)[0] if p.count("/") > 1 else p for p in files if p not in api}
)
groups.extend([[p] for p in other])
for node in nodes:
    file = node.split("::", 1)[0]
    owners = [
        g for g in groups if any(file == p or file.startswith(p + "/") for p in g)
    ]
    if len(owners) != 1:
        raise SystemExit(f"Ambiguous coverage: {node}")
for i, group in enumerate(groups):
    env = dict(os.environ, TUTOR_DIAGNOSIS_EVIDENCE_DIR=str(review / "evidence"))
    run(
        f"pytest-{i:02d}", [python, "-m", "pytest", "-q", "--tb=short", *group], env=env
    )
print(f"Covered {len(nodes)} collected tests in {len(groups)} groups", flush=True)
sys.exit(0 if all(r["exit"] == 0 for r in results) else 1)
