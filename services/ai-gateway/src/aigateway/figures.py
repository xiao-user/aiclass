"""题目配图的取用：把题目里的图片地址解析成本地文件，转成给模型看的图片。

配图有两个来源，地址都是网关自己发出去的相对路径：
- 题库里的图（`/v1/problems/figures/<文件名>`）：导入题库时一起存下来的，长期有效
- 识题时从照片上裁出来的图（`/v1/files/<文件 id>`）：7 天后清理

客户端把题目（含配图地址）再交回来讲题时，网关用同一份地址找到文件。**只认这两种地址**，
不去访问任何外部网址（客户端传来的地址不可信，免得被用来探测内网）。
"""

from __future__ import annotations

import base64
from pathlib import Path
from urllib.parse import urlparse

from .bank.entries import BANK_FIGURE_PREFIX, FIGURE_NAME
from .protocol.problem import Problem
from .recognition.files import FileStore
from .recognition.imaging import InvalidImageError, data_url, decode

FILE_PREFIX = "/v1/files/"

# 一道题最多给模型看几张图（题库里最多的有 9 张，多数是 1～2 张）
MAX_FIGURES_FOR_MODEL = 4
# 小图原样发送；大图（识题裁出的整页截图之类）压到这个边长内，控制 token 用量
RAW_LIMIT_BYTES = 400_000
MAX_SIDE = 1280


class FigureLibrary:
    def __init__(self, files: FileStore | None = None, bank_figures: Path | None = None) -> None:
        self._files = files
        self._bank_figures = bank_figures

    def bank_path(self, name: str) -> Path | None:
        if self._bank_figures is None or not FIGURE_NAME.match(name):
            return None
        path = self._bank_figures / name
        return path if path.is_file() else None

    def path(self, url: str) -> Path | None:
        """网关自己发出去的配图地址 → 本地文件；其他地址、找不到文件都是 None。"""
        location = urlparse(url).path
        if location.startswith(BANK_FIGURE_PREFIX):
            return self.bank_path(location[len(BANK_FIGURE_PREFIX) :])
        if location.startswith(FILE_PREFIX) and self._files is not None:
            return self._files.path(location[len(FILE_PREFIX) :])
        return None

    def data_urls(self, problem: Problem, limit: int = MAX_FIGURES_FOR_MODEL) -> list[str]:
        """题目配图 → 给模型的 data URL（读不到的图跳过）。"""
        urls: list[str] = []
        for figure in problem.figures:
            path = self.path(figure.url) if figure.url else None
            if path is None:
                continue
            encoded = _encode(path)
            if encoded is not None:
                urls.append(encoded)
            if len(urls) >= limit:
                break
        return urls


def _encode(path: Path) -> str | None:
    try:
        raw = path.read_bytes()
        if path.suffix == ".jpg" and len(raw) <= RAW_LIMIT_BYTES:
            return "data:image/jpeg;base64," + base64.b64encode(raw).decode()
        return data_url(decode(raw), MAX_SIDE)
    except (OSError, InvalidImageError):
        return None
