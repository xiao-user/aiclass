import hashlib
import os
import subprocess
import sys
from pathlib import Path

import pytest

SCRIPT = Path(__file__).resolve().parents[1] / "deploy" / "activate-release.sh"
REVISION = "1" * 40
DOMAIN = "api.example.test"
IMAGE_IDS = f"sha256:{'2' * 64} amd64\nsha256:{'3' * 64} amd64\n"

COMMANDS = """
import os
import sys
from pathlib import Path

name = Path(sys.argv[0]).name
args = sys.argv[1:]
root = Path(os.environ["TEST_RELEASE_ROOT"])
with (root / "calls").open("a") as log:
    print(name, *args, file=log)
if name == "flock":
    raise SystemExit(0)
if name == "sudo":
    assert args[0] == "-n" and args[1].startswith("--preserve-env=")
    names = args[1].split("=", 1)[1].split(",")
    assert {"GATEWAY_DOMAIN", "GATEWAY_IMAGE", "GATEWAY_CADDY_IMAGE", "GATEWAY_ENV_FILE"} <= set(names)
    os.environ["TEST_USING_SUDO"] = "1"
    os.execvp(args[2], args[2:])
if name == "curl":
    if args[-1].endswith("/v1/whoami"):
        print("401", end="")
    elif os.environ["TEST_FAIL_HEALTH"] == "1" and not (root / "rolled-back").exists():
        raise SystemExit(22)
    else:
        print('{"status":"ok"}')
    raise SystemExit(0)

match args[0]:
    case "info":
        if os.environ["TEST_SUDO_REQUIRED"] == "1" and not os.environ.get("TEST_USING_SUDO"):
            raise SystemExit(1)
    case "ps":
        print("old-gateway" if args[-1].endswith("gateway") else "old-caddy")
    case "inspect":
        if args[-1] == "old-caddy":
            print("GATEWAY_DOMAIN=old.example.test" if ".Config.Env" in args[2] else "caddy:old")
        elif "config_files" in args[2]:
            print(root / "previous.yml")
        else:
            print("aiclass-gateway:old")
    case "image":
        if os.environ["TEST_BAD_IMAGE"] == "1":
            print("unexpected id")
        else:
            print((root / "expected-images").read_text(), end="")
    case "compose":
        if "up" in args:
            assert "--no-build" in args and "--pull" in args
            if os.environ["GATEWAY_IMAGE"] == "aiclass-gateway:old":
                assert os.environ["GATEWAY_CADDY_IMAGE"] == "caddy:old"
                assert os.environ["GATEWAY_DOMAIN"] == "old.example.test"
                (root / "rolled-back").touch()
            else:
                assert os.environ["GATEWAY_CADDY_IMAGE"].startswith("aiclass-caddy:")
"""


@pytest.fixture
def release(tmp_path):
    incoming = tmp_path / "incoming"
    incoming.mkdir()
    (tmp_path / "releases").mkdir()
    (tmp_path / "previous.yml").touch()
    (tmp_path / "expected-images").write_text(IMAGE_IDS)
    payload = {
        "revision": REVISION + "\n",
        "images": IMAGE_IDS,
        "images.tar": "test archive",
        "Caddyfile": "test caddy",
        "docker-compose.yml": "test compose",
    }
    for name, contents in payload.items():
        (incoming / name).write_text(contents)
    (incoming / "SHA256SUMS").write_text(
        "".join(
            f"{hashlib.sha256(text.encode()).hexdigest()}  {name}\n"
            for name, text in payload.items()
        )
    )
    for name in ("docker", "curl", "flock", "sudo"):
        command = tmp_path / name
        command.write_text("#!/usr/bin/env python3\n" + COMMANDS)
        command.chmod(0o700)
    return tmp_path, incoming


def activate(release, *, fail_health=False, bad_image=False, sudo_required=False):
    root, incoming = release
    return subprocess.run(
        ["bash", str(SCRIPT), str(root), str(incoming), REVISION, DOMAIN],
        env={
            **os.environ,
            "PATH": os.pathsep.join(
                (str(root), str(Path(sys.executable).parent), os.environ["PATH"])
            ),
            "TEST_RELEASE_ROOT": str(root),
            "TEST_FAIL_HEALTH": str(int(fail_health)),
            "TEST_BAD_IMAGE": str(int(bad_image)),
            "TEST_SUDO_REQUIRED": str(int(sudo_required)),
        },
        capture_output=True,
        text=True,
        timeout=10,
    )


@pytest.mark.parametrize("sudo_required", [False, True])
def test_verifies_and_backups_before_activating_an_offline_release(release, sudo_required):
    root, _ = release
    result = activate(release, sudo_required=sudo_required)
    assert result.returncode == 0, result.stdout + result.stderr
    calls = (root / "calls").read_text()
    assert calls.index("aigateway.ops.backup now") < calls.index(" up -d")
    assert "https://api.example.test/v1/whoami" in calls
    assert not (root / "rolled-back").exists()


def test_failing_health_check_restores_previous_release_and_address(release):
    root, _ = release
    assert activate(release, fail_health=True).returncode != 0
    assert (root / "rolled-back").is_file()
    assert "https://old.example.test/v1/whoami" in (root / "calls").read_text()


@pytest.mark.parametrize("image_mismatch", [False, True])
def test_does_not_replace_running_service_on_invalid_bundle(release, image_mismatch):
    root, incoming = release
    if not image_mismatch:
        (incoming / "images.tar").write_text("corrupted transfer")
    assert activate(release, bad_image=image_mismatch).returncode != 0
    assert " up -d" not in (root / "calls").read_text()
