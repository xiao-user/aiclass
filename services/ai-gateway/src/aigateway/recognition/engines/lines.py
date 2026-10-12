"""文字行引擎：PaddleOCR 的文字检测 + 识别（PP-OCRv5），不做版面、公式和矫正。

和视觉大模型同时读同一张页面图，只用来校准切题框（6.5）：整页 3～5 秒（M1 Pro，CPU），
比 PP-StructureV3 快一个量级。可选依赖（make setup OCR=1）；没装就不校准。
"""

from __future__ import annotations

import asyncio
import logging
from typing import Any, Literal

import numpy as np

from ..imaging import limit
from ..layout import TextLine
from .base import EngineUnavailableError
from .paddle import PADDLE_LOCK, paddle_installed, text_model_names

log = logging.getLogger(__name__)

# 识别用的长边：再大不会更准，只会更慢（客户端上传的整页本来就在 1100～2048 之间）
_MAX_SIDE = 1600
# 识别置信度低于这个值的行是纸背透出来的字、阴影和杂点，当作没有
_MIN_SCORE = 0.5
# 检测阈值调低：默认阈值会漏掉浅色的行、被手指和阴影压住的行（实测同一页多找回 3～5 行）
_DET_THRESH = 0.2
_DET_BOX_THRESH = 0.4


class PaddleLineEngine:
    name = "paddle-lines"

    def __init__(self, model_size: Literal["mobile", "server"] = "mobile") -> None:
        self._model_size = model_size
        self._ocr: Any = None

    @staticmethod
    def installed() -> bool:
        return paddle_installed()

    def warm_up(self) -> None:
        """启动时在后台加载模型（约 5 秒），第一次识题不用等。"""
        with PADDLE_LOCK:
            self._load()

    async def read_lines(self, image: np.ndarray) -> list[TextLine]:
        return await asyncio.to_thread(self._read, image)

    def _load(self) -> Any:
        if self._ocr is None:
            if not self.installed():
                raise EngineUnavailableError("paddleocr is not installed (make setup OCR=1)")
            from paddleocr import PaddleOCR

            self._ocr = PaddleOCR(
                **text_model_names(self._model_size),
                use_doc_orientation_classify=False,
                use_doc_unwarping=False,
                use_textline_orientation=False,
                text_det_thresh=_DET_THRESH,
                text_det_box_thresh=_DET_BOX_THRESH,
            )
            log.info("PP-OCRv5 text lines loaded (%s)", self._model_size)
        return self._ocr

    def _read(self, image: np.ndarray) -> list[TextLine]:
        small = limit(image, _MAX_SIDE)
        ratio = image.shape[1] / small.shape[1]
        with PADDLE_LOCK:
            result = self._load().predict(small)[0]
        lines: list[TextLine] = []
        for text, box, score in zip(
            result["rec_texts"], result["rec_boxes"], result["rec_scores"], strict=True
        ):
            if float(score) < _MIN_SCORE or not text.strip():
                continue
            x0, y0, x1, y1 = (float(v) * ratio for v in box)
            lines.append(TextLine((x0, y0, x1, y1), text))
        return lines
