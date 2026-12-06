from __future__ import annotations

import json
import sqlite3
from contextlib import contextmanager
from pathlib import Path

from pydantic import BaseModel, ConfigDict, Field


class ArchiveSummary(BaseModel):
    model_config = ConfigDict(extra="forbid", strict=True)

    lessonId: str = Field(pattern=r"^les_[A-Za-z0-9_-]{1,76}$")
    title: str | None = None
    className: str
    startedAt: int = Field(ge=0)
    endedAt: int | None = Field(default=None, ge=0)
    revision: int = Field(ge=0)
    exerciseCount: int = Field(ge=1)


class Archive(ArchiveSummary):
    exercises: list[dict] = Field(min_length=1)
    items: list[dict] = Field(min_length=1)
    events: list[dict] = Field(min_length=1)
    figures: list[str] = Field(max_length=4096)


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

    def save(self, owner: str, archive: Archive) -> None:
        summary = archive.model_dump_json(exclude={"exercises", "items", "events", "figures"})
        with self.connect() as db:
            db.execute(
                """INSERT INTO lesson VALUES (?, ?, ?, ?, ?, ?)
                ON CONFLICT(owner, id) DO UPDATE SET
                    revision=excluded.revision, summary=excluded.summary, payload=excluded.payload
                WHERE excluded.revision >= lesson.revision""",
                (
                    owner,
                    archive.lessonId,
                    archive.startedAt,
                    archive.revision,
                    summary,
                    archive.model_dump_json(),
                ),
            )

    def list(self, owner: str, offset: int) -> dict:
        with self.connect() as db:
            rows = db.execute(
                "SELECT summary FROM lesson WHERE owner=? ORDER BY started DESC, id DESC LIMIT 31 OFFSET ?",
                (owner, offset),
            ).fetchall()
        return {"lessons": [json.loads(row[0]) for row in rows[:30]], "more": len(rows) > 30}

    def get(self, owner: str, lesson_id: str) -> dict | None:
        with self.connect() as db:
            row = db.execute(
                "SELECT payload FROM lesson WHERE owner=? AND id=?", (owner, lesson_id)
            ).fetchone()
        if row is None:
            return None
        archive = json.loads(row[0])
        return {key: archive[key] for key in ("lessonId", "exercises", "items")}

    def save_figure(self, owner: str, name: str, data: bytes) -> None:
        with self.connect() as db:
            db.execute("INSERT OR IGNORE INTO figure VALUES (?, ?, ?)", (owner, name, data))

    def figure(self, owner: str, name: str) -> bytes | None:
        with self.connect() as db:
            row = db.execute(
                "SELECT content FROM figure WHERE owner=? AND name=?", (owner, name)
            ).fetchone()
        return None if row is None else row[0]
