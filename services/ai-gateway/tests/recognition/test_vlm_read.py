"""视觉大模型读题的结果整理：题号单独放，题干里不带。"""

import pytest

from aigateway.recognition.engines.vlm import (
    ReadQuestion,
    ReadResult,
    drafts_from_read,
    split_label,
)


@pytest.mark.parametrize(
    ("label", "stem", "expected"),
    [
        (
            None,
            "1. 分针从“3”转到“6”，经过的时间是（　　）",
            ("1", "分针从“3”转到“6”，经过的时间是（　　）"),
        ),
        ("", "10、小强做 5 道口算题", ("10", "小强做 5 道口算题")),
        ("7", "7. 当 $x=1$ 时", ("7", "当 $x=1$ 时")),  # 题号重复写进了题干
        ("7", "当 $x=1$ 时，多项式的值为 3", ("7", "当 $x=1$ 时，多项式的值为 3")),
        (None, "第 5 题．计算 $3+2$", ("5", "计算 $3+2$")),
        (None, "3.5 加上 2 等于多少？", (None, "3.5 加上 2 等于多少？")),  # 开头是小数，不是题号
        (None, "2024 年的春天，小明……", (None, "2024 年的春天，小明……")),
        (
            "5",
            "8. 小明约定 10:10 到达",
            ("5", "8. 小明约定 10:10 到达"),
        ),  # 两者不一致：不动，相信印刷题号
    ],
)
def test_split_label(label, stem, expected):
    assert split_label(label, stem) == expected


def test_drafts_carry_the_label_and_a_clean_stem():
    result = ReadResult(
        questions=[
            ReadQuestion(
                label=None,
                type="fill",
                stem="3. 阳光小学 8:00 到校。",
                box=[0, 0, 500, 100],
                confidence=0.9,
            ),
            ReadQuestion(label=None, type="fill", stem="   ", box=[0, 0, 1, 1], confidence=0.9),
        ]
    )
    drafts = drafts_from_read(result, 1000, 2000)
    assert [(d.label, d.stem) for d in drafts] == [("3", "阳光小学 8:00 到校。")]
    assert drafts[0].bbox == (0.0, 0.0, 500.0, 200.0)
