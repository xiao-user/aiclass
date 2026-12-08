from __future__ import annotations

import json
import sqlite3
from contextlib import contextmanager
from pathlib import Path

from .archive_contract import Archive, ArchivedLesson, ArchiveIndex


class Archives:
    def __init__(self, path: Path):
        self.path = path
        path.parent.mkdir(parents=True, exist_ok=True)
        path.touch(mode=0o600, exist_ok=True)
        path.chmod(0o600)
        with self.connect() as db:
            db.execute("PRAGMA journal_mode=WAL")
            db.executescript("""
                CREATE TABLE IF NOT EXISTS lesson (
                    owner TEXT NOT NULL, id TEXT NOT NULL, started INTEGER NOT NULL,
                    revision INTEGER NOT NULL, summary TEXT NOT NULL, payload TEXT NOT NULL,
                    PRIMARY KEY (owner, id)
                );
                CREATE INDEX IF NOT EXISTS lesson_history ON lesson(owner, started DESC, id DESC);
                CREATE TABLE IF NOT EXISTS figure (
                    owner TEXT NOT NULL, name TEXT NOT NULL, content BLOB NOT NULL,
                    PRIMARY KEY (owner, name)
                );
                """)

    @contextmanager
    def connect(self):
        db = sqlite3.connect(self.path)
        try:
            with db:
                yield db
        finally:
            db.close()

    def save(self, owner: str, archive: Archive, insert_only: bool = False) -> bool:
        payload = archive.model_copy(update={"schemaVersion": archive.schemaVersion})
        summary = archive.model_dump_json(
            include={
                "lessonId",
                "title",
                "className",
                "startedAt",
                "endedAt",
                "revision",
                "exerciseCount",
            }
        )
        with self.connect() as db:
            values = (
                owner,
                archive.lessonId,
                archive.startedAt,
                archive.revision,
                summary,
                payload.model_dump_json(exclude_unset=True),
            )
            if insert_only:
                cursor = db.execute(
                    "INSERT INTO lesson VALUES (?, ?, ?, ?, ?, ?) ON CONFLICT(owner, id) DO NOTHING",
                    values,
                )
                return cursor.rowcount == 1
            db.execute(
                """INSERT INTO lesson VALUES (?, ?, ?, ?, ?, ?)
                ON CONFLICT(owner, id) DO UPDATE SET
                    revision=excluded.revision, summary=excluded.summary, payload=excluded.payload
                WHERE excluded.revision >= lesson.revision""",
                values,
            )
            return True

    def list(self, owner: str, offset: int) -> dict:
        with self.connect() as db:
            rows = db.execute(
                "SELECT summary FROM lesson WHERE owner=? ORDER BY started DESC, id DESC LIMIT 31 OFFSET ?",
                (owner, offset),
            ).fetchall()
        return ArchiveIndex.model_validate(
            {"lessons": [json.loads(row[0]) for row in rows[:30]], "more": len(rows) > 30}
        ).model_dump(mode="json")

    def get(self, owner: str, lesson_id: str) -> dict | None:
        with self.connect() as db:
            row = db.execute(
                "SELECT payload FROM lesson WHERE owner=? AND id=?", (owner, lesson_id)
            ).fetchone()
        if row is None:
            return None
        archive = json.loads(row[0])
        if not isinstance(archive, dict):
            raise ValueError("Invalid stored archive")
        detail = ArchivedLesson.model_validate(
            {
                key: archive[key]
                for key in ("lessonId", "exercises", "items", "schemaVersion")
                if key in archive
            }
        )
        return detail.model_copy(update={"schemaVersion": detail.schemaVersion}).model_dump(
            mode="json", exclude_unset=True
        )

    def save_figure(self, owner: str, name: str, data: bytes) -> None:
        with self.connect() as db:
            db.execute("INSERT OR IGNORE INTO figure VALUES (?, ?, ?)", (owner, name, data))

    def figure(self, owner: str, name: str) -> bytes | None:
        with self.connect() as db:
            row = db.execute(
                "SELECT content FROM figure WHERE owner=? AND name=?", (owner, name)
            ).fetchone()
        return None if row is None else row[0]
