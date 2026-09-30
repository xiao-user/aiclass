"""切题与结构化：输入是 PaddleOCR PP-StructureV3 在合成试卷上的真实输出（tests/fixtures）。"""

from pathlib import Path

import numpy as np
import pytest

from aigateway.protocol.base import ProblemType
from aigateway.recognition.engines import FakeEngine
from aigateway.recognition.layout import LayoutBlock, PageLayout
from aigateway.recognition.segmenter import segment
from aigateway.recognition.structurer import latex_sane, split_options, structure

FIXTURES = Path(__file__).parents[1] / "fixtures"


@pytest.fixture
def exam_layout() -> PageLayout:
    engine = FakeEngine.from_paddle_fixture(FIXTURES / "paddle_page_exam.json")
    return PageLayout(
        image=np.zeros((1753, 1240, 3), np.uint8), blocks=engine.blocks, engine="fake"
    )


@pytest.fixture
def drafts(exam_layout):
    return {r.label: structure(r) for r in segment(exam_layout, single=False)}


def test_splits_page_into_numbered_questions_with_sections(drafts):
    assert list(drafts) == ["1", "2", "3", "4", "5", "6", "7"]
    assert drafts["1"].section.startswith("一、选择题")
    assert drafts["4"].section.startswith("二、填空题")
    assert drafts["7"].section.startswith("三、解答题")


def test_merged_options_are_split_and_choice_paren_normalized(drafts):
    q1, q2 = drafts["1"], drafts["2"]
    assert q1.type == ProblemType.choice
    assert q1.stem == "下列各数中，最小的数是（　　）"
    assert [k for k, _ in q1.options] == ["a", "b", "c", "d"]
    assert q1.options[0] == ("a", "-2")
    # 引擎把选项字母包进了公式、分数也认错了：拆出来，但置信度降低，交给学生核对
    assert q1.options[2][1].startswith("$")
    assert q1.confidence <= 0.6
    assert q2.options == [("a", "-9"), ("b", "-6"), ("c", "6"), ("d", "9")]
    assert q2.stem == "计算$(-3)^{2}$ 的结果是（　　）"


def test_options_on_separate_lines_keep_formulas(drafts):
    q3 = drafts["3"]
    assert q3.stem == "方程$2x-4=0$ 的解是（　　）"
    assert q3.options[0] == ("a", "$x=-2$")
    assert q3.options[3][1] == "$x={\\textstyle{\\frac{1}{2}}}$"
    assert q3.confidence > 0.6


def test_fill_blank_artifact_restored(drafts):
    q4 = drafts["4"]
    assert q4.type == ProblemType.fill
    assert q4.stem == "分解因式：$x^{2}-9=$ ____"


def test_figure_goes_to_question_that_mentions_it(drafts):
    # 三角形在第 7 题旁边，但第 6 题写了"如图"
    assert len(drafts["6"].figure_boxes) == 1
    assert drafts["7"].figure_boxes == []
    assert drafts["6"].type == ProblemType.solve
    assert "（1）求AB的长；" in drafts["6"].stem.split("\n")


def test_question_boxes_follow_reading_order(drafts):
    tops = [drafts[k].bbox[1] for k in ["1", "2", "3", "4", "5", "6", "7"]]
    assert tops == sorted(tops)


def test_single_mode_without_numbers_is_one_question():
    layout = PageLayout(
        image=np.zeros((200, 800, 3), np.uint8),
        blocks=[
            LayoutBlock("text", (10, 10, 700, 40), "已知二次函数$y=x^{2}-4x+3。$"),
            LayoutBlock("text", (10, 60, 400, 90), "（1）求它的顶点坐标；"),
        ],
        engine="fake",
    )
    regions = segment(layout, single=True)
    assert len(regions) == 1
    draft = structure(regions[0])
    assert draft.stem == "已知二次函数$y=x^{2}-4x+3$。\n（1）求它的顶点坐标；"
    assert draft.type == ProblemType.solve


def _single(text: str, section: str | None = None):
    layout = PageLayout(
        image=np.zeros((200, 800, 3), np.uint8),
        blocks=[LayoutBlock("text", (0, 0, 800, 40), text)],
        engine="fake",
    )
    region = segment(layout, single=False)[0]
    region.section = section
    return structure(region)


def test_repeated_formula_from_photo_is_collapsed():
    # 实测：倾斜照片上 PP-StructureV3 会把同一个行内公式输出两次
    draft = _single("2.计算$(-3)^{2}$ $(-3)^{2}$ 的结果是（\nA.$x=-2$ $x=-2$B.$x=2$")
    assert draft.stem == "计算$(-3)^{2}$ 的结果是（　　）"
    assert draft.options[0] == ("a", "$x=-2$")


def test_lost_blank_at_end_of_fill_question_is_restored():
    assert _single("4.分解因式：$x^{2}-9=$", "二、填空题").stem == "分解因式：$x^{2}-9=$ ____"
    assert _single("5.则该商品的标价是。", "二、填空题").stem == "则该商品的标价是 ____。"


def test_two_questions_merged_in_one_block_are_split():
    layout = PageLayout(
        image=np.zeros((400, 800, 3), np.uint8),
        blocks=[LayoutBlock("text", (0, 0, 800, 100), "8. 计算 $2+3$。\n9. 计算 $4\\times5$。")],
        engine="fake",
    )
    regions = segment(layout, single=False)
    assert [r.label for r in regions] == ["8", "9"]


@pytest.mark.parametrize(
    ("text", "ok"),
    [
        ("$\\frac{1}{2}$", True),
        ("$x={\\textstyle{\\frac{1}{2}}}$", True),
        ("$\\frac}$", False),
        ("$\\rac{1}$", False),
        ("$x^{2$", False),
        ("单个 $ 符号", False),
    ],
)
def test_latex_sanity(text, ok):
    assert latex_sane(text) is ok


def test_split_options_ignores_letters_inside_words_and_formulas():
    stem, options = split_options("在△ABC.中，$A.B$ 的长是")
    assert options == [] and stem.startswith("在△ABC")
