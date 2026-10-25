"""Check the built gateway's health and the same connection endpoint as the App."""

from __future__ import annotations

import argparse
import json
import sys
import time
from urllib.request import urlopen


def check(base: str, wait_s: float = 30) -> int:
    deadline = time.monotonic() + wait_s
    while True:
        try:
            with urlopen(base + "/healthz", timeout=2) as response:
                health = json.load(response)
                if not isinstance(health, dict) or health.get("status") != "ok":
                    raise ValueError("unhealthy response")
            with urlopen(base + "/v1/whoami", timeout=2) as response:
                client = json.load(response)
                if not isinstance(client, dict) or not isinstance(client.get("client"), str):
                    raise ValueError("invalid connection response")
            return 0
        except (OSError, ValueError):
            if time.monotonic() >= deadline:
                print("Gateway health/connection check failed", file=sys.stderr)
                return 1
            time.sleep(min(1, max(0, deadline - time.monotonic())))


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("base_url")
    args = parser.parse_args()
    return check(args.base_url.rstrip("/"))


if __name__ == "__main__":
    sys.exit(main())
