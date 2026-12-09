#!/usr/bin/env python3
from __future__ import annotations

import argparse
import fcntl
import hashlib
import json
import os
import re
import shutil
import subprocess
import tarfile
import tempfile
from datetime import datetime
from pathlib import Path, PurePosixPath
from zoneinfo import ZoneInfo

ARCHIVE = re.compile(r"aiclass-\d{8}T\d{12}Z\.tar\.gz\.age")
GATEWAY_ARCHIVE = re.compile(r"/backup/gateway-data-\d{8}-\d{6}\.tar\.gz")
MANIFEST = "manifest.json"


def docker(*args: str) -> str:
    return subprocess.check_output(["docker", *args], text=True).strip()


def container(name: str) -> dict:
    info = json.loads(docker("inspect", "--type", "container", name))[0]
    if not info["State"]["Running"]:
        raise ValueError(f"{name} is stopped")
    return info


def classroom_volume(info: dict) -> Path:
    source = next(
        mount["Source"]
        for mount in info["Mounts"]
        if mount["Destination"] == "/data" and mount["Type"] == "volume"
    )
    return Path(source).resolve(strict=True)


def copy_events(source: Path, target: Path) -> None:
    with source.open("rb") as log, target.open("xb") as snapshot:
        remaining = os.fstat(log.fileno()).st_size
        while remaining:
            line = log.readline(remaining)
            if not line.endswith(b"\n"):
                break
            event = json.loads(line)
            if snapshot.tell() == 0 and (
                event.get("t") != "lesson.started" or event.get("lessonId") != source.parent.name
            ):
                raise ValueError(f"Invalid classroom log start: {source.parent.name}")
            snapshot.write(line)
            remaining -= len(line)
    if not target.stat().st_size:
        target.unlink()


def snapshot_classroom(source: Path, target: Path) -> None:
    target.mkdir()

    def copy(path: Path) -> None:
        if path.is_symlink():
            raise ValueError(f"Unexpected symlink in classroom volume: {path.name}")
        if not path.is_file() or path.name.endswith(".tmp"):
            return
        relative = path.relative_to(source)
        destination = target / relative
        destination.parent.mkdir(parents=True, exist_ok=True)
        if (
            len(relative.parts) == 3
            and relative.parts[0] == "lessons"
            and path.name == "events.jsonl"
        ):
            copy_events(path, destination)
        else:
            shutil.copyfile(path, destination)

    for entry in sorted(source.iterdir()):
        if entry.name == "files":
            continue
        copy(entry)
        if entry.is_dir():
            for path in sorted(entry.rglob("*")):
                copy(path)
    figures = source / "files"
    copy(figures)
    if figures.is_dir():
        for path in sorted(figures.rglob("*")):
            copy(path)


def hashes(root: Path) -> dict[str, str]:
    result = {}
    for path in sorted(root.rglob("*")):
        relative = path.relative_to(root).as_posix()
        if path.is_file() and relative != MANIFEST:
            digest = hashlib.sha256()
            with path.open("rb") as file:
                for chunk in iter(lambda: file.read(1024 * 1024), b""):
                    digest.update(chunk)
            result[relative] = digest.hexdigest()
    return result


def dump(path: Path, value: object) -> None:
    path.write_text(json.dumps(value, ensure_ascii=False, indent=2) + "\n", encoding="utf8")


def encrypt(stage: Path, recipients: Path, destination: Path) -> None:
    with subprocess.Popen(
        ["age", "-R", str(recipients), "-o", str(destination)], stdin=subprocess.PIPE
    ) as age:
        with tarfile.open(fileobj=age.stdin, mode="w|gz") as archive:
            for path in sorted(stage.iterdir()):
                archive.add(path, arcname=path.name)
        age.stdin.close()
        if age.wait() != 0:
            raise ValueError("Backup encryption failed")


def take(args: argparse.Namespace) -> dict:
    output = args.output.resolve()
    output.mkdir(mode=0o700, parents=True, exist_ok=True)
    now = datetime.now(ZoneInfo("UTC"))
    version = now.strftime("%Y%m%dT%H%M%S%fZ")
    final_path = output / f"aiclass-{version}.tar.gz.age"
    with (output / ".backup.lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        with (
            tempfile.TemporaryDirectory(prefix=".backup-input-", dir=args.scratch) as staging,
            tempfile.TemporaryDirectory(prefix=".partial-", dir=output) as partial,
        ):
            stage = Path(staging)
            classroom = container(args.classroom)
            gateway = container(args.gateway)
            snapshot_classroom(classroom_volume(classroom), stage / "classroom")
            path = docker("exec", gateway["Id"], "python", "-m", "aigateway.ops.backup", "now")
            if not GATEWAY_ARCHIVE.fullmatch(path):
                raise ValueError("Gateway did not return a backup archive path")
            docker("cp", f"{gateway['Id']}:{path}", str(stage / "gateway.tar.gz"))
            dump(
                stage / "runtime.json",
                {
                    name: {
                        "image": info["Config"]["Image"],
                        "imageId": info["Image"],
                        "env": info["Config"]["Env"],
                    }
                    for name, info in [("classroom", classroom), ("gateway", gateway)]
                },
            )
            files = hashes(stage)
            dump(stage / MANIFEST, {"version": 1, "createdAt": now.isoformat(), "files": files})
            encrypted = Path(partial) / final_path.name
            encrypt(stage, args.recipients, encrypted)
            with encrypted.open("rb") as backup:
                os.fsync(backup.fileno())
            encrypted.replace(final_path)
        archives = sorted(path for path in output.iterdir() if ARCHIVE.fullmatch(path.name))
        for old in archives[: -args.keep]:
            old.unlink()
    return {"archive": final_path.name, "files": len(files), "bytes": final_path.stat().st_size}


def extract(stream, target: Path) -> None:
    with tarfile.open(fileobj=stream, mode="r|gz") as archive:
        for entry in archive:
            name = PurePosixPath(entry.name)
            if (
                name.is_absolute()
                or not name.parts
                or ".." in name.parts
                or not (entry.isdir() or entry.isfile())
            ):
                raise ValueError("Unexpected path in recovery archive")
            destination = target.joinpath(*name.parts)
            if entry.isdir():
                destination.mkdir(parents=True, exist_ok=True)
                continue
            destination.parent.mkdir(parents=True, exist_ok=True)
            with archive.extractfile(entry) as source, destination.open("xb") as output:
                shutil.copyfileobj(source, output)


def restore(args: argparse.Namespace) -> dict:
    target = args.target.absolute()
    if target.exists() or target.is_symlink():
        raise ValueError("Restore requires a new directory")
    with tempfile.TemporaryDirectory(prefix=".restore-", dir=target.parent) as temporary:
        staging = Path(temporary) / "data"
        staging.mkdir()
        with subprocess.Popen(
            ["age", "-d", "-i", str(args.identity), str(args.archive)], stdout=subprocess.PIPE
        ) as age:
            try:
                extract(age.stdout, staging)
                while age.stdout.read(1024 * 1024):
                    pass
            finally:
                age.stdout.close()
            if age.wait() != 0:
                raise ValueError("Backup authentication failed")
        manifest = json.loads((staging / MANIFEST).read_text(encoding="utf8"))
        if (
            manifest.get("version") != 1
            or not {"gateway.tar.gz", "runtime.json"}.issubset(manifest.get("files", {}))
            or not (staging / "classroom").is_dir()
            or hashes(staging) != manifest["files"]
        ):
            raise ValueError("Backup manifest does not match restored files")
        staging.rename(target)
    return {"destination": str(target), "files": len(manifest["files"])}


def main() -> None:
    os.umask(0o077)
    parser = argparse.ArgumentParser()
    modes = parser.add_subparsers(dest="mode", required=True)
    backup = modes.add_parser("take")
    backup.add_argument("--gateway", required=True)
    backup.add_argument("--classroom", required=True)
    backup.add_argument("--recipients", type=Path, required=True)
    backup.add_argument("--output", type=Path, required=True)
    backup.add_argument("--scratch", type=Path)
    backup.add_argument("--keep", type=int, default=30)
    recovery = modes.add_parser("restore")
    recovery.add_argument("--identity", type=Path, required=True)
    recovery.add_argument("archive", type=Path)
    recovery.add_argument("target", type=Path)
    args = parser.parse_args()
    if args.mode == "take" and args.keep < 1:
        parser.error("--keep must be at least 1")
    try:
        print(json.dumps((take if args.mode == "take" else restore)(args), ensure_ascii=False))
    except (
        ValueError,
        OSError,
        StopIteration,
        tarfile.TarError,
        subprocess.CalledProcessError,
    ) as error:
        raise SystemExit(f"Backup operation failed: {error}") from None


if __name__ == "__main__":
    main()
