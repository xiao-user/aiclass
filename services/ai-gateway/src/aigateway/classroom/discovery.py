"""同网络、同学校、同年级、同班的短期在线目录。SQLite 事务防止并发分配重复座号。"""

from __future__ import annotations

import sqlite3
import time
import unicodedata
from collections.abc import Callable, Iterator
from contextlib import contextmanager
from pathlib import Path

TTL = 90


def normalize(value: str) -> str:
    return " ".join(unicodedata.normalize("NFKC", value).split()).casefold()


class Discovery:
    def __init__(self, path: Path, clock: Callable[[], float] = time.time) -> None:
        path.parent.mkdir(parents=True, exist_ok=True)
        self.path = path
        self.clock = clock
        with self._db() as db:
            db.execute(
                "CREATE TABLE IF NOT EXISTS members (network TEXT, device TEXT, school TEXT, grade TEXT, class_name TEXT, name TEXT, seat TEXT, seen REAL, PRIMARY KEY(network, device))"
            )
            db.execute(
                "CREATE TABLE IF NOT EXISTS rooms (network TEXT, owner TEXT, room TEXT, school TEXT, grade TEXT, class_name TEXT, link TEXT, seen REAL, PRIMARY KEY(network, owner, room))"
            )

    @contextmanager
    def _db(self) -> Iterator[sqlite3.Connection]:
        db = sqlite3.connect(self.path, timeout=5)
        db.row_factory = sqlite3.Row
        try:
            with db:
                yield db
        finally:
            db.close()

    def _prune(self, db: sqlite3.Connection) -> None:
        for table in ("members", "rooms"):
            db.execute(f"DELETE FROM {table} WHERE seen < ?", (self.clock() - TTL,))

    def presence(
        self,
        network: str,
        device: str,
        school: str,
        grade: str,
        class_name: str,
        name: str,
        seat: str,
    ) -> dict:
        school, class_name = normalize(school), normalize(class_name)
        with self._db() as db:
            db.execute("BEGIN IMMEDIATE")
            self._prune(db)
            rows = db.execute(
                "SELECT device, seat FROM members WHERE network=? AND school=? AND grade=? AND class_name=?",
                (network, school, grade, class_name),
            ).fetchall()
            occupied = {row["seat"] for row in rows if row["device"] != device}
            existing = next((row["seat"] for row in rows if row["device"] == device), None)
            requested = str(int(seat)) if seat else existing
            if requested in occupied:
                raise ValueError("这个座号已有人使用，请核对座号")
            assigned = requested or next(str(n) for n in range(1, 1000) if str(n) not in occupied)
            db.execute(
                "INSERT OR REPLACE INTO members VALUES (?,?,?,?,?,?,?,?)",
                (network, device, school, grade, class_name, name, assigned, self.clock()),
            )
            rooms = db.execute(
                "SELECT room, link FROM rooms WHERE network=? AND school=? AND grade=? AND class_name=?",
                (network, school, grade, class_name),
            ).fetchall()
        return {
            "seat": assigned,
            "rooms": [{"roomId": row["room"], "link": row["link"]} for row in rooms],
        }

    def classes(self, network: str) -> list[dict]:
        with self._db() as db:
            self._prune(db)
            rows = db.execute(
                "SELECT * FROM members WHERE network=? ORDER BY school, grade, class_name, CAST(seat AS INTEGER)",
                (network,),
            ).fetchall()
        groups: dict[tuple, dict] = {}
        for row in rows:
            key = (row["school"], row["grade"], row["class_name"])
            group = groups.setdefault(
                key, {"school": key[0], "grade": key[1], "className": key[2], "students": []}
            )
            group["students"].append(
                {"deviceId": row["device"], "seat": row["seat"], "name": row["name"]}
            )
        return list(groups.values())

    def publish(
        self,
        network: str,
        owner: str,
        room: str,
        school: str,
        grade: str,
        class_name: str,
        link: str,
        *,
        active: bool,
    ) -> None:
        with self._db() as db:
            self._prune(db)
            db.execute(
                "DELETE FROM rooms WHERE network=? AND owner=? AND room=?", (network, owner, room)
            )
            if active:
                db.execute(
                    "INSERT INTO rooms VALUES (?,?,?,?,?,?,?,?)",
                    (
                        network,
                        owner,
                        room,
                        normalize(school),
                        grade,
                        normalize(class_name),
                        link,
                        self.clock(),
                    ),
                )
