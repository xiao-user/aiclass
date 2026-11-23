"""学习数据的定时备份：把 DATA_DIR 打成一个压缩包放进 BACKUP_DIR，留最近几份；能还原成数据目录并逐库校验。

SQLite 走在线备份接口，网关正在写也能拿到一致的快照；其他文件原样拷，写到一半的 SQLite 附属文件
（-journal / -wal / -shm）不拷。网关在跑就按间隔自动备份（`BackupSchedule`），也可以手动：

    python -m aigateway.ops.backup now                   立刻备份一次
    python -m aigateway.ops.backup check [包]            还原到临时目录，校验并和现在的数据对行数
    python -m aigateway.ops.backup restore 包 目标目录    还原到一个空目录（网关停着时再换成 DATA_DIR）
"""

from __future__ import annotations

import argparse
import logging
import re
import shutil
import sqlite3
import sys
import tarfile
import tempfile
import threading
from collections.abc import Callable
from contextlib import closing
from dataclasses import dataclass
from datetime import datetime, timedelta
from pathlib import Path

log = logging.getLogger(__name__)

ARCHIVE_NAME = re.compile(r"gateway-data-(\d{8}-\d{6})\.tar\.gz")
STAMP = "%Y%m%d-%H%M%S"
DATABASE_SUFFIXES = frozenset({".sqlite3", ".sqlite", ".db"})
SIDECAR_SUFFIXES = ("-journal", "-wal", "-shm")

Rows = dict[str, dict[str, int]]


class BackupError(RuntimeError):
    pass


@dataclass(frozen=True)
class Restored:
    directory: Path
    files: int
    rows: Rows


def archive_name(now: datetime) -> str:
    return f"gateway-data-{now.strftime(STAMP)}.tar.gz"


def archives(backup_dir: Path) -> list[Path]:
    """BACKUP_DIR 里的备份包，旧的在前。别的文件不认。"""
    if not backup_dir.is_dir():
        return []
    return sorted(path for path in backup_dir.iterdir() if ARCHIVE_NAME.fullmatch(path.name))


def taken_at(archive: Path) -> datetime:
    found = ARCHIVE_NAME.fullmatch(archive.name)
    if found is None:
        raise BackupError(f"不是备份包：{archive.name}")
    return datetime.strptime(found.group(1), STAMP)


def due(backup_dir: Path, now: datetime, every: timedelta) -> bool:
    existing = archives(backup_dir)
    return not existing or now - taken_at(existing[-1]) >= every


def snapshot(data_dir: Path, backup_dir: Path, *, now: datetime) -> Path:
    """打一个包，校验过的才放进 BACKUP_DIR（先写临时文件再改名，不会留下半个包）。"""
    if not data_dir.is_dir():
        raise BackupError(f"数据目录不存在：{data_dir}")
    if backup_dir.resolve().is_relative_to(data_dir.resolve()):
        raise BackupError("BACKUP_DIR 不能放在 DATA_DIR 里面，否则备份会把旧备份也打进去")
    backup_dir.mkdir(parents=True, exist_ok=True)
    target = backup_dir / archive_name(now)
    with tempfile.TemporaryDirectory(prefix=".partial-", dir=backup_dir) as work:
        staging = Path(work) / target.name.removesuffix(".tar.gz")
        copy_data(data_dir, staging)
        count_rows(staging, verify=True)
        packed = Path(work) / target.name
        with tarfile.open(packed, "w:gz") as tar:
            tar.add(staging, arcname=staging.name)
        packed.replace(target)
    return target


def copy_data(source: Path, target: Path) -> int:
    target.mkdir(parents=True)
    copied = 0
    for path in sorted(source.rglob("*")):
        destination = target / path.relative_to(source)
        if path.is_dir():
            destination.mkdir(parents=True, exist_ok=True)
            continue
        if path.name.endswith(SIDECAR_SUFFIXES):
            continue
        destination.parent.mkdir(parents=True, exist_ok=True)
        try:
            if path.suffix in DATABASE_SUFFIXES:
                _copy_database(path, destination)
            else:
                shutil.copy2(path, destination)
        except FileNotFoundError:
            # 拷的时候网关刚好把它清掉了（过期的图片、备课缓存），这一份里就不要它。
            continue
        except sqlite3.DatabaseError as error:
            raise BackupError(f"{path.relative_to(source).as_posix()} 拷不出来：{error}") from error
        copied += 1
    return copied


def _copy_database(source: Path, destination: Path) -> None:
    with (
        closing(sqlite3.connect(_read_only(source), uri=True, timeout=30)) as src,
        closing(sqlite3.connect(destination)) as dst,
    ):
        src.backup(dst)


def _read_only(path: Path) -> str:
    return f"{path.resolve().as_uri()}?mode=ro"


def count_rows(directory: Path, *, verify: bool = False) -> Rows:
    """目录里每个 SQLite 库每张表的行数；verify 时先做完整性检查，不通过就抛 BackupError。"""
    rows: Rows = {}
    for path in sorted(directory.rglob("*")):
        if path.suffix not in DATABASE_SUFFIXES or not path.is_file():
            continue
        name = path.relative_to(directory).as_posix()
        try:
            rows[name] = _table_rows(path, verify=verify)
        except sqlite3.DatabaseError as error:
            raise BackupError(f"{name} 打不开：{error}") from error
    return rows


def _table_rows(path: Path, *, verify: bool) -> dict[str, int]:
    with closing(sqlite3.connect(_read_only(path), uri=True, timeout=30)) as db:
        if verify:
            verdict = db.execute("pragma integrity_check").fetchone()[0]
            if verdict != "ok":
                raise BackupError(f"{path.name} 没通过完整性检查：{verdict}")
        tables = [
            row[0]
            for row in db.execute(
                "select name from sqlite_master where type = 'table' order by name"
            )
        ]
        return {
            table: db.execute(
                'select count(*) from "{}"'.format(table.replace('"', '""'))
            ).fetchone()[0]
            for table in tables
        }


def restore(archive: Path, target: Path) -> Restored:
    """把备份包还原到 target（不存在或是空目录），逐库做完整性检查。不碰正在用的数据目录。"""
    if target.exists() and any(target.iterdir()):
        raise BackupError(f"还原目标不是空目录：{target}")
    target.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix=".restore-", dir=target.parent) as work:
        try:
            with tarfile.open(archive, "r:gz") as tar:
                tar.extractall(work, filter="data")
        except tarfile.TarError as error:
            raise BackupError(f"备份包解不开：{archive.name}：{error}") from error
        tops = list(Path(work).iterdir())
        if len(tops) != 1 or not tops[0].is_dir():
            raise BackupError(f"备份包里应该只有一个目录：{archive.name}")
        if target.exists():
            target.rmdir()
        tops[0].replace(target)
    files = sum(1 for path in target.rglob("*") if path.is_file())
    return Restored(target, files, count_rows(target, verify=True))


def prune(backup_dir: Path, keep: int) -> list[Path]:
    existing = archives(backup_dir)
    stale = existing[: max(0, len(existing) - keep)]
    for archive in stale:
        archive.unlink()
    return stale


class BackupSchedule:
    """网关在跑就按间隔备份：启动时没有备份或上一份太旧就先补一次，之后每隔 poll_s 看一眼。"""

    def __init__(
        self,
        data_dir: Path,
        backup_dir: Path,
        *,
        keep: int,
        every: timedelta,
        now: Callable[[], datetime] = datetime.now,
        poll_s: float = 3600.0,
    ) -> None:
        self.data_dir = data_dir
        self.backup_dir = backup_dir
        self.keep = keep
        self.every = every
        self._now = now
        self._poll_s = poll_s
        self._stop = threading.Event()

    def run_once(self) -> Path | None:
        now = self._now()
        if not due(self.backup_dir, now, self.every):
            return None
        archive = snapshot(self.data_dir, self.backup_dir, now=now)
        removed = prune(self.backup_dir, self.keep)
        log.info(
            "backup written",
            extra={
                "archive": str(archive),
                "bytes": archive.stat().st_size,
                "pruned": len(removed),
            },
        )
        return archive

    def start(self) -> threading.Thread:
        thread = threading.Thread(target=self._loop, name="backup", daemon=True)
        thread.start()
        return thread

    def stop(self) -> None:
        self._stop.set()

    def _loop(self) -> None:
        while not self._stop.is_set():
            try:
                self.run_once()
            except Exception:
                # 备份失败不影响讲题：错误留在日志里，过 poll_s 再试。
                log.exception("backup failed", extra={"backup_dir": str(self.backup_dir)})
            self._stop.wait(self._poll_s)


def check(archive: Path, live_dir: Path) -> str:
    """还原到临时目录，校验，再和现在的数据目录对一遍行数，返回给人看的报告。"""
    with tempfile.TemporaryDirectory(prefix="aiclass-restore-") as work:
        restored = restore(archive, Path(work) / "data")
        live = count_rows(live_dir) if live_dir.is_dir() else {}
        age = datetime.now() - taken_at(archive)
        lines = [
            f"备份 {archive.name}（{archive.stat().st_size / 1024:.0f} KB，"
            f"{age.total_seconds() / 3600:.1f} 小时前）",
            f"还原到临时目录：{restored.files} 个文件，"
            f"{len(restored.rows)} 个 SQLite 库全部通过完整性检查",
        ]
        for name, tables in restored.rows.items():
            for table, count in tables.items():
                now_count = live.get(name, {}).get(table)
                lines.append(
                    f"  {name} · {table}：备份 {count} 行，现在 "
                    f"{'没有这张表' if now_count is None else f'{now_count} 行'}"
                )
        return "\n".join(lines)


def main(argv: list[str] | None = None) -> int:
    from ..config import Settings

    parser = argparse.ArgumentParser(prog="python -m aigateway.ops.backup")
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("now", help="立刻备份一次（不管上一份多新）")
    checking = commands.add_parser("check", help="还原最新（或指定的）备份到临时目录并校验")
    checking.add_argument("archive", nargs="?", type=Path)
    restoring = commands.add_parser("restore", help="把一个备份还原到空目录并校验")
    restoring.add_argument("archive", type=Path)
    restoring.add_argument("target", type=Path)
    args = parser.parse_args(argv)

    settings = Settings()
    if settings.backup_dir is None:
        print("没有配置 BACKUP_DIR（见 .env.example）", file=sys.stderr)
        return 2
    try:
        if args.command == "now":
            archive = snapshot(settings.data_dir, settings.backup_dir, now=datetime.now())
            prune(settings.backup_dir, settings.backup_keep)
            print(archive)
            return 0
        if args.command == "restore":
            restored = restore(args.archive, args.target)
            print(
                f"还原到 {restored.directory}：{restored.files} 个文件，SQLite 库都通过完整性检查"
            )
            return 0
        archive = args.archive or next(reversed(archives(settings.backup_dir)), None)
        if archive is None:
            print(f"{settings.backup_dir} 里还没有备份", file=sys.stderr)
            return 2
        print(check(archive, settings.data_dir))
        return 0
    except BackupError as error:
        print(f"备份不可用：{error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
