"""课堂大屏取答案键（ai-protocol.md 4.14）：数据集自己的解析印证了答案才算 corroborated，认不出来一律 reference。"""

import pytest

from aigateway.bank import BankEntry, Reference
from aigateway.practice.keys import answer_key, answer_status
from aigateway.protocol.base import ProblemType
from aigateway.protocol.problem import Problem, ProblemOption


def entry(kind: str, value: str, analysis: str | None) -> BankEntry:
    choice = kind == "choice"
    return BankEntry(
        problem=Problem(
            id="cmm-1",
            type=ProblemType.choice if choice else ProblemType.fill,
            stem="题干",
            options=[
                ProblemOption(key=k, text=f"${n}$")
                for k, n in zip("abcd", (2, 4, 6, 8), strict=True)
            ]
            if choice
            else [],
        ),
        reference=Reference(kind, value, analysis),
    )


@pytest.mark.parametrize(
    ("analysis", "expected"),
    [
        ("【解答】……，故选 B.", "corroborated"),
        ("所以 CE=4，故选：b。", "corroborated"),
        ("故选（B）", "corroborated"),
        ("……故选 C.", "reference"),  # 解析和答案对不上：不当真
        ("先选 A 再改：故选 A。最后故选 B。", "reference"),  # 两个结论：没把握
        ("由垂径定理得 CE=4。", "reference"),  # 没写结论
        (None, "reference"),
    ],
)
def test_choice_is_corroborated_only_by_the_same_letter(analysis, expected):
    assert answer_status(entry("choice", "b", analysis)) == expected


@pytest.mark.parametrize(
    ("value", "analysis", "expected"),
    [
        ("12", "解得 x=12，故答案为：12。", "corroborated"),
        ("12", "故答案为 $x=12$.", "corroborated"),
        ("\\frac{1}{2}", "故答案为：0.5", "corroborated"),
        ("2\\sqrt{3}", "故答案为：$2\\sqrt{3}$；", "corroborated"),
        ("12", "故答案为：13。", "reference"),
        ("12", "所以周长是 12。", "reference"),
        ("12", "故答案为：见解析图", "reference"),
    ],
)
def test_number_is_corroborated_when_the_stated_answer_judges_equal(value, analysis, expected):
    assert answer_status(entry("number", value, analysis)) == expected


def test_key_carries_label_solution_and_never_the_option_text_as_answer():
    key = answer_key(entry("choice", "B", "故选 B."))
    assert key is not None
    wire = key.to_wire()
    assert wire == {
        "problemId": "cmm-1",
        "kind": "choice",
        "option": "b",
        "answerLabel": "B. $4$",
        "solution": "故选 B.",
        "answerStatus": "corroborated",
    }
    number = answer_key(entry("number", "12", None))
    assert (
        number is not None and number.to_wire()["text"] == "12" and "option" not in number.to_wire()
    )
