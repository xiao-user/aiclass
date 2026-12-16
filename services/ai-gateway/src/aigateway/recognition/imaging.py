"""图像的读写与基本处理。内部统一用 BGR 数组以兼容可选的 PaddleOCR 引擎。"""

from __future__ import annotations

import base64
import io

import numpy as np
from PIL import Image, ImageOps, UnidentifiedImageError

Box = tuple[float, float, float, float]


class InvalidImageError(ValueError):
    pass


def _to_pil(image: np.ndarray) -> Image.Image:
    if image.size == 0:
        raise InvalidImageError("empty image")
    if image.ndim == 2:
        return Image.fromarray(image)
    return Image.fromarray(image[:, :, ::-1])


def decode(data: bytes) -> np.ndarray:
    """解码并按 EXIF 方向摆正。"""
    try:
        with Image.open(io.BytesIO(data)) as raw:
            image = ImageOps.exif_transpose(raw).convert("RGB")
    except (UnidentifiedImageError, OSError) as error:
        raise InvalidImageError("cannot decode image") from error
    return np.asarray(image)[:, :, ::-1].copy()


def limit(image: np.ndarray, max_side: int) -> np.ndarray:
    height, width = image.shape[:2]
    scale = max_side / max(height, width)
    if scale >= 1:
        return image
    resized = _to_pil(image).resize(
        (round(width * scale), round(height * scale)), resample=Image.Resampling.BOX
    )
    arr = np.asarray(resized)
    return arr.copy() if arr.ndim == 2 else arr[:, :, ::-1].copy()


def upright(image: np.ndarray, degrees: int) -> np.ndarray:
    """把顺时针转过 `degrees` 的图转回正的；只认 90 的倍数，其余原样返回。"""
    turns = {90: 1, 180: 2, 270: 3}.get(degrees % 360)
    return image if turns is None else np.ascontiguousarray(np.rot90(image, turns))


def crop(image: np.ndarray, box: Box, pad: int = 6) -> np.ndarray:
    height, width = image.shape[:2]
    x0, y0, x1, y1 = box
    left, top = max(0, int(x0) - pad), max(0, int(y0) - pad)
    right, bottom = min(width, int(x1) + pad), min(height, int(y1) + pad)
    return image[top:bottom, left:right]


def encode_png(image: np.ndarray) -> bytes:
    buf = io.BytesIO()
    try:
        _to_pil(image).save(buf, format="PNG")
    except OSError as error:
        raise InvalidImageError("cannot encode png") from error
    return buf.getvalue()


def encode_jpeg(image: np.ndarray, quality: int = 88) -> bytes:
    buf = io.BytesIO()
    try:
        _to_pil(image).save(buf, format="JPEG", quality=quality)
    except OSError as error:
        raise InvalidImageError("cannot encode jpeg") from error
    return buf.getvalue()


def data_url(image: np.ndarray, max_side: int = 1600) -> str:
    """给视觉模型用的图片：压到合适的大小，控制 token 用量。"""
    payload = base64.b64encode(encode_jpeg(limit(image, max_side), quality=85)).decode()
    return f"data:image/jpeg;base64,{payload}"
