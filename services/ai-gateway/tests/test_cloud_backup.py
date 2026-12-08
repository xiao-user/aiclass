import io
import runpy
import tarfile
from pathlib import Path

import pytest

backup = runpy.run_path(str(Path(__file__).resolve().parents[1] / "deploy/cloud-backup.py"))


def test_classroom_snapshot_reads_references_before_figures(tmp_path, monkeypatch):
    source = tmp_path / "live"
    figures = source / "files"
    figures.mkdir(parents=True)
    state = source / "prepared.bin"
    state.write_bytes(b"new saved question")
    lesson = source / "lessons" / "les_test"
    lesson.mkdir(parents=True)
    prefix = b'{"t":"lesson.started","lessonId":"les_test"}\n{"t":"student.joined"}\n'
    (lesson / "events.jsonl").write_bytes(prefix + b'{"t":')
    late_figure = figures / "new.png"
    shutil = backup["shutil"]
    copyfile = shutil.copyfile

    def capture(path, destination):
        if path == state:
            late_figure.write_bytes(b"linked image")
        return copyfile(path, destination)

    monkeypatch.setattr(shutil, "copyfile", capture)
    destination = tmp_path / "snapshot"
    backup["snapshot_classroom"](source, destination)
    assert (destination / "prepared.bin").read_bytes() == state.read_bytes()
    assert (destination / "files/new.png").read_bytes() == late_figure.read_bytes()
    assert (destination / "lessons/les_test/events.jsonl").read_bytes() == prefix


@pytest.mark.parametrize("member_name", ["../outside", "/outside", "storage/../../outside"])
def test_restore_rejects_paths_outside_recovery_directory(tmp_path, member_name):
    stream = io.BytesIO()
    with tarfile.open(fileobj=stream, mode="w:gz") as archive:
        entry = tarfile.TarInfo(member_name)
        entry.size = 1
        archive.addfile(entry, io.BytesIO(b"x"))
    stream.seek(0)
    with pytest.raises(ValueError, match="Unexpected path"):
        backup["extract"](stream, tmp_path)
    assert not list(tmp_path.iterdir())
