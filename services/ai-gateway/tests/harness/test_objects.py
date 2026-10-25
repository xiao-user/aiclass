import json
import random
from time import perf_counter

import pytest

from aigateway.harness.objects import (
    FieldDelta,
    FieldDone,
    FieldStarted,
    ItemDone,
    ObjectDone,
    ObjectStreamParser,
    fix_json_escapes,
    loads,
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


def run(
    text: str, *, size: int | None = None, stream=("message",), items=(), seed: int | None = None
):
    parser = ObjectStreamParser(stream, items)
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


# 在旧实现上逐份采集并核对过；期望值手写，不能用新解析器生成。
@pytest.mark.parametrize("size", [1, 2, 3, 5, 7, None])
@pytest.mark.parametrize(
    ("text", "expected"),
    [
        (
            r'{"message":"好","questions":[{"text":"\frac{1}{2} \sqrt{x} \times", '
            r'"options":["{}[]", "a\"b", "c\\d"]}],"ok":true}',
            [
                FieldStarted("message"),
                FieldDelta("message", "好"),
                FieldDone("message", "好"),
                FieldStarted("questions"),
                FieldDone(
                    "questions",
                    [{"text": r"\frac{1}{2} \sqrt{x} \times", "options": ["{}[]", 'a"b', "c\\d"]}],
                ),
                FieldStarted("ok"),
                FieldDone("ok", True),
                ObjectDone(
                    {
                        "message": "好",
                        "questions": [
                            {
                                "text": r"\frac{1}{2} \sqrt{x} \times",
                                "options": ["{}[]", 'a"b', "c\\d"],
                            }
                        ],
                        "ok": True,
                    }
                ),
            ],
        ),
        (
            '{"a":{"nested":[[1],{"text":"} ] { ["}]},"message":"好",'
            '"questions":["\\u4e2d \\ud83d\\ude00",null,2]}',
            [
                FieldStarted("a"),
                FieldDone("a", {"nested": [[1], {"text": "} ] { ["}]}),
                FieldStarted("message"),
                FieldDelta("message", "好"),
                FieldDone("message", "好"),
                FieldStarted("questions"),
                FieldDone("questions", ["中 😀", None, 2]),
                ObjectDone(
                    {
                        "a": {"nested": [[1], {"text": "} ] { ["}]},
                        "message": "好",
                        "questions": ["中 😀", None, 2],
                    }
                ),
            ],
        ),
        (
            '{"questions":[{"text":"第一行\n第二行",},],"message":"好","n":-1.5}',
            [
                FieldStarted("questions"),
                FieldDone("questions", [{"text": "第一行\n第二行"}]),
                FieldStarted("message"),
                FieldDelta("message", "好"),
                FieldDone("message", "好"),
                FieldStarted("n"),
                FieldDone("n", -1.5),
                ObjectDone({"questions": [{"text": "第一行\n第二行"}], "message": "好", "n": -1.5}),
            ],
        ),
    ],
)
def test_default_events_match_captured_legacy_sequences(text, expected, size):
    parser, events = run(text, size=size)
    assert events == expected
    assert parser.closed and parser.value == expected[-1].value


@pytest.mark.parametrize("size", [1, 2, 3, 5, 7, None])
@pytest.mark.parametrize(
    ("raw", "message"),
    [
        ('[{"x":1}{"x":2}]', "Expecting ',' delimiter: line 1 column 9 (char 8)"),
        ("[1,,2]", "Expecting value: line 1 column 4 (char 3)"),
        ('[,{"x":1}]', "Expecting value: line 1 column 2 (char 1)"),
        ('[{"x":}]', "Expecting value: line 1 column 7 (char 6)"),
    ],
)
def test_default_array_errors_match_captured_legacy_errors(raw, message, size):
    with pytest.raises(json.JSONDecodeError) as caught:
        run('{"questions":' + raw + "}", size=size)
    assert str(caught.value) == message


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


@pytest.mark.parametrize(
    ("raw", "value", "delimiter"),
    [
        (
            '{"options":[{"x":"{}[]"}],"figure_boxes":[[1,2]]}',
            {"options": [{"x": "{}[]"}], "figure_boxes": [[1, 2]]},
            "",
        ),
        ('[1,{"nested":[2]}]', [1, {"nested": [2]}], ""),
        (r'"{}[] a\"b c\\d"', '{}[] a"b c\\d', ""),
        ("-12.5e+2", -1250, ","),
        ("12", 12, "]"),
        ("true", True, " "),
        ("false", False, "\n"),
        ("null", None, "\t"),
    ],
)
def test_item_is_delivered_in_the_feed_that_completes_it(raw, value, delimiter):
    parser = ObjectStreamParser(stream_items=("questions",))
    assert parser.feed('{"a":1,"questions":[') == [
        FieldStarted("a"),
        FieldDone("a", 1),
        FieldStarted("questions"),
    ]
    completion = raw + delimiter
    for char in completion[:-1]:
        assert parser.feed(char) == []
    events = parser.feed(completion[-1])
    assert events == [ItemDone("questions", 0, value)] + (
        [FieldDone("questions", [value])] if delimiter == "]" else []
    )
    if delimiter != "]":
        assert parser.feed("]") == [FieldDone("questions", [value])]
    assert parser.feed(',"b":2}') == [
        FieldStarted("b"),
        FieldDone("b", 2),
        ObjectDone({"a": 1, "questions": [value], "b": 2}),
    ]
    assert parser.closed


@pytest.mark.parametrize("size", [1, 2, 3, 5, 7, None])
@pytest.mark.parametrize("raw", ["[]", "[ ]", "[\n\t]"])
def test_empty_subscribed_array_has_no_items(raw, size):
    parser, events = run('{"questions":' + raw + "}", size=size, items=("questions",))
    assert events == [
        FieldStarted("questions"),
        FieldDone("questions", []),
        ObjectDone({"questions": []}),
    ]
    assert parser.closed


@pytest.mark.parametrize("size", [1, 2, 3, 5, 7, None])
@pytest.mark.parametrize("value", [None, True, False, 12, -1.5, "text", {"nested": [1, 2]}])
def test_subscribed_non_array_keeps_plain_field_behavior(value, size):
    text = json.dumps({"questions": value})
    plain, expected = run(text, size=size)
    parser, events = run(text, size=size, items=("questions",))
    assert (
        events
        == expected
        == [
            FieldStarted("questions"),
            FieldDone("questions", value),
            ObjectDone({"questions": value}),
        ]
    )
    assert parser.value == plain.value


@pytest.mark.parametrize("size", [1, 2, 3, 5, 7, None])
def test_item_loading_preserves_legacy_tolerance_and_unicode(size):
    text = (
        r'{"questions":[{"text":"\frac{1}{2} \sqrt{x} \times a\"b c\\d {}[]",'
        r'"options":["\u4e2d", "\ud83d\ude00",],"figure_boxes":[[1,2,],],},'
        '"第一行\n第二行",],"message":"好"}'
    )
    values = [
        {
            "text": r'\frac{1}{2} \sqrt{x} \times a"b c\d {}[]',
            "options": ["中", "😀"],
            "figure_boxes": [[1, 2]],
        },
        "第一行\n第二行",
    ]
    plain, _ = run(text, size=size)
    parser, events = run(text, size=size, items=("questions",))
    item_events = [e for e in events if isinstance(e, ItemDone)]
    assert item_events == [ItemDone("questions", i, v) for i, v in enumerate(values)]
    assert done(events)["questions"] == values == loads(text)["questions"]
    assert parser.value == plain.value == {"questions": values, "message": "好"}
    assert events[-1] == ObjectDone(parser.value)
    assert events.index(item_events[-1]) < events.index(FieldDone("questions", values))
    assert FieldDelta("message", "好") in events


@pytest.mark.parametrize("seed", [0, 7, 21, 42, 99])
@pytest.mark.parametrize("ensure_ascii", [False, True])
def test_random_item_chunking_has_exact_values_order_and_delivery_time(seed, ensure_ascii):
    values = [
        {"options": ["}]{[", 'a"b\\c', "中😀"], "figure_boxes": [[1, 2], [3, 4]]},
        [None, {"nested": [True, False]}],
        "string",
        42,
        -3.5,
        True,
        False,
        None,
    ]
    prefix = '{"a":1,"questions":['
    raw_items = [json.dumps(v, ensure_ascii=ensure_ascii) for v in values]
    text = prefix + ",".join(raw_items) + '],"b":2}'
    # 完成位置来自输入的已知边界；标量需要收到后面的分隔符。
    boundaries = []
    offset = len(prefix)
    for raw in raw_items:
        offset += len(raw)
        boundaries.append(offset + (raw[0] not in '{["'))
        offset += 1
    parser = ObjectStreamParser(stream_items=("questions",))
    events, start = [], 0
    rng = random.Random(seed)
    while start < len(text):
        end = min(len(text), start + rng.randint(1, 37))
        batch = parser.feed(text[start:end])
        assert [e for e in batch if isinstance(e, ItemDone)] == [
            ItemDone("questions", i, value)
            for i, (boundary, value) in enumerate(zip(boundaries, values, strict=True))
            if start < boundary <= end
        ]
        events += batch
        start = end
    expected = json.loads(text)
    assert events == [
        FieldStarted("a"),
        FieldDone("a", 1),
        FieldStarted("questions"),
        *[ItemDone("questions", i, v) for i, v in enumerate(values)],
        FieldDone("questions", values),
        FieldStarted("b"),
        FieldDone("b", 2),
        ObjectDone(expected),
    ]
    assert done(events)["questions"] == [e.value for e in events if isinstance(e, ItemDone)]
    assert parser.closed and parser.value == expected


def test_multiple_subscriptions_reset_index_and_leave_other_arrays_plain():
    parser = ObjectStreamParser(stream_items=("first", "second"))
    assert parser.feed('{"first":[1,2],"plain":[3],"second":[4]}') == [
        FieldStarted("first"),
        ItemDone("first", 0, 1),
        ItemDone("first", 1, 2),
        FieldDone("first", [1, 2]),
        FieldStarted("plain"),
        FieldDone("plain", [3]),
        FieldStarted("second"),
        ItemDone("second", 0, 4),
        FieldDone("second", [4]),
        ObjectDone({"first": [1, 2], "plain": [3], "second": [4]}),
    ]


@pytest.mark.parametrize("size", [1, 2, 3, 5, 7, None])
@pytest.mark.parametrize("raw", ['[{"x":1}{"x":2}]', "[1,,2]", '[,{"x":1}]', "[,]"])
def test_subscribed_array_rejects_missing_repeated_or_leading_commas(raw, size):
    with pytest.raises(ValueError):
        run('{"questions":' + raw + "}", size=size, items=("questions",))


@pytest.mark.parametrize("raw", ['{"x":}', "[1 2]", '{"x":1]', "tru,", "01 ", "1e+]"])
def test_bad_item_raises_in_the_feed_that_completes_it(raw):
    parser = ObjectStreamParser(stream_items=("questions",))
    assert parser.feed('{"questions":[') == [FieldStarted("questions")]
    for char in raw[:-1]:
        assert parser.feed(char) == []
    with pytest.raises(ValueError):
        parser.feed(raw[-1])
    assert not parser.closed
    assert parser.value == {}


def test_string_and_item_subscriptions_must_not_overlap():
    with pytest.raises(ValueError, match="overlap"):
        ObjectStreamParser(("message", "questions"), ("questions",))


def test_character_feeds_of_large_subscribed_array_complete_in_linear_time():
    values = [{"id": i, "text": "a" * 65, "nested": [1, {"x": "{}[]"}]} for i in range(2000)]
    text = json.dumps({"questions": values})
    assert len(text) >= 200_000
    parser = ObjectStreamParser(stream_items=("questions",))
    events = []
    started = perf_counter()
    for char in text:
        events += parser.feed(char)
    elapsed = perf_counter() - started
    assert elapsed < 3, f"逐字符扫描 {len(text)} 字符耗时 {elapsed:.2f}s"
    assert [e for e in events if isinstance(e, ItemDone)] == [
        ItemDone("questions", i, v) for i, v in enumerate(values)
    ]
    assert events[-2:] == [FieldDone("questions", values), ObjectDone({"questions": values})]
