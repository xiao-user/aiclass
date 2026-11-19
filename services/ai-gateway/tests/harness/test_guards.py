"""按句过守卫：流式文字一句写完才放出，被拦、被改写的句子按设定去掉。"""

from aigateway.education.guards import (
    AnswerLeakGuard,
    GuardContext,
    KeywordModeration,
    NoQuestionGuard,
    ProtectedAnswer,
    numbers_in,
)
from aigateway.harness.guards import SentenceFilter, filter_text


def test_leak_guard_ignores_numbers_from_the_stem():
    ctx = GuardContext(protected=[ProtectedAnswer("step", ("96",))], public_text="进价 80 元")
    guard = AnswerLeakGuard()
    assert guard.check("进价是 80 元。", ctx).action == "allow"
    assert guard.check("售价是 $96$ 元。", ctx).action == "rewrite"
    assert guard.check("算式是 80×1.2=９６。", ctx).action == "rewrite"


def test_leak_guard_reads_a_latex_fraction_as_one_number():
    guard = AnswerLeakGuard()
    for answer in ("-1/5", "-\\frac{1}{5}"):
        ctx = GuardContext(
            protected=[ProtectedAnswer("final", (answer,))], public_text="求 -5 的倒数"
        )
        assert guard.check("所以答案是 $-\\frac{1}{5}$。", ctx).action == "rewrite"
        assert guard.check("所以答案是 -1/5。", ctx).action == "rewrite"
    expression = GuardContext(protected=[ProtectedAnswer("final", ("x=\\frac{1}{5}",))])
    assert guard.check("所以 x=1/5。", expression).action == "rewrite"


def test_latex_fractions_in_the_stem_stay_public_and_mixed_numbers_stay_two_numbers():
    restated = "先把 $\\frac{1}{4}$ 和 $\\frac{1}{5}$ 通分。"
    for answer in ("1/4", "\\frac{1}{4}"):
        ctx = GuardContext(
            protected=[ProtectedAnswer("final", (answer,))],
            public_text="比较 $\\frac{1}{4}$ 和 $\\frac{1}{5}$ 的大小",
        )
        assert AnswerLeakGuard().check(restated, ctx).action == "allow"
        assert AnswerLeakGuard().check("所以答案是 $\\frac{1}{4}$。", ctx).action == "rewrite"
    assert numbers_in("$1\\frac{1}{2}$ 和 $\\frac{-1}{5}$") == {"1", "1/2", "-1/5"}


def test_filter_text_keeps_only_the_safe_sentences():
    ctx = GuardContext(protected=[ProtectedAnswer("final", ("120",))], public_text="进价 80 元")
    text = "进价是 80 元。所以标价是 120 元。你再算算售价？"
    guards = (AnswerLeakGuard(), NoQuestionGuard())
    assert filter_text(text, guards, ctx) == "进价是 80 元。"


LEAK = GuardContext(protected=[ProtectedAnswer("final", ("120",))], public_text="进价为 80 元")


def sentence_filter(*, drop_rewrites=False):
    guards = (KeywordModeration(), NoQuestionGuard(), AnswerLeakGuard())
    return SentenceFilter(guards, LEAK, label="m", drop_rewrites=drop_rewrites)


def test_sentence_filter_releases_a_sentence_as_soon_as_it_is_complete():
    filtered = sentence_filter()
    assert filtered.feed("先看进价") == []
    assert filtered.feed("是 80 元。再看") == ["先看进价是 80 元。"]
    assert filtered.feed("售价。") == ["再看售价。"]
    assert filtered.released == ["先看进价是 80 元。", "再看售价。"] and not filtered.hits


def test_sentence_filter_keeps_an_unfinished_tail_until_it_is_final():
    filtered = sentence_filter()
    assert filtered.feed("第一句。没写完的半句") == ["第一句。"]
    assert filtered.feed("") == []
    assert filtered.feed("", final=True) == ["没写完的半句"]
    assert filtered.feed("", final=True) == []


def test_sentence_filter_gives_the_same_result_however_the_text_is_chunked():
    text = "先看进价是 80 元。所以标价是 120 元。你觉得呢？再算一遍售价。"
    whole = sentence_filter(drop_rewrites=True)
    expected = whole.feed(text, final=True)
    assert expected == ["先看进价是 80 元。", "再算一遍售价。"]
    for size in (1, 2, 3, 5, 8):
        chunked, out = sentence_filter(drop_rewrites=True), []
        for i in range(0, len(text), size):
            out += chunked.feed(text[i : i + size])
        out += chunked.feed("", final=True)
        assert out == expected, size
        assert [hit.guard for hit in chunked.hits] == ["answer_leak", "no_question"]


def test_sentence_filter_rewrites_by_default_and_drops_with_drop_rewrites():
    leaking = "所以标价是 120 元。"
    rewritten = sentence_filter().feed(leaking)
    assert rewritten and "120" not in rewritten[0]
    dropped = sentence_filter(drop_rewrites=True)
    assert dropped.feed(leaking) == [] and dropped.released == []
    assert dropped.hits and dropped.hits[0].label == "m"


def test_sentence_filter_blocks_moderation_words():
    filtered = sentence_filter()
    assert filtered.feed("聊聊赌博的概率。先算进价。") == ["先算进价。"]
    assert filtered.hits[0].guard == "moderation"


def test_no_question_guard_blocks_only_sentences_that_end_with_a_question_mark():
    guard, ctx = NoQuestionGuard(), GuardContext()
    for sentence in ("你觉得呢？", "what is x?", "你觉得呢？ "):
        assert guard.check(sentence, ctx).action == "block", sentence
    for sentence in ("先看关系式。", "为什么？因为它是 0.8 倍。", "好！"):
        assert guard.check(sentence, ctx).action == "allow", sentence
