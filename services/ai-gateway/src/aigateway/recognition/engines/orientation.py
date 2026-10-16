"""整页朝向引擎：PaddleOCR 的文档方向分类（PP-LCNet_x1_0_doc_ori），一次十几毫秒。

学生把平板横着拍竖着的纸，页面图里的字就是侧的：视觉大模型照样读得出字，但它估的切题框
完全不可信，文字行校准也找不到行（6.5）。读题之前先把页面转正。
可选依赖（make setup OCR=1）；没装就不转正。
"""

from __future__ import annotations

import asyncio
import logging
from typing import Any

import numpy as np

from ..imaging import limit
from .base import EngineUnavailableError, PageOrientation
from .paddle import PADDLE_LOCK, paddle_installed

log = logging.getLogger(__name__)

_MODEL = "PP-LCNet_x1_0_doc_ori"
# 分类器会把图缩到很小再判断，大图只会白白多花解码和缩放的时间
_MAX_SIDE = 1024


class PaddleOrientationEngine:
    name = "paddle-orientation"

    def __init__(self) -> None:
        self._model: Any = None

    @staticmethod
    def installed() -> bool:
        return paddle_installed()

    def warm_up(self) -> None:
        """启动时在后台加载模型，第一次整页识题不用等。"""
        with PADDLE_LOCK:
            self._load()

    async def read_orientation(self, image: np.ndarray) -> PageOrientation:
        return await asyncio.to_thread(self._read, image)

    def _load(self) -> Any:
        if self._model is None:
            if not self.installed():
                raise EngineUnavailableError("paddleocr is not installed (make setup OCR=1)")
            from paddleocr import DocImgOrientationClassification

            self._model = DocImgOrientationClassification(model_name=_MODEL)
            log.info("document orientation classifier loaded")
        return self._model

    def _read(self, image: np.ndarray) -> PageOrientation:
        small = limit(image, _MAX_SIDE)
        with PADDLE_LOCK:
            result = self._load().predict(small)[0]
        return PageOrientation(int(result["label_names"][0]), float(result["scores"][0]))
