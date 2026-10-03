"""题目配图：地址只认网关自己发出去的两种，转成给模型看的图片。"""

import base64
import io

import numpy as np
import pytest
from PIL import Image

from aigateway.figures import MAX_FIGURES_FOR_MODEL, FigureLibrary
from aigateway.protocol.problem import Problem, ProblemFigure
from aigateway.recognition.files import FileStore
from aigateway.recognition.imaging import encode_png


def jpeg(width: int = 120, height: int = 90) -> bytes:
    out = io.BytesIO()
    Image.new("RGB", (width, height), "white").save(out, "JPEG")
    return out.getvalue()


@pytest.fixture
def library(tmp_path):
    bank = tmp_path / "figures"
    bank.mkdir()
    (bank / "cmm-1.jpg").write_bytes(jpeg())
    (bank / "cmm-2.jpg").write_bytes(jpeg(200, 100))
    (bank / "notes.txt").write_text("不是图片")
    files = FileStore(tmp_path / "files")
    return FigureLibrary(files, bank), files


def problem(*urls: str) -> Problem:
    return Problem(
        id="p",
        stem="如图，求 $\\angle 1$ 的度数",
        figures=[ProblemFigure(id=f"fig{i + 1}", url=u) for i, u in enumerate(urls)],
    )


def test_bank_figures_are_found_by_name_only(library):
    figures, _ = library
    assert figures.bank_path("cmm-1.jpg") is not None
    assert figures.bank_path("missing.jpg") is None
    # 路径穿越、子目录、不是图片的文件名：一律找不到
    for name in ("../cmm-1.jpg", "sub/cmm-1.jpg", "..%2Fcmm-1.jpg", "notes.txt", ".hidden.jpg", ""):
        assert figures.bank_path(name) is None


def test_only_the_gateways_own_figure_addresses_are_resolved(library):
    figures, files = library
    crop = files.save(encode_png(np.zeros((40, 60, 3), np.uint8)), prefix="fig", suffix="png")
    assert figures.path("/v1/problems/figures/cmm-1.jpg") is not None
    assert figures.path(FileStore.url(crop)) is not None
    # 带主机名的地址：只看路径部分，仍然只认上面两种
    assert figures.path("http://192.168.1.5:8787/v1/problems/figures/cmm-2.jpg") is not None
    # 别的地址一律不理，也不会去访问：这些地址来自客户端，不可信
    for url in (
        "http://169.254.169.254/latest/meta-data",
        "/etc/passwd",
        "file:///etc/passwd",
        "/v1/problems/figures/../../../etc/passwd",
        "/v1/files/../../etc/passwd",
        "",
    ):
        assert figures.path(url) is None


def test_figures_become_images_for_the_model(library):
    figures, files = library
    crop = files.save(encode_png(np.full((50, 80, 3), 255, np.uint8)), prefix="fig", suffix="png")
    urls = figures.data_urls(
        problem("/v1/problems/figures/cmm-1.jpg", FileStore.url(crop), "/v1/problems/figures/x.jpg")
    )
    # 找不到的图跳过；小的 jpg 原样发送，裁出来的 png 转成 jpg
    assert len(urls) == 2 and all(u.startswith("data:image/jpeg;base64,") for u in urls)
    assert base64.b64decode(urls[0].split(",", 1)[1]) == jpeg()


def test_big_crops_are_shrunk_before_they_are_sent(library):
    figures, files = library
    big = files.save(
        encode_png(np.full((3000, 2000, 3), 255, np.uint8)), prefix="fig", suffix="png"
    )
    [url] = figures.data_urls(problem(FileStore.url(big)))
    with Image.open(io.BytesIO(base64.b64decode(url.split(",", 1)[1]))) as image:
        assert max(image.size) <= 1280


def test_at_most_a_few_figures_are_sent(library):
    figures, _ = library
    many = problem(*["/v1/problems/figures/cmm-1.jpg"] * 9)
    assert len(figures.data_urls(many)) == MAX_FIGURES_FOR_MODEL


def test_problem_without_figures_or_without_a_library_has_no_images():
    assert FigureLibrary().data_urls(problem("/v1/problems/figures/cmm-1.jpg")) == []
    assert FigureLibrary().data_urls(Problem(id="p", stem="没有配图的题目 $1+1$")) == []
