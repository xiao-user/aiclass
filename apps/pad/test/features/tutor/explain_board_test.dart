import 'package:aiclass_pad/features/tutor/domain/explain_board.dart';
import 'package:aiclass_pad/features/tutor/domain/explain_playback.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_block.dart';
import 'package:flutter_test/flutter_test.dart';

BoardAct card(String id, {String kind = 'step', String? title, int at = 0}) =>
    BoardAct(
      act: BoardActKind.card,
      card: id,
      kind: kind,
      title: title,
      at: at,
    );

BoardAct write(
  String line,
  String content, {
  String kind = 'text',
  int at = 0,
}) => BoardAct(
  act: BoardActKind.write,
  line: line,
  content: content,
  kind: kind,
  at: at,
);

BoardAct mark(BoardActKind kind, String line, {int at = 0}) =>
    BoardAct(act: kind, line: line, at: at);

BeatBlock beat(String say, List<BoardAct> acts, {String id = 'b'}) =>
    BeatBlock(id: id, say: say, acts: acts);

void main() {
  group('书写位置沿用播放时间轴', () {
    test('同一时刻触发的多行顺序写出，highlight 不把笔移回旧行', () {
      final beats = [
        beat('先列式再求解。', [
          write('a', '2x=6'),
          write('b', 'x=3'),
          mark(BoardActKind.highlight, 'a', at: 3),
        ]),
      ];
      final first = ExplainBoard.writing(
        beats,
        const ExplainPlayback(position: 2),
      );
      expect(first.cursor, 'a');
      expect(first.progress['a'], inExclusiveRange(0, 1));
      expect(first.progress['b'], 0);
      final second = ExplainBoard.writing(
        beats,
        const ExplainPlayback(position: 6),
      );
      expect(second.cursor, 'b');
      expect(second.progress['a'], 1);
      expect(second.progress['b'], inExclusiveRange(0, 1));
      final paused = ExplainBoard.writing(
        beats,
        const ExplainPlayback(position: 6, paused: true, speed: 1.5),
      );
      expect(paused.cursor, second.cursor);
      expect(paused.progress, second.progress, reason: '暂停与倍速不改变同一播放位置的画面');
    });

    test('末字触发的写入在停顿期完成；重复和无效动作不重播', () {
      final beats = [
        beat('先写。', [write('old', '已写过')]),
        beat('再写。', [
          write('old', '不应覆盖'),
          const BoardAct(act: BoardActKind.write, line: 'invalid'),
          write('new', '新内容', at: 99),
        ]),
      ];
      final start = ExplainBoard.writing(
        beats,
        const ExplainPlayback(beat: 1, position: 3),
      );
      expect(start.progress.keys, ['new']);
      expect(start.progress['new'], 0);
      final end = ExplainBoard.writing(
        beats,
        const ExplainPlayback(beat: 1, position: 3, hold: explainBeatGap),
      );
      expect(end.progress['new'], 1);
      expect(ExplainBoard.writing([], const ExplainPlayback()).cursor, isNull);
    });
  });

  group('板上的东西', () {
    test('card 开一张空卡，种类和标题照写；不认识的种类当解题卡', () {
      final state = ExplainBoard.reduce(
        [
          beat('先看已知。', [
            card('c1', kind: 'given', title: '已知'),
            card('c2', kind: 'banana'),
            card('c3', kind: 'method'),
            card('c4', kind: 'result'),
          ]),
        ],
        beat: 0,
        chars: 99,
      );
      expect(state.cards.map((c) => c.id), ['c1', 'c2', 'c3', 'c4']);
      expect(state.cards.map((c) => c.kind), [
        BoardCardKind.given,
        BoardCardKind.step,
        BoardCardKind.method,
        BoardCardKind.result,
      ]);
      expect(state.cards[0].kind, BoardCardKind.given);
      expect(state.cards[0].title, '已知');
      expect(state.cards[1].kind, BoardCardKind.step);
      expect(state.cards[1].lines, isEmpty);
    });

    test('write 写在最后一张卡里，公式行和文字行分开', () {
      final state = ExplainBoard.reduce(
        [
          beat('列式。', [
            card('c1'),
            write('l1', '先把括号去掉'),
            write('l2', '2x+3=11', kind: 'formula'),
          ]),
        ],
        beat: 0,
        chars: 99,
      );
      final lines = state.cards.single.lines;
      expect(lines.map((l) => l.id), ['l1', 'l2']);
      expect(lines[0].kind, BoardLineKind.text);
      expect(lines[1].kind, BoardLineKind.formula);
      expect(lines[1].content, '2x+3=11');
    });

    test('新开一张卡之后，后面写的行进新卡', () {
      final state = ExplainBoard.reduce(
        [
          beat('一。', [card('c1'), write('l1', 'a')]),
          beat('二。', [card('c2'), write('l2', 'b')]),
        ],
        beat: 1,
        chars: 99,
      );
      expect(state.cards[0].lines.map((l) => l.id), ['l1']);
      expect(state.cards[1].lines.map((l) => l.id), ['l2']);
    });

    test('没有卡片就写：补一张解题卡', () {
      final state = ExplainBoard.reduce(
        [
          beat('直接写。', [write('l1', 'x=4')]),
        ],
        beat: 0,
        chars: 99,
      );
      expect(state.cards, hasLength(1));
      expect(state.cards.single.kind, BoardCardKind.step);
      expect(state.cards.single.lines.single.content, 'x=4');
    });

    test('卡片、行的编号重复：后来的忽略', () {
      final state = ExplainBoard.reduce(
        [
          beat('重复。', [
            card('c1', title: '第一张'),
            card('c1', title: '重复的'),
            write('l1', '原来的'),
            write('l1', '重复的'),
          ]),
        ],
        beat: 0,
        chars: 99,
      );
      expect(state.cards, hasLength(1));
      expect(state.cards.single.title, '第一张');
      expect(state.cards.single.lines.single.content, '原来的');
    });

    test('缺编号或内容的动作、不认识的动作：忽略', () {
      final state = ExplainBoard.reduce(
        [
          beat('乱写。', [
            const BoardAct(act: BoardActKind.card),
            const BoardAct(act: BoardActKind.write, line: 'l1'),
            const BoardAct(act: BoardActKind.write, content: 'x'),
            const BoardAct(line: 'l1'),
          ]),
        ],
        beat: 0,
        chars: 99,
      );
      expect(state.isEmpty, isTrue);
      expect(state.focus, isNull);
    });
  });

  group('网关发来的格式（ai-protocol.md 4.13）', () {
    test('beat：一句话加几个动作，动作的类型写在 do 里', () {
      final block = TutorBlock.fromJson({
        'type': 'beat',
        'id': 'b1',
        'say': '先看已知。',
        'acts': [
          {'do': 'card', 'at': 0, 'card': 'c1', 'kind': 'given', 'title': '已知'},
          {
            'do': 'write',
            'at': 2,
            'line': 'l1',
            'kind': 'formula',
            'content': '0.8x=96',
          },
          {'do': 'circle', 'at': 4, 'line': 'l1'},
        ],
      });
      expect(block, isA<BeatBlock>());
      final beat = block as BeatBlock;
      expect(beat.id, 'b1');
      expect(beat.say, '先看已知。');
      expect(beat.acts.map((a) => a.act), [
        BoardActKind.card,
        BoardActKind.write,
        BoardActKind.circle,
      ]);
      expect(beat.acts[0].title, '已知');
      expect(beat.acts[1].content, '0.8x=96');
      expect(beat.acts[1].at, 2);
      final board = ExplainBoard.reduce([beat], beat: 0, chars: 99);
      expect(board.line('l1')!.kind, BoardLineKind.formula);
      expect(board.line('l1')!.circled, isTrue);
    });

    test('不认识的动作（新版网关加的）当 unknown，板上忽略它，其余照常', () {
      final beat = TutorBlock.fromJson({
        'type': 'beat',
        'id': 'b1',
        'say': '话。',
        'acts': [
          {'do': 'sparkle', 'at': 1, 'line': 'l1'},
          {'do': 'card', 'card': 'c1'},
        ],
      }) as BeatBlock;
      expect(beat.acts.first.act, BoardActKind.unknown);
      final board = ExplainBoard.reduce([beat], beat: 0, chars: 99);
      expect(board.cards.map((c) => c.id), ['c1']);
      expect(board.focus, 'c1');
    });

    test('缺的字段有默认值：没有 acts 是空的，没有 at 是 0', () {
      final beat = TutorBlock.fromJson({
        'type': 'beat',
        'id': 'b',
        'say': '话。',
      }) as BeatBlock;
      expect(beat.acts, isEmpty);
      expect(BoardAct.fromJson({'do': 'highlight', 'line': 'l1'}).at, 0);
    });
  });

  test('BoardState.copyWith：没传的字段保持原样', () {
    const state = BoardState(highlighted: 'l1', spoken: {'l0'}, focus: 'l1');
    final copy = state.copyWith(cards: const []);
    expect(copy.highlighted, 'l1');
    expect(copy.spoken, {'l0'});
    expect(copy.focus, 'l1');
  });

  group('标注', () {
    final lines = beat('讲这一行。', [
      card('c1'),
      write('l1', 'a'),
      write('l2', 'b'),
    ]);

    test('highlight 同一时刻只亮一处，上一处退成“已讲过”', () {
      final state = ExplainBoard.reduce(
        [
          lines,
          beat('甲。', [mark(BoardActKind.highlight, 'l1')]),
          beat('乙。', [mark(BoardActKind.highlight, 'l2')]),
        ],
        beat: 2,
        chars: 99,
      );
      expect(state.highlighted, 'l2');
      expect(state.spoken, {'l1'});
    });

    test('亮过的行，后面开卡、写行、划线都不会把“已讲过”清掉', () {
      final state = ExplainBoard.reduce(
        [
          lines,
          beat('甲乙。', [
            mark(BoardActKind.highlight, 'l1'),
            mark(BoardActKind.highlight, 'l2'),
          ]),
          beat('再写。', [
            card('c2'),
            write('l3', 'c'),
            mark(BoardActKind.underline, 'l1'),
          ]),
        ],
        beat: 2,
        chars: 99,
      );
      expect(state.highlighted, 'l2');
      expect(state.spoken, {'l1'});
    });

    test('已讲过的行再被亮起，就不再算“已讲过”', () {
      final state = ExplainBoard.reduce(
        [
          lines,
          beat('甲。', [mark(BoardActKind.highlight, 'l1')]),
          beat('乙。', [mark(BoardActKind.highlight, 'l2')]),
          beat('回头。', [mark(BoardActKind.highlight, 'l1')]),
        ],
        beat: 3,
        chars: 99,
      );
      expect(state.highlighted, 'l1');
      expect(state.spoken, {'l2'});
    });

    test('同一行连续亮两次：不会把自己标成已讲过', () {
      final state = ExplainBoard.reduce(
        [
          lines,
          beat('甲。', [
            mark(BoardActKind.highlight, 'l1'),
            mark(BoardActKind.highlight, 'l1'),
          ]),
        ],
        beat: 1,
        chars: 99,
      );
      expect(state.highlighted, 'l1');
      expect(state.spoken, isEmpty);
    });

    test('underline 和 circle 留在行上，可以叠在一起，不影响亮着的行', () {
      final state = ExplainBoard.reduce(
        [
          lines,
          beat('标一标。', [
            mark(BoardActKind.highlight, 'l1'),
            mark(BoardActKind.underline, 'l2'),
            mark(BoardActKind.circle, 'l2'),
          ]),
        ],
        beat: 1,
        chars: 99,
      );
      expect(state.highlighted, 'l1');
      final l2 = state.line('l2')!;
      expect(l2.underlined, isTrue);
      expect(l2.circled, isTrue);
      expect(state.line('l1')!.underlined, isFalse);
    });

    test('指向不存在的行：忽略，不改亮着的行', () {
      final state = ExplainBoard.reduce(
        [
          lines,
          beat('甲。', [mark(BoardActKind.highlight, 'l1')]),
          beat('错了。', [
            mark(BoardActKind.highlight, 'nope'),
            mark(BoardActKind.circle, 'nope'),
            const BoardAct(act: BoardActKind.underline),
          ]),
        ],
        beat: 2,
        chars: 99,
      );
      expect(state.highlighted, 'l1');
      expect(state.spoken, isEmpty);
      expect(state.focus, 'l1', reason: '没有真的动过任何一行，焦点还在上一次动过的地方');
    });

    test('focus 是最近被动过的东西：开卡、写行、标注都算', () {
      List<BeatBlock> blocks(List<BoardAct> acts) => [beat('话。', acts)];
      expect(
        ExplainBoard.reduce(blocks([card('c1')]), beat: 0, chars: 9).focus,
        'c1',
      );
      expect(
        ExplainBoard.reduce(
          blocks([card('c1'), write('l1', 'a')]),
          beat: 0,
          chars: 9,
        ).focus,
        'l1',
      );
      expect(
        ExplainBoard.reduce(
          blocks([
            card('c1'),
            write('l1', 'a'),
            write('l2', 'b'),
            mark(BoardActKind.circle, 'l1'),
          ]),
          beat: 0,
          chars: 9,
        ).focus,
        'l1',
      );
    });
  });

  group('走到哪里，板就是什么样', () {
    final beats = [
      beat('先看已知，再列式。', [
        card('c1', title: '已知'),
        write('l1', '进价 80 元', at: 2),
        write('l2', '八折', at: 5),
      ]),
      beat('所以售价是 96 元。', [
        write('l3', '96', kind: 'formula', at: 4),
        mark(BoardActKind.highlight, 'l3', at: 6),
      ]),
    ];

    test('这一拍里，字数没到的动作还没发生', () {
      List<String> ids(int chars) => ExplainBoard.reduce(
        beats,
        beat: 0,
        chars: chars,
      ).cards.expand((c) => c.lines).map((l) => l.id).toList();
      expect(ids(0), isEmpty);
      expect(ids(1), isEmpty);
      expect(ids(2), ['l1']);
      expect(ids(4), ['l1']);
      expect(ids(5), ['l1', 'l2']);
    });

    test('前面的拍整拍都已做完', () {
      final state = ExplainBoard.reduce(beats, beat: 1);
      expect(state.cards.single.lines.map((l) => l.id), ['l1', 'l2']);
      expect(state.highlighted, isNull);
    });

    test('拍序号超出范围：整块板', () {
      final state = ExplainBoard.reduce(beats, beat: 99);
      expect(state.cards.single.lines.map((l) => l.id), ['l1', 'l2', 'l3']);
      expect(state.highlighted, 'l3');
    });

    test('没有拍：空板', () {
      expect(ExplainBoard.reduce(const [], beat: 0).isEmpty, isTrue);
    });

    test('同一个位置算两次结果一样（上一拍、重看都靠重算）', () {
      final a = ExplainBoard.reduce(beats, beat: 1, chars: 7);
      final b = ExplainBoard.reduce(beats, beat: 1, chars: 7);
      expect(b.highlighted, a.highlighted);
      expect(b.cards.single.lines.length, a.cards.single.lines.length);
      expect(ExplainBoard.reduce(beats, beat: 0).isEmpty, isFalse);
    });
  });

  group('触发的字数', () {
    test('超出话的长度的限制在话的末尾，负数当 0', () {
      final timeline = ExplainBoard.timeline(
        beat('一二三四五', [write('l1', 'a', at: -3), write('l2', 'b', at: 99)]),
      );
      expect(timeline.map((t) => t.at), [0, 5]);
    });

    test('靠后的动作不会早于靠前的：划线写在“写这一行”前面也不会划空', () {
      final block = beat('一二三四五六七八', [
        card('c1'),
        write('l1', 'a', at: 6),
        mark(BoardActKind.highlight, 'l1', at: 2),
      ]);
      expect(ExplainBoard.timeline(block).map((t) => t.at), [0, 6, 6]);
      final early = ExplainBoard.reduce([block], beat: 0, chars: 3);
      expect(early.line('l1'), isNull);
      final late = ExplainBoard.reduce([block], beat: 0, chars: 6);
      expect(late.highlighted, 'l1');
    });

    test('字数按 Unicode 码点算，不是 UTF-16 长度', () {
      // 😀 一个码点、两个 UTF-16 单元：话一共 3 个码点
      final block = beat('😀你好', [write('l1', 'a', at: 99)]);
      expect(ExplainBoard.timeline(block).single.at, 3);
    });

    test('fired：说到第几个字，触发了几个动作', () {
      final block = beat('一二三四五六七八', [
        card('c1'),
        write('l1', 'a', at: 2),
        write('l2', 'b', at: 6),
      ]);
      expect(ExplainBoard.fired(block, 0), 1);
      expect(ExplainBoard.fired(block, 1), 1);
      expect(ExplainBoard.fired(block, 2), 2);
      expect(ExplainBoard.fired(block, 5), 2);
      expect(ExplainBoard.fired(block, 8), 3);
    });
  });

  group('题目上的标注（mark，explain.md「题目协同标注」）', () {
    BoardAct quote(String text, {int at = 0, String? option}) => BoardAct(
      act: BoardActKind.mark,
      quote: text,
      option: option,
      at: at,
    );
    final beats = [
      BeatBlock(
        id: 'b1',
        say: '进价是 80 元，按八折卖。',
        acts: [
          quote('进价为 80 元'),
          quote('按标价的八折出售', at: 8),
          quote('进价为 80 元', at: 9), // 同一处标两次只算一处
        ],
      ),
      BeatBlock(
        id: 'b2',
        say: '先设标价。',
        acts: [card('c1', title: '设未知数'), write('l1', r'设标价是 $x$ 元', at: 2)],
      ),
      BeatBlock(
        id: 'b3',
        say: '看选项 B。',
        acts: [quote(r'$\frac{1}{2}$', option: 'b', at: 3)],
      ),
    ];

    test('只亮这一拍里字数已到的，按出现的先后', () {
      expect(ExplainBoard.problemMarks(beats, beat: 0, chars: 0), [
        const ProblemMark('进价为 80 元'),
      ]);
      expect(ExplainBoard.problemMarks(beats, beat: 0, chars: 20), [
        const ProblemMark('进价为 80 元'),
        const ProblemMark('按标价的八折出售'),
      ]);
    });

    test('讲完一句就没有了：下一拍不带上一拍的标注', () {
      expect(ExplainBoard.problemMarks(beats, beat: 1, chars: 5), isEmpty);
    });

    test('选项里的标注带着选项', () {
      expect(ExplainBoard.problemMarks(beats, beat: 2, chars: 2), isEmpty);
      expect(ExplainBoard.problemMarks(beats, beat: 2, chars: 3), [
        const ProblemMark(r'$\frac{1}{2}$', option: 'b'),
      ]);
    });

    test('拍号越界：没有标注', () {
      expect(ExplainBoard.problemMarks(beats, beat: 9, chars: 0), isEmpty);
      expect(ExplainBoard.problemMarks(beats, beat: -1, chars: 0), isEmpty);
    });

    test('标注不在板上：板只看卡片和行', () {
      final board = ExplainBoard.reduce(beats, beat: 2, chars: 99);
      expect(board.cards.single.lines.single.id, 'l1');
      expect(board.focus, 'l1');
    });
  });

  group('点步骤跳转', () {
    final beats = [
      const BeatBlock(id: 'b1', say: '先看题。'),
      BeatBlock(
        id: 'b2',
        say: '列方程。',
        acts: [card('c1'), write('l1', '0.8x=96')],
      ),
      BeatBlock(id: 'b3', say: '解出来。', acts: [write('l2', 'x=120')]),
    ];

    test('开这张卡的那一拍、写这一行的那一拍', () {
      expect(ExplainBoard.beatOfCard(beats, 'c1'), 1);
      expect(ExplainBoard.beatOfLine(beats, 'l1'), 1);
      expect(ExplainBoard.beatOfLine(beats, 'l2'), 2);
    });

    test('找不到：-1', () {
      expect(ExplainBoard.beatOfCard(beats, 'c9'), -1);
      expect(ExplainBoard.beatOfLine(beats, 'l9'), -1);
    });
  });
}
