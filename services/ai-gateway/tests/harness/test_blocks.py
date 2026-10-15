from aigateway.education.guards import AnswerLeakGuard, GuardContext, ProtectedAnswer
from aigateway.harness.blocks import (
    BlockClosed,
    BlockOpened,
    BlockRejected,
    BlockStreamParser,
    BlockText,
    SentenceGate,
)
from aigateway.protocol.blocks import FeedbackBlock, MathBlock, QuestionBlock
from aigateway.tutor.blocks import TUTOR_CODEC

OUTPUT = (
    '<block type="feedback" tone="positive">对！利润率是相对**进价**算的。</block>\n'
    '<block type="math">{"latex": "80 \\\\times 1.2"}</block>'
    '<block type="question">售价是多少元？</block>'
)


def parse_in_chunks(text: str, size: int):
    parser = BlockStreamParser("t1", TUTOR_CODEC)
    events = []
    for i in range(0, len(text), size):
        events.extend(parser.feed(text[i : i + size]))
    events.extend(parser.close())
    return events


def test_parses_blocks_regardless_of_chunk_boundaries():
    for size in (1, 3, 7, 50, 1000):
        events = parse_in_chunks(OUTPUT, size)
        closed = [e.block for e in events if isinstance(e, BlockClosed)]
        assert [type(b) for b in closed] == [FeedbackBlock, MathBlock, QuestionBlock], size
        assert closed[0].markdown == "对！利润率是相对**进价**算的。"
        assert closed[0].tone == "positive"
        assert closed[1].latex == "80 \\times 1.2"
        # 可流式块的文字逐段放出，拼起来就是完整正文
        text = "".join(e.text for e in events if isinstance(e, BlockText) and e.block_id == "t1-b1")
        assert text == closed[0].markdown


def test_unclosed_block_is_finished_at_end_and_invalid_block_rejected():
    events = parse_in_chunks('<block type="hint" level="2">设标价为 $x$ 元', 5)
    assert isinstance(events[0], BlockOpened)
    assert events[-1].block.level == 2
    rejected = parse_in_chunks('<block type="math">not json</block>', 4)
    assert isinstance(rejected[-1], BlockRejected)


def test_text_outside_blocks_is_ignored():
    events = parse_in_chunks('好的，下面是回复：<block type="text">先读题。</block>多余的话', 4)
    closed = [e.block for e in events if isinstance(e, BlockClosed)]
    assert len(closed) == 1 and closed[0].markdown == "先读题。"


def test_sentence_gate_rewrites_leaking_sentence_only():
    ctx = GuardContext(
        protected=[ProtectedAnswer("final", ("120",))],
        public_text="进价为 80 元的商品按标价的八折出售，仍可获利 20%",
    )
    gate = SentenceGate([AnswerLeakGuard()], ctx, TUTOR_CODEC)
    reply = (
        '<block type="feedback" tone="neutral">进价是 80 元，利润率 20%。所以标价是 120 元。'
        "你再算算售价？</block>"
    )
    events = []
    for event in parse_in_chunks(reply, 3):
        events.extend(gate.process(event))
    streamed = "".join(e.text for e in events if isinstance(e, BlockText))
    final = next(e.block for e in events if isinstance(e, BlockClosed))
    assert "120" not in streamed
    assert "120" not in final.markdown
    assert final.markdown.startswith("进价是 80 元，利润率 20%。")
    assert final.markdown.endswith("你再算算售价？")
    assert gate.hits and gate.hits[0].guard == "answer_leak"


def test_leak_guard_ignores_numbers_from_the_stem():
    ctx = GuardContext(protected=[ProtectedAnswer("step", ("96",))], public_text="进价 80 元")
    guard = AnswerLeakGuard()
    assert guard.check("进价是 80 元。", ctx).action == "allow"
    assert guard.check("售价是 $96$ 元。", ctx).action == "rewrite"
    assert guard.check("算式是 80×1.2=９６。", ctx).action == "rewrite"


def test_independent_codec_streams_without_tutor_protocol():
    from aigateway.harness.guards import GuardContext

    class NotesCodec:
        streamable_types = frozenset({"note"})

        def build(self, opened, body):
            if opened.block_type != "note":
                raise ValueError("unknown note type")
            return {"key": opened.block_id, "content": body}

        def with_text(self, block, text):
            return {**block, "content": text}

    codec = NotesCodec()
    parser = BlockStreamParser("notes", codec)
    gate = SentenceGate((), GuardContext(), codec)
    events = [
        out
        for raw in parser.feed('<block type="note">First. Second.</block>')
        for out in gate.process(raw)
    ]
    assert any(isinstance(e, BlockText) and e.text == "First." for e in events)
    assert events[-1].block == {"key": "notes-b1", "content": "First. Second."}
