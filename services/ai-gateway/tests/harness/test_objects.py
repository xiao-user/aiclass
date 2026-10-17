import json
import random

import pytest

from aigateway.harness.objects import (
    FieldDelta,
    FieldDone,
    ObjectDone,
    ObjectStreamParser,
    fix_json_escapes,
)

SAMPLE = {
    "method": "diagnose",
    "evidence_ids": ["practice-entry", "answer:1"],
    "resource_id": None,
    "question": {
        "phase": "strategy",
        "question": "当 $a=0$ 时，$-a$ 是多少？",
        "answer": {"kind": "number", "value": "0", "choices": []},
        "hints": ["看 $a$ 的符号", "0 的相反数是 0"],
    },
    "message": '你把 {括号} 里的正负号处理对了。\n再想想 0 的情况，中文“引号”和 "英文引号"、反斜杠 \\ 都在。',
    "reason": "确认 $a=0$ 的情形",
    "count": 3,
    "ok": True,
}


def run(text: str, *, size: int | None = None, stream=("message",), seed: int | None = None):
    parser = ObjectStreamParser(stream)
    events = []
    if seed is not None:
        rng = random.Random(seed)
        i = 0
        while i < len(text):
            step = rng.randint(1, 9)
            events += parser.feed(text[i : i + step])
            i += step
    else:
        step = size or len(text)
        for i in range(0, len(text), step):
            events += parser.feed(text[i : i + step])
    return parser, events


def done(events):
    return {e.key: e.value for e in events if isinstance(e, FieldDone)}


@pytest.mark.parametrize("size", [1, 2, 3, 5, 8, 13, 1000])
def test_any_chunking_gives_the_same_object_as_json_loads(size):
    text = json.dumps(SAMPLE, ensure_ascii=False)
    parser, events = run(text, size=size)
    assert parser.closed
    assert done(events) == SAMPLE
    assert events[-1] == ObjectDone(SAMPLE)
    assert parser.value == SAMPLE


def test_random_chunkings_and_ascii_escaped_text_agree_with_json_loads():
    for seed in range(40):
        for ensure_ascii in (True, False):
            text = json.dumps(SAMPLE, ensure_ascii=ensure_ascii, indent=seed % 3 or None)
            _, events = run(text, seed=seed)
            assert done(events) == SAMPLE, (seed, ensure_ascii)
            assert "".join(e.text for e in events if isinstance(e, FieldDelta)) == SAMPLE["message"]


def test_fields_are_announced_then_delivered_in_order():
    text = json.dumps({"a": 1, "message": "hello", "b": [1, 2]})
    _, events = run(text, size=1)
    order = [(type(e).__name__, getattr(e, "key", None)) for e in events]
    assert order[:2] == [("FieldStarted", "a"), ("FieldDone", "a")]
    assert ("FieldStarted", "message") in order
    assert order.index(("FieldStarted", "message")) < order.index(("FieldDone", "message"))
    assert order[-1] == ("ObjectDone", None)


def test_streamed_text_arrives_before_the_string_is_closed():
    parser = ObjectStreamParser(["message"])
    first = parser.feed('{"method": "explain", "message": "先看这一')
    assert FieldDone("method", "explain") in first
    assert [e.text for e in first if isinstance(e, FieldDelta)] == ["先看这一"]
    assert not any(isinstance(e, FieldDone) and e.key == "message" for e in first)
    rest = parser.feed('步。再看下一步。", "reason": "x"}')
    assert [e.text for e in rest if isinstance(e, FieldDelta)] == ["步。再看下一步。"]
    assert FieldDone("message", "先看这一步。再看下一步。") in rest
    assert parser.closed


def test_only_listed_fields_are_streamed():
    _, events = run('{"reason": "abcdef", "message": "xyz"}', size=2, stream=("message",))
    assert [e.key for e in events if isinstance(e, FieldDelta)] == ["message", "message"]
    assert done(events) == {"reason": "abcdef", "message": "xyz"}


@pytest.mark.parametrize("size", [1, 2, 3, 100])
def test_latex_with_single_backslashes_is_kept_in_streamed_and_plain_strings(size):
    # 真实模型常把 \frac 写成单个反斜杠：\f \t \r \b 是合法的 JSON 转义，不能当成控制字符
    text = (
        r'{"message": "$\frac{1}{3}$ 乘 $2\times3$，$\right$，$\sqrt{2}$，$\div$，\(x\)\nx = 3\t结束", '
        r'"reason": "$\frac{1}{3}\triangle$"}'
    )
    _, events = run(text, size=size)
    expected_message = (
        "$\\frac{1}{3}$ 乘 $2\\times3$，$\\right$，$\\sqrt{2}$，$\\div$，\\(x\\)\nx = 3\t结束"
    )
    assert done(events)["message"] == expected_message
    assert "".join(e.text for e in events if isinstance(e, FieldDelta)) == expected_message
    assert done(events)["reason"] == "$\\frac{1}{3}\\triangle$"


@pytest.mark.parametrize("size", [1, 2, 3])
def test_correctly_escaped_backslashes_stay_single(size):
    text = json.dumps({"message": "$\\frac{1}{3}$ 和 $\\\\$", "reason": "$\\frac{1}{3}$"})
    _, events = run(text, size=size)
    assert done(events) == {"message": "$\\frac{1}{3}$ 和 $\\\\$", "reason": "$\\frac{1}{3}$"}


@pytest.mark.parametrize("size", [1, 2, 4, 7])
def test_unicode_escapes_including_surrogate_pairs_survive_chunk_boundaries(size):
    text = '{"message": "\\u4e2d\\u6587 \\ud83d\\ude00 \\u00e9", "other": "\\u4e2d \\ud83d\\ude00"}'
    _, events = run(text, size=size)
    assert done(events) == {"message": "中文 😀 é", "other": "中 😀"}


def test_a_lone_surrogate_does_not_break_the_stream():
    _, events = run('{"message": "a\\ud83dz"}', size=1)
    assert done(events)["message"] == "a�z"


def test_text_around_the_object_is_ignored():
    text = '好的，结果如下：\n```json\n{"a": 1, "message": "hi"}\n```\n以上。{"a": 2}'
    parser, events = run(text, size=3)
    assert done(events) == {"a": 1, "message": "hi"}
    assert parser.closed
    assert parser.feed('{"a": 3}') == []


def test_nested_values_with_braces_and_brackets_inside_strings():
    value = {"q": {"text": "括号 } ] { [ 都在字符串里", "list": [{"x": 'a\\"b'}, [1, [2]]]}}
    text = json.dumps(value) + "  "
    _, events = run(text, size=1)
    assert done(events) == value


def test_scalars_wait_for_their_delimiter():
    parser = ObjectStreamParser()
    assert not [e for e in parser.feed('{"n": 12') if isinstance(e, FieldDone)]
    assert [e for e in parser.feed("3, ") if isinstance(e, FieldDone)] == [FieldDone("n", 123)]
    assert parser.feed('"flag": true}')[-1] == ObjectDone({"n": 123, "flag": True})


def test_a_truncated_object_keeps_the_fields_that_finished():
    text = json.dumps(SAMPLE, ensure_ascii=False)
    parser, events = run(text[: text.index('"reason"') + 12], size=5)
    assert not parser.closed
    assert set(parser.value) == {"method", "evidence_ids", "resource_id", "question", "message"}
    assert not any(isinstance(e, ObjectDone) for e in events)


def test_a_message_that_is_null_is_a_plain_field():
    _, events = run('{"message": null, "reason": "r"}', size=1)
    assert done(events) == {"message": None, "reason": "r"}
    assert not [e for e in events if isinstance(e, FieldDelta)]


def test_raw_newlines_inside_strings_are_tolerated():
    _, events = run('{"message": "第一行\n第二行", "reason": "a\nb"}', size=1)
    assert done(events) == {"message": "第一行\n第二行", "reason": "a\nb"}


@pytest.mark.parametrize("bad", ['{"a" 1}', "{a: 1}", '{"a": 1, 2}'])
def test_malformed_structure_raises(bad):
    parser = ObjectStreamParser()
    with pytest.raises(ValueError):
        parser.feed(bad)


@pytest.mark.parametrize(
    ("raw", "expected"),
    [
        (r'"\frac"', "\\frac"),
        (r'"\\frac"', "\\frac"),
        (r'"a\nb"', "a\nb"),
        (r'"a\t结束"', "a\t结束"),
        (r'"a\tb"', "a\\tb"),  # 制表符后面接字母，更像 \tb 这样的 LaTeX（\times、\triangle）
        (r'"\times"', "\\times"),
        (r'"\right"', "\\right"),
        (r'"\sqrt{2}"', "\\sqrt{2}"),
        (r'"\(x\)"', "\\(x\\)"),
        (r'"中"', "中"),
        (r'"\uZZZZ"', "\\uZZZZ"),
        (r'"\""', '"'),
        (r'"\/"', "/"),
    ],
)
def test_fix_json_escapes_makes_latex_valid_json(raw, expected):
    assert json.loads(fix_json_escapes(raw)) == expected


def test_a_missing_comma_between_fields_is_tolerated():
    parser, events = run('{"a": 1 "b": 2}', size=1)
    assert done(events) == {"a": 1, "b": 2}
    assert parser.closed


def test_a_trailing_comma_inside_a_field_value_does_not_break_the_field():
    # 新问题里的提示数组写成 ["a", "b",]：以前整轮决策解析失败、退回降级路线
    parser = ObjectStreamParser(("message",))
    events = parser.feed('{"question": {"hints": ["a", "b",], "on_correct": "对",}, "reason": "x"}')
    done = [e for e in events if isinstance(e, FieldDone) and e.key == "question"]
    assert done[0].value == {"hints": ["a", "b"], "on_correct": "对"}
