"""PaddleOCR 3.x 引擎：PP-StructureV3（版面 + PP-OCRv5 文字 + 公式）+ UVDoc 弯曲矫正。

可选依赖（make setup OCR=1）。模型首次使用时下载，之后常驻内存；推理放在线程里，
同一时间只跑一张图（PaddleOCR 的产线对象不是线程安全的）。
"""

from __future__ import annotations

import asyncio
import importlib.util
import logging
import threading
from typing import Any, Literal

import numpy as np

from ..layout import PageLayout
from .base import EngineUnavailableError, blocks_from_paddle

log = logging.getLogger(__name__)

# mobile：CPU 上也能用；server：更准，适合 GPU 或 x86 服务器。
# 公式模型是最慢的一环：实测 plus-S 整页 30 秒、plus-L 83 秒（M1 Pro CPU），识别结果基本相同
_MODELS = {
    "mobile": {
        "text_detection_model_name": "PP-OCRv5_mobile_det",
        "text_recognition_model_name": "PP-OCRv5_mobile_rec",
        "formula_recognition_model_name": "PP-FormulaNet_plus-S",
    },
    "server": {
        "text_detection_model_name": "PP-OCRv5_server_det",
        "text_recognition_model_name": "PP-OCRv5_server_rec",
        "formula_recognition_model_name": "PP-FormulaNet_plus-L",
    },
}


class PaddleEngine:
    name = "paddle"

    def __init__(self, model_size: Literal["mobile", "server"] = "mobile") -> None:
        self._model_size = model_size
        self._pipeline: Any = None
        self._lock = threading.Lock()

    @staticmethod
    def installed() -> bool:
        return importlib.util.find_spec("paddleocr") is not None

    def warm_up(self) -> None:
        """启动时在后台加载模型，第一次识题不用等。"""
        with self._lock:
            self._load()

    async def analyze(self, image: np.ndarray, *, rectify: bool) -> PageLayout:
        return await asyncio.to_thread(self._analyze, image, rectify)

    def _load(self) -> Any:
        if self._pipeline is None:
            if not self.installed():
                raise EngineUnavailableError("paddleocr is not installed (make setup OCR=1)")
            from paddleocr import PPStructureV3

            self._pipeline = PPStructureV3(
                use_doc_orientation_classify=True,
                use_doc_unwarping=True,
                use_table_recognition=False,
                use_seal_recognition=False,
                use_chart_recognition=False,
                use_formula_recognition=True,
                **_MODELS[self._model_size],
            )
            log.info("PP-StructureV3 loaded (%s)", self._model_size)
        return self._pipeline

    def _analyze(self, image: np.ndarray, rectify: bool) -> PageLayout:
        with self._lock:
            pipeline = self._load()
            result = pipeline.predict(
                image,
                use_doc_orientation_classify=rectify,
                use_doc_unwarping=rectify,
            )[0]
        data = result.json["res"]
        page = image
        rectified = False
        if rectify:
            preprocessed = result.get("doc_preprocessor_res") if hasattr(result, "get") else None
            output = preprocessed.get("output_img") if preprocessed is not None else None
            if isinstance(output, np.ndarray):
                page, rectified = output, True
        return PageLayout(
            image=page,
            blocks=blocks_from_paddle(data.get("parsing_res_list", [])),
            engine=self.name,
            rectified=rectified,
        )
