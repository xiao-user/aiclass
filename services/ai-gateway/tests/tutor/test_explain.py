"""板书讲解的零件（tutor/explain.py）：核验过的答案、程序写的结论一拍、降级的板。"""

import dataclasses
from types import SimpleNamespace

import pytest
from pydantic import ValidationError

from aigateway.protocol.blocks import TUTOR_BLOCK, BeatBlock
from aigateway.protocol.problem import Problem
from aigateway.tutor import explain
from aigateway.tutor.agent import Evidence
from aigateway.tutor.authoring import LessonPlan, plan_to_script
from aigateway.tutor.board import MAX_BEATS, MAX_SAY

from ..tutor_kit import ABS, ABS_PLAN, SHIRT, SHIRT_PLAN


def script_of(plan, problem):
    return plan_to_script(LessonPlan.model_validate(plan), Problem.model_validate(problem))


# ---------------------------------------------------------------- 核验过的答案


def test_a_number_answer_is_verified_by_its_number():
    verified = explain.verified_of(script_of(SHIRT_PLAN, SHIRT))
    assert verified.numbers == (160.0,) and not verified.letters and verified.checkable


def test_a_choice_answer_is_verified_by_its_letter():
    verified = explain.verified_of(script_of(ABS_PLAN, ABS))
    assert verified.letters == {"b"} and verified.numbers == ()


def test_the_same_value_written_twice_is_listed_once():
    plan = {**SHIRT_PLAN, "answers": [{"kind": "number", "value": "24/5"}]}
    script = script_of(plan, SHIRT)
    verified = explain.verified_of(script)
    assert verified.numbers == pytest.approx((4.8,))
    extra = dataclasses.replace(script.summary, final_values=("24/5", "4.8", "6"))
    more = explain.verified_of(dataclasses.replace(script, summary=extra))
    assert more.numbers == pytest.approx((4.8, 6.0))


def test_an_equation_answer_is_checked_by_its_value():
    plan = {**SHIRT_PLAN, "answers": [{"kind": "expression", "value": "x=160"}]}
    assert explain.verified_of(script_of(plan, SHIRT)).numbers == (160.0,)


def test_an_answer_that_is_an_expression_in_letters_cannot_be_checked():
    plan = {**SHIRT_PLAN, "answers": [{"kind": "expression", "value": "(x-3)(x+3)"}]}
    assert not explain.verified_of(script_of(plan, SHIRT)).checkable


def test_every_part_of_a_multi_part_problem_counts():
    plan = {
        **SHIRT_PLAN,
        "answers": [{"kind": "number", "value": "160"}, {"kind": "number", "value": "32"}],
    }
    problem = {**SHIRT, "stem": "（1）这件衬衫的标价是多少元？（2）打折后便宜了多少元？"}
    assert explain.verified_of(script_of(plan, problem)).numbers == (160.0, 32.0)


# ---------------------------------------------------------------- 程序写的结论一拍


def test_the_programs_conclusion_says_the_answer_and_circles_it():
    beat = explain.conclusion_beat("标价是 160 元")
    assert beat["say"] == "所以，标价是 160 元。"
    assert beat["acts"] == [
        {"do": "card", "at": 0, "card": "end-c", "kind": "result", "title": "结论"},
        {"do": "write", "at": 0, "line": "end-l", "kind": "text", "content": "标价是 160 元"},
        {"do": "circle", "at": 0, "line": "end-l"},
    ]
    BeatBlock.model_validate({**beat, "id": "b1"})


def test_a_long_answer_is_pointed_at_instead_of_read_out():
    answer = "答案" * 40
    beat = explain.conclusion_beat(answer)
    assert beat["say"] == "所以，最终的答案就在这一行。" and beat["acts"][1]["content"] == answer


# ---------------------------------------------------------------- 降级的板


def test_the_fallback_board_has_a_step_card_per_checkpoint_and_ends_with_the_answer():
    beats = explain.fallback_beats(script_of(ABS_PLAN, ABS))
    assert [b["say"] for b in beats[:-1]] == [
        "是到 0 的距离",
        "距离是正的",
        "离原点最近的数绝对值最小",
    ]
    titles = [a["title"] for b in beats for a in b["acts"] if a["do"] == "card"]
    assert titles == ["第 1 步", "第 2 步", "第 3 步", "结论"]
    first = beats[0]["acts"]
    assert [a["do"] for a in first] == ["card", "write", "highlight"]
    assert first[1]["content"] == "是到 0 的距离" and first[2]["line"] == first[1]["line"]
    assert beats[-1]["acts"][1]["content"] == ABS_PLAN["final_answer"]


def test_every_fallback_beat_is_a_valid_beat_and_its_ids_are_unique():
    beats = explain.fallback_beats(script_of(SHIRT_PLAN, SHIRT))
    cards, lines = [], []
    for number, beat in enumerate(beats):
        block = TUTOR_BLOCK.validate_python({**beat, "id": f"b{number}"})
        for act in block.acts:
            if act.do == "card":
                cards.append(act.card)
            elif act.do == "write":
                lines.append(act.line)
            else:
                assert act.line in lines  # 标的是已经写过的行
    assert len(set(cards)) == len(cards) and len(set(lines)) == len(lines)


def test_a_long_solution_is_split_into_sentences_and_the_board_stays_within_the_limit():
    plan = {**ABS_PLAN, "final_hints": [*ABS_PLAN["final_hints"][:-1], "第一句。第二句。" * 20]}
    beats = explain.fallback_beats(script_of(plan, ABS))
    assert len(beats) == MAX_BEATS
    assert beats[-1]["say"].startswith("所以，")


def test_without_a_final_answer_there_is_no_conclusion_to_add():
    script = script_of(ABS_PLAN, ABS)
    bare = dataclasses.replace(
        script, summary=dataclasses.replace(script.summary, final_answer=None)
    )
    assert all(not b["say"].startswith("所以") for b in explain.fallback_beats(bare))


def test_pieces_split_at_sentence_ends_then_at_commas():
    assert explain._pieces("先算括号。再算乘法；最后相加！") == [
        "先算括号。",
        "再算乘法；",
        "最后相加！",
    ]
    long = "，".join(["这是很长的一小段话"] * 20) + "。"
    pieces = explain._pieces(long)
    assert len(pieces) > 1 and all(len(p) <= MAX_SAY for p in pieces)
    assert "".join(pieces) == long
    assert explain._pieces("没有标点也没有逗号" * 20)[0].startswith(
        "没有标点"
    )  # 实在没处断就整句留着
    assert explain._pieces("  ") == []


# ---------------------------------------------------------------- 协议里的块


def test_a_beat_block_round_trips_through_the_wire_format():
    raw = {
        "type": "beat",
        "id": "b1",
        "say": "先看已知。",
        "acts": [{"do": "write", "at": 2, "line": "l1", "kind": "text", "content": "已知"}],
    }
    block = TUTOR_BLOCK.validate_python(raw)
    assert block.to_wire() == raw
    assert TUTOR_BLOCK.validate_python({"type": "beat", "id": "b2", "say": "好"}).acts == []


def test_an_act_the_client_does_not_know_never_leaves_the_gateway():
    with pytest.raises(ValidationError):
        TUTOR_BLOCK.validate_python(
            {"type": "beat", "id": "b1", "say": "好", "acts": [{"do": "sparkle"}]}
        )


# ---------------------------------------------------------------- 学生暴露过的误解


def answer(misconception, verdict="incorrect"):
    return Evidence(
        id="e",
        resource_id="p2",
        question="q",
        input={},
        verdict=verdict,
        misconception=misconception,
    )


def test_only_a_wrong_answer_can_name_a_misconception():
    script = script_of(ABS_PLAN, ABS)
    agent = SimpleNamespace(script=script, evidence=[answer("m1", "correct"), answer("m2")])
    assert explain.misconceptions_hit(agent) == ("以为负数的绝对值还是负数",)
    assert explain.misconceptions_hit(SimpleNamespace(script=script, evidence=[answer(None)])) == ()


def test_at_most_two_misconceptions_are_told_each_once_in_the_order_they_came():
    third = {
        "id": "m3",
        "description": "第三个误解",
        "cause": "concept",
        "signals": [],
        "feedback": "不对。",
        "repair": "举例。",
    }
    script = script_of({**ABS_PLAN, "misconceptions": [*ABS_PLAN["misconceptions"], third]}, ABS)
    agent = SimpleNamespace(
        script=script, evidence=[answer("m2"), answer("m1"), answer("m2"), answer("m3")]
    )
    assert explain.misconceptions_hit(agent) == (
        "以为负数的绝对值还是负数",
        "把“绝对值最小”当成“数最小”",
    )
