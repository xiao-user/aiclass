"""Detect generated-source drift, including added/deleted files and dirty worktrees.

Run generators normally, compare their outputs to the exact input snapshot, and
leave the resulting diff available for review. No reset/clean or Git assumptions.
"""

from __future__ import annotations

import argparse
import hashlib
import subprocess
import sys
from pathlib import Path


def snapshot(project: Path) -> dict[str, str]:
    result = {}
    for path in (project / "lib").rglob("*.dart"):
        relative = path.relative_to(project)
        if path.name.endswith((".g.dart", ".freezed.dart")) or relative.parts[:3] == (
            "lib",
            "l10n",
            "generated",
        ):
            result[relative.as_posix()] = hashlib.sha256(path.read_bytes()).hexdigest()
    return result


def changes(before: dict[str, str], after: dict[str, str]) -> list[str]:
    return sorted(
        path for path in before.keys() | after.keys() if before.get(path) != after.get(path)
    )


def check(project: Path, commands: list[list[str]]) -> int:
    before = snapshot(project)
    for command in commands:
        result = subprocess.run(command, cwd=project, check=False)
        if result.returncode:
            return result.returncode if result.returncode > 0 else 1
    drift = changes(before, snapshot(project))
    if drift:
        print("Generated files changed; regenerate and include the outputs:", file=sys.stderr)
        print("\n".join(drift), file=sys.stderr)
        return 1
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--project", type=Path, required=True)
    parser.add_argument("--flutter", default="flutter")
    parser.add_argument("--dart", default="dart")
    args = parser.parse_args()
    return check(
        args.project.resolve(),
        [
            [args.flutter, "pub", "get", "--enforce-lockfile"],
            [args.dart, "run", "build_runner", "build"],
            [args.flutter, "gen-l10n"],
        ],
    )


if __name__ == "__main__":
    sys.exit(main())
