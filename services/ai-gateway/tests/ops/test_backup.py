"""学习数据备份：快照一致、能还原并校验、只留最近几份、到点才备、坏的不会混进来。"""

import sqlite3
import tarfile
import time
from contextlib import closing
from datetime import datetime, timedelta

import pytest

from aigateway.learning import LearningRecords
from aigateway.main import create_app
from aigateway.ops.backup import (
    BackupError,
    BackupSchedule,
    archive_name,
    archives,
    count_rows,
    due,
    main,
    prune,
    restore,
    snapshot,
    taken_at,
)

NOW = datetime(2026, 11, 23, 3, 30)


def make_data(root):
    root.mkdir(parents=True)
    with closing(sqlite3.connect(root / "harness.sqlite3")) as db:
        db.execute("create table tasks (id text primary key, checkpoint text)")
        db.executemany("insert into tasks values (?, ?)", [(f"t{i}", "{}") for i in range(5)])
        db.commit()
    (root / "usage").mkdir()
    (root / "usage" / "2026-11-23.jsonl").write_text('{"in": 1}\n', encoding="utf-8")
    (root / "files").mkdir()
    (root / "practice").mkdir()
    (root / "practice" / "cache.db-shm").write_bytes(b"shared memory index")
    return root


def test_a_snapshot_restores_to_the_same_rows_and_files(tmp_path):
    data = make_data(tmp_path / "data")
    archive = snapshot(data, tmp_path / "backups", now=NOW)
    assert archive.name == "gateway-data-20261123-033000.tar.gz"

    restored = restore(archive, tmp_path / "restored")

    assert restored.rows == {"harness.sqlite3": {"tasks": 5}}
    assert restored.files == 2
    assert (restored.directory / "usage" / "2026-11-23.jsonl").read_text() == '{"in": 1}\n'
    assert (restored.directory / "files").is_dir()
    assert not (restored.directory / "practice" / "cache.db-shm").exists()


def test_cross_device_learning_records_survive_backup_and_restore(tmp_path):
    data = make_data(tmp_path / "data")
    learning = LearningRecords(data / "learning.sqlite3")
    learning.apply(
        "student/example",
        0,
        [
            {
                "kind": "practiceRecord",
                "id": "practice-1",
                "updatedAt": datetime.now().astimezone(),
                "deleted": False,
                "payload": {"id": "practice-1", "outcome": "independent"},
            }
        ],
    )

    archive = snapshot(data, tmp_path / "backups", now=NOW)
    restored = restore(archive, tmp_path / "restored")

    assert restored.rows["learning.sqlite3"]["learning_record"] == 1
    generation, records, cursor, has_more = LearningRecords(
        restored.directory / "learning.sqlite3"
    ).read("student/example", after=0, limit=10)
    assert generation == 0
    assert [record.id for record in records] == ["practice-1"]
    assert cursor == 1
    assert has_more is False


def test_a_snapshot_taken_during_an_open_write_holds_only_committed_rows(tmp_path):
    data = make_data(tmp_path / "data")
    with closing(sqlite3.connect(data / "harness.sqlite3")) as writer:
        writer.execute("insert into tasks values ('half-done', '{}')")
        assert (data / "harness.sqlite3-journal").exists()
        archive = snapshot(data, tmp_path / "backups", now=NOW)
        writer.rollback()

    restored = restore(archive, tmp_path / "restored")
    assert restored.rows["harness.sqlite3"]["tasks"] == 5
    assert not (restored.directory / "harness.sqlite3-journal").exists()


def test_a_broken_database_fails_the_backup_and_leaves_nothing_behind(tmp_path):
    data = make_data(tmp_path / "data")
    (data / "broken.sqlite3").write_bytes(b"not a database" * 100)

    with pytest.raises(BackupError, match=r"broken\.sqlite3"):
        snapshot(data, tmp_path / "backups", now=NOW)

    assert list((tmp_path / "backups").iterdir()) == []


def damage_an_index_page(path):
    with closing(sqlite3.connect(path)) as db:
        db.execute("create index tasks_checkpoint on tasks (checkpoint)")
        rows = [(f"x{i}", f"checkpoint-{i:05d}") for i in range(2000)]
        db.executemany("insert into tasks values (?, ?)", rows)
        db.commit()
        root = db.execute(
            "select rootpage from sqlite_master where name = 'tasks_checkpoint'"
        ).fetchone()[0]
        page_size = db.execute("pragma page_size").fetchone()[0]
    raw = bytearray(path.read_bytes())
    header = (root - 1) * page_size
    raw[header] = 0x0A if raw[header] == 0x02 else 0x02
    path.write_bytes(raw)


def test_a_database_damaged_on_disk_never_becomes_a_backup(tmp_path):
    data = make_data(tmp_path / "data")
    damage_an_index_page(data / "harness.sqlite3")

    with pytest.raises(BackupError, match="完整性检查"):
        snapshot(data, tmp_path / "backups", now=NOW)

    assert archives(tmp_path / "backups") == []


def test_the_backup_folder_may_not_live_inside_the_data_folder(tmp_path):
    data = make_data(tmp_path / "data")
    with pytest.raises(BackupError, match="不能放在"):
        snapshot(data, data / "backups", now=NOW)


def test_restore_never_writes_into_a_folder_that_already_has_data(tmp_path):
    data = make_data(tmp_path / "data")
    archive = snapshot(data, tmp_path / "backups", now=NOW)
    with closing(sqlite3.connect(data / "harness.sqlite3")) as db:
        db.execute("insert into tasks values ('after-backup', '{}')")
        db.commit()

    with pytest.raises(BackupError, match="不是空目录"):
        restore(archive, data)

    assert count_rows(data) == {"harness.sqlite3": {"tasks": 6}}


def test_restore_rejects_archives_that_reach_outside_the_target(tmp_path):
    evil = tmp_path / "backups" / archive_name(NOW)
    evil.parent.mkdir()
    payload = tmp_path / "payload.txt"
    payload.write_text("x")
    with tarfile.open(evil, "w:gz") as tar:
        tar.add(payload, arcname="../escaped.txt")

    with pytest.raises(BackupError):
        restore(evil, tmp_path / "out" / "restored")

    assert not (tmp_path / "out" / "escaped.txt").exists()


def test_only_the_newest_archives_are_kept_and_other_files_are_left_alone(tmp_path):
    backups = tmp_path / "backups"
    backups.mkdir()
    for day in range(1, 6):
        (backups / archive_name(NOW.replace(day=day))).write_bytes(b"")
    (backups / "notes.txt").write_text("mine")

    removed = prune(backups, keep=3)

    assert [taken_at(path).day for path in removed] == [1, 2]
    assert [taken_at(path).day for path in archives(backups)] == [3, 4, 5]
    assert (backups / "notes.txt").exists()


def test_a_backup_is_due_when_there_is_none_or_the_newest_is_old_enough(tmp_path):
    backups = tmp_path / "backups"
    every = timedelta(hours=24)
    assert due(backups, NOW, every)
    backups.mkdir()
    (backups / archive_name(NOW)).write_bytes(b"")
    assert not due(backups, NOW + timedelta(hours=23), every)
    assert due(backups, NOW + timedelta(hours=24), every)


def test_the_schedule_backs_up_once_per_interval_and_prunes(tmp_path, clock):
    data = make_data(tmp_path / "data")
    backups = tmp_path / "backups"
    schedule = BackupSchedule(data, backups, keep=2, every=timedelta(hours=24), now=clock)

    first = schedule.run_once()
    assert first is not None
    assert schedule.run_once() is None
    for _ in range(2):
        clock.advance(24 * 3600)
        assert schedule.run_once() is not None

    assert len(archives(backups)) == 2
    assert not first.exists()


def test_the_gateway_backs_up_on_start_when_a_backup_folder_is_set(settings, tmp_path):
    backups = tmp_path / "backups"
    app = create_app(settings.model_copy(update={"backup_dir": backups}))
    try:
        deadline = time.monotonic() + 10
        while not archives(backups) and time.monotonic() < deadline:
            time.sleep(0.05)
        (archive,) = archives(backups)
        assert "tasks" in restore(archive, tmp_path / "restored").rows["harness.sqlite3"]
    finally:
        app.state.backups.stop()


def test_the_gateway_does_not_back_up_without_a_backup_folder(settings):
    assert create_app(settings).state.backups is None


def test_the_command_line_backs_up_now_and_checks_the_newest(tmp_path, monkeypatch, capsys):
    data = make_data(tmp_path / "data")
    monkeypatch.chdir(tmp_path)
    monkeypatch.setenv("DATA_DIR", str(data))
    monkeypatch.setenv("BACKUP_DIR", str(tmp_path / "backups"))

    assert main(["now"]) == 0
    assert main(["check"]) == 0

    out = capsys.readouterr().out
    assert "1 个 SQLite 库全部通过完整性检查" in out
    assert "harness.sqlite3 · tasks：备份 5 行，现在 5 行" in out


def test_the_command_line_restores_into_an_empty_folder_only(tmp_path, monkeypatch, capsys):
    data = make_data(tmp_path / "data")
    monkeypatch.chdir(tmp_path)
    monkeypatch.setenv("DATA_DIR", str(data))
    monkeypatch.setenv("BACKUP_DIR", str(tmp_path / "backups"))
    assert main(["now"]) == 0
    (archive,) = archives(tmp_path / "backups")

    assert main(["restore", str(archive), str(data)]) == 1
    assert main(["restore", str(archive), str(tmp_path / "data.restored")]) == 0

    assert count_rows(tmp_path / "data.restored") == count_rows(data)
    assert "还原目标不是空目录" in capsys.readouterr().err


def test_the_command_line_says_when_no_backup_folder_is_configured(tmp_path, monkeypatch, capsys):
    monkeypatch.chdir(tmp_path)
    monkeypatch.delenv("BACKUP_DIR", raising=False)
    assert main(["now"]) == 2
    assert "BACKUP_DIR" in capsys.readouterr().err
