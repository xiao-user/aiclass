from __future__ import annotations

import json
import sqlite3
from dataclasses import dataclass
from hashlib import sha256
from pathlib import Path
from typing import Any


class GenerationConflict(RuntimeError):
    pass


@dataclass(frozen=True)
class StoredRecord:
    kind: str
    id: str
    updated_at: int
    digest: str
    deleted: bool
    payload: dict[str, Any] | None
    server_seq: int

    def to_wire(self) -> dict[str, Any]:
        return {
            "kind": self.kind,
            "id": self.id,
            "updatedAt": self.updated_at,
            "deleted": self.deleted,
            "payload": self.payload,
            "serverSeq": self.server_seq,
        }


class LearningRecords:
    def __init__(self, path: Path) -> None:
        self.path = path
        path.parent.mkdir(parents=True, exist_ok=True)
        path.touch(mode=0o600, exist_ok=True)
        path.chmod(0o600)
        with self._connect() as db:
            db.execute("PRAGMA journal_mode=WAL")
            db.executescript(
                """
                CREATE TABLE IF NOT EXISTS learning_record (
                    owner TEXT NOT NULL,
                    kind TEXT NOT NULL,
                    id TEXT NOT NULL,
                    updated_at INTEGER NOT NULL,
                    digest TEXT NOT NULL,
                    deleted INTEGER NOT NULL,
                    payload TEXT,
                    server_seq INTEGER NOT NULL,
                    PRIMARY KEY (owner, kind, id)
                );
                CREATE INDEX IF NOT EXISTS learning_record_changes
                    ON learning_record(owner, server_seq);
                CREATE TABLE IF NOT EXISTS learning_account (
                    owner TEXT PRIMARY KEY,
                    generation INTEGER NOT NULL
                );
                CREATE TABLE IF NOT EXISTS learning_sequence (
                    singleton INTEGER PRIMARY KEY CHECK (singleton = 1),
                    value INTEGER NOT NULL
                );
                INSERT OR IGNORE INTO learning_sequence VALUES (1, 0);
                """
            )

    def _connect(self) -> sqlite3.Connection:
        db = sqlite3.connect(self.path, timeout=10)
        db.row_factory = sqlite3.Row
        return db

    @staticmethod
    def _digest(kind: str, record_id: str, payload: dict[str, Any] | None) -> str:
        encoded = json.dumps(payload, ensure_ascii=False, separators=(",", ":"), sort_keys=True)
        return sha256(f"{kind}\0{record_id}\0{encoded}".encode()).hexdigest()

    @staticmethod
    def _decode(row: sqlite3.Row) -> StoredRecord:
        payload = None if row["payload"] is None else json.loads(row["payload"])
        if payload is not None and not isinstance(payload, dict):
            raise ValueError("stored learning record payload is not an object")
        return StoredRecord(
            kind=row["kind"],
            id=row["id"],
            updated_at=row["updated_at"],
            digest=row["digest"],
            deleted=bool(row["deleted"]),
            payload=payload,
            server_seq=row["server_seq"],
        )

    def apply(
        self,
        owner: str,
        generation: int,
        records: list[dict[str, Any]],
    ) -> tuple[list[StoredRecord], int, int]:
        authoritative: list[StoredRecord] = []
        accepted = 0
        with self._connect() as db:
            db.execute("BEGIN IMMEDIATE")
            current_generation = db.execute(
                "SELECT generation FROM learning_account WHERE owner=?",
                (owner,),
            ).fetchone()
            if current_generation is None:
                db.execute(
                    "INSERT INTO learning_account(owner, generation) VALUES (?, 0)",
                    (owner,),
                )
                current_generation = 0
            else:
                current_generation = current_generation["generation"]
            if generation != current_generation:
                raise GenerationConflict("learning generation changed")
            sequence = db.execute(
                "SELECT value FROM learning_sequence WHERE singleton=1"
            ).fetchone()["value"]
            for record in records:
                kind = record["kind"]
                record_id = record["id"]
                updated_at = int(record["updatedAt"].timestamp() * 1_000_000)
                deleted = bool(record["deleted"])
                payload = None if deleted else record["payload"]
                digest = self._digest(kind, record_id, payload)
                existing = db.execute(
                    """
                    SELECT * FROM learning_record
                    WHERE owner=? AND kind=? AND id=?
                    """,
                    (owner, kind, record_id),
                ).fetchone()
                candidate = (updated_at, digest)
                current = (
                    (existing["updated_at"], existing["digest"]) if existing is not None else None
                )
                if current is None or candidate > current:
                    sequence += 1
                    encoded = (
                        None
                        if payload is None
                        else json.dumps(payload, ensure_ascii=False, separators=(",", ":"))
                    )
                    db.execute(
                        """
                        INSERT INTO learning_record
                            (owner, kind, id, updated_at, digest, deleted, payload, server_seq)
                        VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                        ON CONFLICT(owner, kind, id) DO UPDATE SET
                            updated_at=excluded.updated_at,
                            digest=excluded.digest,
                            deleted=excluded.deleted,
                            payload=excluded.payload,
                            server_seq=excluded.server_seq
                        """,
                        (
                            owner,
                            kind,
                            record_id,
                            updated_at,
                            digest,
                            int(deleted),
                            encoded,
                            sequence,
                        ),
                    )
                    accepted += 1
                stored = db.execute(
                    """
                    SELECT * FROM learning_record
                    WHERE owner=? AND kind=? AND id=?
                    """,
                    (owner, kind, record_id),
                ).fetchone()
                if stored is None:
                    raise RuntimeError("learning record disappeared during apply")
                authoritative.append(self._decode(stored))
            db.execute(
                "UPDATE learning_sequence SET value=? WHERE singleton=1",
                (sequence,),
            )
        return authoritative, accepted, current_generation

    def read(
        self,
        owner: str,
        *,
        after: int,
        limit: int,
    ) -> tuple[int, list[StoredRecord], int, bool]:
        with self._connect() as db:
            db.execute("BEGIN")
            account = db.execute(
                "SELECT generation FROM learning_account WHERE owner=?",
                (owner,),
            ).fetchone()
            generation = 0 if account is None else account["generation"]
            rows = db.execute(
                """
                SELECT * FROM learning_record
                WHERE owner=? AND server_seq>?
                ORDER BY server_seq
                LIMIT ?
                """,
                (owner, after, limit + 1),
            ).fetchall()
        has_more = len(rows) > limit
        page = rows[:limit]
        cursor = page[-1]["server_seq"] if page else after
        return generation, [self._decode(row) for row in page], cursor, has_more

    def erase(self, owner: str, *, expected_generation: int | None = None) -> int:
        with self._connect() as db:
            db.execute("BEGIN IMMEDIATE")
            account = db.execute(
                "SELECT generation FROM learning_account WHERE owner=?",
                (owner,),
            ).fetchone()
            current = 0 if account is None else account["generation"]
            if expected_generation is not None:
                if expected_generation < current:
                    return current
                if expected_generation > current:
                    raise GenerationConflict("learning generation changed")
            generation = current + 1
            db.execute(
                """
                INSERT INTO learning_account(owner, generation) VALUES (?, ?)
                ON CONFLICT(owner) DO UPDATE SET generation=excluded.generation
                """,
                (owner, generation),
            )
            db.execute("DELETE FROM learning_record WHERE owner=?", (owner,))
        return generation
