"""图像的读写与基本处理。内部统一用 OpenCV 的 BGR 数组。"""

from __future__ import annotations

import base64
import io

import cv2
import numpy as np
from PIL import Image, ImageOps, UnidentifiedImageError

Box = tuple[float, float, float, float]  # 像素坐标 x0, y0, x1, y1


class InvalidImageError(ValueError):
    pass


def decode(data: bytes) -> np.ndarray:
    """解码并按 EXIF 方向摆正（OpenCV 解码时不一定处理 EXIF）。"""
    try:
        with Image.open(io.BytesIO(data)) as raw:
            image = ImageOps.exif_transpose(raw).convert("RGB")
    except (UnidentifiedImageError, OSError) as error:
        raise InvalidImageError("cannot decode image") from error
    return cv2.cvtColor(np.asarray(image), cv2.COLOR_RGB2BGR)


def limit(image: np.ndarray, max_side: int) -> np.ndarray:
    height, width = image.shape[:2]
    scale = max_side / max(height, width)
    if scale >= 1:
        return image
    return cv2.resize(
        image, (round(width * scale), round(height * scale)), interpolation=cv2.INTER_AREA
    )


def upright(image: np.ndarray, degrees: int) -> np.ndarray:
    """把顺时针转过 `degrees` 的图转回正的；只认 90 的倍数，其余原样返回。"""
    code = {
        90: cv2.ROTATE_90_COUNTERCLOCKWISE,
        180: cv2.ROTATE_180,
        270: cv2.ROTATE_90_CLOCKWISE,
    }.get(degrees % 360)
    return image if code is None else cv2.rotate(image, code)


def crop(image: np.ndarray, box: Box, pad: int = 6) -> np.ndarray:
    height, width = image.shape[:2]
    x0, y0, x1, y1 = box
    left, top = max(0, int(x0) - pad), max(0, int(y0) - pad)
    right, bottom = min(width, int(x1) + pad), min(height, int(y1) + pad)
    return image[top:bottom, left:right]


def encode_png(image: np.ndarray) -> bytes:
    ok, buffer = cv2.imencode(".png", image)
    if not ok:
        raise InvalidImageError("cannot encode png")
    return buffer.tobytes()


def encode_jpeg(image: np.ndarray, quality: int = 88) -> bytes:
    ok, buffer = cv2.imencode(".jpg", image, [cv2.IMWRITE_JPEG_QUALITY, quality])
    if not ok:
        raise InvalidImageError("cannot encode jpeg")
    return buffer.tobytes()


def data_url(image: np.ndarray, max_side: int = 1600) -> str:
    """给视觉模型用的图片：压到合适的大小，控制 token 用量。"""
    payload = base64.b64encode(encode_jpeg(limit(image, max_side), quality=85)).decode()
    return f"data:image/jpeg;base64,{payload}"
