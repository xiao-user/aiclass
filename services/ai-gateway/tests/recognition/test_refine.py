"""切题框校准：模型的框偏了，用文字行的位置拉回来；没有把握就保持模型的框。"""

import json
import logging
from pathlib import Path

from aigateway.protocol.base import ProblemType
from aigateway.recognition.engines.vlm import ReadResult, drafts_from_read
from aigateway.recognition.imaging import Box
from aigateway.recognition.layout import QuestionDraft, TextLine
from aigateway.recognition.refine import refine_boxes

FIXTURES = Path(__file__).parents[1] / "fixtures"
WIDTH, HEIGHT = 1000, 1400
LINE_H = 24
STEP = 38


def line(top: float, text: str, x0: float = 100, x1: float = 900) -> TextLine:
    return TextLine((x0, top, x1, top + LINE_H), text)


def draft(label: str, stem: str, bbox: Box | None, options: list[tuple[str, str]] | None = None):
    return QuestionDraft(
        stem=stem,
        type=ProblemType.choice if options else ProblemType.solve,
        options=options or [],
        label=label,
        bbox=bbox,
    )


def inside(box: Box, text_line: TextLine) -> bool:
    x0, y0, x1, y1 = text_line.bbox
    return box[0] <= x0 and box[2] >= x1 and box[1] <= y0 and box[3] >= y1


def apart(box: Box, text_line: TextLine) -> bool:
    """框和这一行文字没有重叠。"""
    return box[3] <= text_line.top or box[1] >= text_line.bottom


Q1 = [line(100, "1. 计算下列各式的结果并化简"), line(138, "把答案写在横线上请认真检查")]
Q2 = [
    line(230, "2. 一个长方形的周长是三十厘米"),
    line(268, "长比宽多三厘米求这个长方形的面积"),
    line(306, "A. 12  B. 18  C. 54  D. 56"),
]
SECTION = line(360, "二、填空题（每小题三分）")
Q3 = [line(420, "3. 解方程并检验所得的根是否正确"), line(458, "写出完整的解题过程")]


def three_questions(shift: float) -> list[QuestionDraft]:
    """模型给的框：整体偏下 shift 像素，宽度千篇一律。"""
    return [
        draft(
            "1",
            "计算下列各式的结果并化简 把答案写在横线上请认真检查",
            (60, 100 + shift, 940, 170 + shift),
        ),
        draft(
            "2",
            "一个长方形的周长是三十厘米 长比宽多三厘米求这个长方形的面积",
            (60, 230 + shift, 940, 340 + shift),
            options=[("a", "12"), ("b", "18"), ("c", "54"), ("d", "56")],
        ),
        draft(
            "3",
            "解方程并检验所得的根是否正确 写出完整的解题过程",
            (60, 420 + shift, 940, 490 + shift),
        ),
    ]


def test_shifted_boxes_snap_to_their_own_text_lines():
    drafts = three_questions(shift=45)
    refined = refine_boxes(drafts, [*Q1, *Q2, SECTION, *Q3], WIDTH, HEIGHT)

    for box, own in zip((r.bbox for r in refined), (Q1, Q2, Q3), strict=True):
        assert all(inside(box, text_line) for text_line in own)
    assert all(apart(refined[0].bbox, t) for t in (*Q2, SECTION, *Q3))
    assert all(apart(refined[1].bbox, t) for t in (*Q1, SECTION, *Q3))
    assert all(apart(refined[2].bbox, t) for t in (*Q1, *Q2, SECTION))
    assert refined[0].bbox[1] < drafts[0].bbox[1] - 30


def test_only_the_box_changes():
    drafts = three_questions(shift=45)
    refined = refine_boxes(drafts, [*Q1, *Q2, SECTION, *Q3], WIDTH, HEIGHT)
    for before, after in zip(drafts, refined, strict=True):
        assert (after.label, after.stem, after.options, after.type) == (
            before.label,
            before.stem,
            before.options,
            before.type,
        )


def test_option_row_without_chinese_text_stays_with_its_question():
    refined = refine_boxes(three_questions(shift=0), [*Q1, *Q2, SECTION, *Q3], WIDTH, HEIGHT)
    assert inside(refined[1].bbox, Q2[2])


def test_frames_of_a_column_have_the_same_width():
    refined = refine_boxes(three_questions(shift=45), [*Q1, *Q2, SECTION, *Q3], WIDTH, HEIGHT)
    assert len({(round(r.bbox[0]), round(r.bbox[2])) for r in refined}) == 1


def test_question_without_text_evidence_keeps_the_model_box():
    drafts = three_questions(shift=0)
    drafts[2] = draft("3", "完全不同的另一段内容出现在这里", (60, 800, 940, 900))
    refined = refine_boxes(drafts, [*Q1, *Q2, SECTION], WIDTH, HEIGHT)
    assert refined[2].bbox == drafts[2].bbox
    assert all(inside(refined[0].bbox, t) for t in Q1)


def test_correction_far_from_the_model_box_is_rejected():
    drafts = three_questions(shift=0)
    drafts[2] = draft("3", "解方程并检验所得的根是否正确 写出完整的解题过程", (60, 1200, 940, 1300))
    refined = refine_boxes(drafts, [*Q1, *Q2, SECTION, *Q3], WIDTH, HEIGHT)
    assert refined[2].bbox == drafts[2].bbox


def test_nothing_to_refine_returns_the_drafts_untouched():
    drafts = three_questions(shift=45)
    assert refine_boxes(drafts, [], WIDTH, HEIGHT) == drafts
    assert refine_boxes(drafts, [Q1[0]], WIDTH, HEIGHT) == drafts
    no_boxes = [draft("1", "计算下列各式的结果并化简", None)]
    assert refine_boxes(no_boxes, [*Q1, *Q2], WIDTH, HEIGHT) == no_boxes


def test_blank_and_degenerate_lines_are_ignored():
    noise = [TextLine((0, 0, 0, 0), "杂点"), TextLine((10, 10, 200, 30), "   ")]
    refined = refine_boxes(
        three_questions(shift=45), [*noise, *Q1, *Q2, SECTION, *Q3], WIDTH, HEIGHT
    )
    assert all(inside(refined[0].bbox, t) for t in Q1)


def test_two_columns_keep_their_own_extent():
    left = [
        line(100, "1. 计算下列各式的结果并化简", 60, 460),
        line(138, "把答案写在横线上请认真检查", 60, 460),
        line(230, "2. 一个长方形的周长是三十厘米", 60, 460),
        line(268, "长比宽多三厘米求这个长方形的面积", 60, 460),
        line(380, "3. 小明骑车去学校每分钟行二百米", 60, 460),
        line(418, "走了十五分钟到达求家到学校的路程", 60, 460),
    ]
    right = [
        line(100, "4. 解方程并检验所得的根是否正确", 540, 940),
        line(138, "写出完整的解题过程请不要省略步骤", 540, 940),
        line(230, "5. 某商品打八折后售价是一百六十元", 540, 940),
        line(268, "求这件商品的原价是多少元请列式计算", 540, 940),
        line(380, "6. 已知三角形两边长分别为三和五", 540, 940),
        line(418, "求第三边可能的整数取值有几个", 540, 940),
    ]
    stems = [
        ("1", "计算下列各式的结果并化简 把答案写在横线上请认真检查", left[0:2]),
        ("2", "一个长方形的周长是三十厘米 长比宽多三厘米求这个长方形的面积", left[2:4]),
        ("3", "小明骑车去学校每分钟行二百米 走了十五分钟到达求家到学校的路程", left[4:6]),
        ("4", "解方程并检验所得的根是否正确 写出完整的解题过程请不要省略步骤", right[0:2]),
        ("5", "某商品打八折后售价是一百六十元 求这件商品的原价是多少元请列式计算", right[2:4]),
        ("6", "已知三角形两边长分别为三和五 求第三边可能的整数取值有几个", right[4:6]),
    ]
    drafts = [
        draft(label, stem, (40, own[0].top + 40, 960, own[-1].bottom + 40))
        for label, stem, own in stems
    ]
    refined = refine_boxes(drafts, [*left, *right], WIDTH, HEIGHT)

    for result, (_, _, own) in zip(refined, stems, strict=True):
        assert all(inside(result.bbox, t) for t in own)
        assert result.bbox[2] - result.bbox[0] < WIDTH * 0.5


def test_few_questions_with_a_number_line_cannot_judge_the_model_so_it_stays_conservative():
    drafts = [draft("3", "解方程并检验所得的根是否正确 写出完整的解题过程", (60, 1200, 940, 1300))]
    refined = refine_boxes(drafts, [*Q1, *Q2, SECTION, *Q3], WIDTH, HEIGHT)
    assert refined[0].bbox == drafts[0].bbox


def test_boxes_far_off_for_every_question_are_placed_by_the_text_lines_only(caplog):
    drafts = three_questions(shift=300)
    with caplog.at_level(logging.INFO, logger="aigateway.recognition.refine"):
        refined = refine_boxes(drafts, [*Q1, *Q2, SECTION, *Q3], WIDTH, HEIGHT)

    for result, own in zip(refined, (Q1, Q2, Q3), strict=True):
        assert all(inside(result.bbox, t) for t in own)
    assert "text lines only" in caplog.text


def test_boxes_a_few_lines_off_still_count_as_trusted(caplog):
    with caplog.at_level(logging.INFO, logger="aigateway.recognition.refine"):
        refine_boxes(three_questions(shift=45), [*Q1, *Q2, SECTION, *Q3], WIDTH, HEIGHT)
    assert "text lines only" not in caplog.text


OFFSET_PAGE_OWN_LINES = [range(5, 17), range(17, 22), range(22, 24), range(24, 29), range(29, 30)]


def test_page_where_the_model_boxes_are_far_off_is_placed_by_its_text_lines():
    data = json.loads((FIXTURES / "offset_page_reads.json").read_text(encoding="utf-8"))
    width, height = data["width"], data["height"]
    lines = [TextLine(tuple(item["box"]), item["text"]) for item in data["lines"]]

    boxes = []
    for read in data["reads"]:
        drafts = drafts_from_read(ReadResult.model_validate(read), width, height)
        refined = refine_boxes(drafts, lines, width, height)
        assert [r.label for r in refined] == ["1", "2", "3", "4", "5"]
        for result, own in zip(refined, OFFSET_PAGE_OWN_LINES, strict=True):
            assert all(inside(result.bbox, lines[i]) for i in own)
            assert all(apart(result.bbox, lines[i]) for i in range(len(lines)) if i not in own)
        boxes.append([r.bbox for r in refined])

    assert boxes[0] == boxes[1]
