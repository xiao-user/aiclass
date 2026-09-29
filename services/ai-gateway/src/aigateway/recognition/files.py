"""识题产生的文件（裁出的图形、矫正后的整页）：本地目录存储，7 天后删除（ai-gateway.md 6.5）。

正式环境换成对象存储，接口不变。
"""

from __future__ import annotations

import re
import secrets
import time
from pathlib import Path

_FILE_ID = re.compile(r"^[a-z]{2,4}_[0-9a-f]{20}\.(png|jpg)$")


class FileStore:
    def __init__(self, root: Path, ttl_days: int = 7) -> None:
        self._root = root
        self._ttl_s = ttl_days * 86400
        self._root.mkdir(parents=True, exist_ok=True)

    def save(self, data: bytes, *, prefix: str, suffix: str) -> str:
        file_id = f"{prefix}_{secrets.token_hex(10)}.{suffix}"
        (self._root / file_id).write_bytes(data)
        return file_id

    def path(self, file_id: str) -> Path | None:
        """只接受本存储生成的文件名，防止路径穿越。"""
        if not _FILE_ID.match(file_id):
            return None
        path = self._root / file_id
        return path if path.is_file() else None

    def cleanup(self) -> int:
        deadline = time.time() - self._ttl_s
        removed = 0
        for path in self._root.iterdir():
            if path.is_file() and path.stat().st_mtime < deadline:
                path.unlink(missing_ok=True)
                removed += 1
        return removed

    @staticmethod
    def url(file_id: str) -> str:
        return f"/v1/files/{file_id}"
