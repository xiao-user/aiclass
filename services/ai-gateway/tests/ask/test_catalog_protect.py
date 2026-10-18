"""答疑的知识点目录和"学生带来的式子"的保护（docs/tech/ask-agent.md 第 5、6 节）。"""

import pytest

from aigateway.ask.catalog import Catalog
from aigateway.ask.protect import results
from aigateway.protocol.tutor import KnowledgeState


@pytest.fixture
def catalog(content_dir):
    return Catalog.load(content_dir)


def test_the_shared_catalog_files_agree(catalog):
    assert len(catalog.chapters) == 31 and len(catalog.skills) == 285
    assert catalog.problems() == []


def test_the_outline_lists_every_chapter_with_its_skills(catalog):
    lines = catalog.outline.splitlines()
    assert len(lines) == 31
    rational_ops = next(line for line in lines if line.startswith("m7a-rational-ops "))
    assert "有理数的运算（七上）" in rational_ops and "multiply-rational 有理数乘法" in rational_ops


def test_focus_accepts_full_or_short_skill_ids_and_drops_unknown_ones(catalog):
    multiply = "m7a-rational-ops.multiply-rational"
    assert catalog.resolve("m7a-rational-ops", "multiply-rational") == (
        "m7a-rational-ops",
        multiply,
    )
    assert catalog.resolve(None, multiply) == ("m7a-rational-ops", multiply)
    assert catalog.resolve("m7a-rational", "power") == ("m7a-rational", None)  # 不是这一章的细则
    assert catalog.resolve("nope", "nope") == (None, None)


def test_weakest_prerequisite_follows_the_client_rule(catalog):
    def state(kp, mastery, n):
        return KnowledgeState(knowledge_point_id=kp, mastery=mastery, evidence_count=n)

    states = {
        s.knowledge_point_id: s
        for s in (
            state("m8a-polynomial-mult", 0.52, 5),
            state("m7a-linear-eq-app", 0.40, 1),  # 证据不够，不算
            state("m7a-algebraic-expr", 0.70, 6),  # 不弱
        )
    }
    assert catalog.weakest_prerequisite("m8a-fraction", states) == "m8a-polynomial-mult"
    assert catalog.weakest_prerequisite("m7a-rational", states) is None


def test_a_skill_detail_has_the_pitfalls_and_prerequisites(catalog):
    detail = catalog.detail("m8a-fraction.fraction-equation")
    assert "去分母时漏乘不含分母的项" in detail and "先学：" in detail


@pytest.mark.parametrize(
    ("text", "values"),
    [
        ("3x+5=20 怎么解？", ("x=5", "5")),
        ("解方程2x-3=7", ("x=5", "5")),
        ("(−3)+(−5)等于几", ("-8",)),
        ("$\\frac{1}{2}+\\frac{1}{3}$ 是多少", ("5/6",)),
        ("3+5×2=？", ("13",)),
        ("０.8x=96", ("x=120", "120")),
    ],
)
def test_the_results_of_a_students_own_math_are_protected(text, values):
    assert [p.values for p in results(text)] == [values]


@pytest.mark.parametrize(
    "text",
    [
        "为什么负负得正？",
        "为什么 (-1)×(-1)=1",  # 已经写出结果的式子：不是要算的
        "(a+b)²=a²+2ab+b²怎么来的",  # 恒等式
        "打八折，利润20%",  # 百分数不是算式
        "-5 的相反数是多少",
        "第5题怎么做",
        "2x+3 怎么化简",  # 没有等号的式子：不知道要求什么
    ],
)
def test_concept_questions_protect_nothing(text):
    assert results(text) == []
