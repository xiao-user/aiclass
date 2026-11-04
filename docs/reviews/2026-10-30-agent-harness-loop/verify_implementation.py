"""复现已记录的全量网关分组检查；原始验收证据保持不变。"""

from __future__ import annotations

import json
import subprocess
import sys
import tempfile
from pathlib import Path

review = Path(__file__).resolve().parent
gateway = review.parents[2] / "services" / "ai-gateway"
python = str(gateway / ".venv" / "bin" / "python")
groups = json.loads((review / "implementation-verification.json").read_text())[
    "gateway"
]["groups"]
output = Path(tempfile.mkdtemp(prefix="aiclass-gateway-check-"))
print(f"Logs: {output}", flush=True)

collected = subprocess.run(
    [python, "-m", "pytest", "--collect-only", "-q"],
    cwd=gateway,
    capture_output=True,
    text=True,
    timeout=60,
    check=False,
)
(output / "collection.log").write_text(collected.stdout + collected.stderr)
if collected.returncode:
    sys.exit(collected.returncode)
nodes = [
    line
    for line in collected.stdout.splitlines()
    if line.startswith("tests/") and "::" in line
]
if not nodes:
    raise SystemExit("No tests collected")
for node in nodes:
    file = node.split("::", 1)[0]
    owners = [
        group
        for group in groups
        if any(file == path or file.startswith(path + "/") for path in group["paths"])
    ]
    if len(owners) != 1:
        raise SystemExit(f"Test must belong to exactly one group: {node}")

results = []
for group in groups:
    command = [python, "-m", "pytest", "-q", "--tb=short", *group["paths"]]
    log_path = output / f"{group['group']:02d}.log"
    with log_path.open("w") as log:
        try:
            code = subprocess.run(
                command,
                cwd=gateway,
                stdout=log,
                stderr=subprocess.STDOUT,
                timeout=240,
                check=False,
            ).returncode
        except subprocess.TimeoutExpired:
            code = "timeout"
    result = {
        "group": group["group"],
        "paths": group["paths"],
        "exit": code,
        "log": str(log_path),
    }
    results.append(result)
    (output / "results.json").write_text(
        json.dumps(results, ensure_ascii=False, indent=2)
    )
    print(json.dumps(result, ensure_ascii=False), flush=True)
sys.exit(0 if all(result["exit"] == 0 for result in results) else 1)
