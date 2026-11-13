import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'explain_playback.dart';
import 'tutor_block.dart';

/// 板上一张卡片的种类（ai-protocol.md 4.13 的 `card.kind`）：已知、方法、解题、结论。
enum BoardCardKind { given, method, step, result }

enum BoardLineKind { text, formula }

/// 板上的一行：内容，加上有没有被划线、圈起来。
@immutable
class BoardLine {
  const BoardLine({
    required this.id,
    required this.kind,
    required this.content,
    this.underlined = false,
    this.circled = false,
  });

  final String id;
  final BoardLineKind kind;
  final String content;
  final bool underlined;
  final bool circled;

  BoardLine copyWith({bool? underlined, bool? circled}) => BoardLine(
    id: id,
    kind: kind,
    content: content,
    underlined: underlined ?? this.underlined,
    circled: circled ?? this.circled,
  );
}

@immutable
class BoardCard {
  const BoardCard({
    required this.id,
    required this.kind,
    this.title = '',
    this.lines = const [],
  });

  final String id;
  final BoardCardKind kind;
  final String title;
  final List<BoardLine> lines;

  BoardCard copyWith({List<BoardLine>? lines}) =>
      BoardCard(id: id, kind: kind, title: title, lines: lines ?? this.lines);
}

/// 某一时刻的板：有哪些卡片和行、哪一行正亮着、哪些行讲过了。
@immutable
class BoardState {
  const BoardState({
    this.cards = const [],
    this.highlighted,
    this.spoken = const {},
    this.focus,
  });

  static const empty = BoardState();

  final List<BoardCard> cards;

  /// 正在讲的行：同一时刻只亮一处。
  final String? highlighted;

  /// 亮过、又让给下一处的行：褪成浅一点的“已讲过”。
  final Set<String> spoken;

  /// 最近被动过的行（没有行时是最后一张卡片）：播放时板自动滚到这里。
  final String? focus;

  bool get isEmpty => cards.isEmpty;

  /// 动作只会往板上加东西，不会把亮着的行或焦点清掉：没传的保持原样。
  BoardState copyWith({
    List<BoardCard>? cards,
    String? highlighted,
    Set<String>? spoken,
    String? focus,
  }) => BoardState(
    cards: cards ?? this.cards,
    highlighted: highlighted ?? this.highlighted,
    spoken: spoken ?? this.spoken,
    focus: focus ?? this.focus,
  );

  BoardLine? line(String id) {
    for (final card in cards) {
      for (final line in card.lines) {
        if (line.id == id) return line;
      }
    }
    return null;
  }
}

/// 题目上的一处标注（`mark`，explain.md「题目协同标注」）：题目里的一段原文，和它在哪个选项里
/// （null 是题干）。原文由网关核对过：在那里只出现一次，是题目里的原样写法。
@immutable
class ProblemMark {
  const ProblemMark(this.quote, {this.option});

  final String quote;
  final String? option;

  @override
  bool operator ==(Object other) =>
      other is ProblemMark && other.quote == quote && other.option == option;

  @override
  int get hashCode => Object.hash(quote, option);

  @override
  String toString() => 'ProblemMark($quote, option: $option)';
}

/// 一个动作，加上它真正触发的字数（见 [ExplainBoard.timeline]）。
@immutable
class TimedAct {
  const TimedAct(this.act, this.at);

  final BoardAct act;
  final int at;
}

/// 板书的状态机：播放走到哪里，板就是什么样（ai-protocol.md 4.13）。纯函数，便于测试。
///
/// 板不存状态：每次都从头把走过的动作做一遍。一块板最多 24 拍、每拍 4 个动作，
/// 上一拍、重看、拖到某一拍都不用另外记什么。
abstract final class ExplainBoard {
  /// 同一触发点的多行顺序写出，在下一次写入或本拍停顿结束前完成。
  /// 只改变呈现进度，不移动协议中的动作、不改账本与学情。
  static ({Map<String, double> progress, String? cursor}) writing(
    List<BeatBlock> beats,
    ExplainPlayback playback,
  ) {
    if (beats.isEmpty) return (progress: const {}, cursor: null);
    final index = playback.beat.clamp(0, beats.length - 1);
    final previous = reduce(beats, beat: index - 1);
    final seen = {
      for (final card in previous.cards)
        for (final line in card.lines) line.id,
    };
    final writes = timeline(beats[index]).where((timed) {
      final act = timed.act;
      return act.act == BoardActKind.write &&
          act.line != null &&
          act.content != null &&
          seen.add(act.line!);
    }).toList();
    final tail = explainBeatGap.inMicroseconds / 1e6 * explainCharsPerSecond;
    final end = beats[index].say.runes.length + tail;
    final clock =
        playback.position +
        playback.hold.inMicroseconds / 1e6 * explainCharsPerSecond;
    final progress = <String, double>{};
    String? cursor;
    for (var first = 0; first < writes.length;) {
      var next = first + 1;
      while (next < writes.length && writes[next].at == writes[first].at) {
        next++;
      }
      final start = writes[first].at.toDouble();
      final until = next < writes.length ? writes[next].at.toDouble() : end;
      final slot = (until - start) / (next - first);
      for (var i = first; i < next; i++) {
        final id = writes[i].act.line!;
        final from = start + (i - first) * slot;
        progress[id] = ((clock - from) / slot).clamp(0.0, 1.0);
        if (clock >= from) cursor = id;
      }
      first = next;
    }
    return (progress: progress, cursor: cursor);
  }

  /// 播到第 [beat] 拍、说到第 [chars] 个字时的板：[beat] 之前的拍做完，这一拍里触发字数已到的动作做完。
  /// [beat] 超出范围就是整块板。
  static BoardState reduce(
    List<BeatBlock> beats, {
    required int beat,
    int chars = 0,
  }) {
    var state = BoardState.empty;
    for (var i = 0; i < beats.length && i <= beat; i++) {
      final timeline = ExplainBoard.timeline(beats[i]);
      for (final timed in timeline) {
        if (i == beat && timed.at > chars) break;
        state = _apply(state, timed.act);
      }
    }
    return state;
  }

  /// 一拍里的动作，按触发的字数排好。字数限制在话的长度内；列表里靠后的动作不会早于靠前的：
  /// 模型把“划线”写在“写这一行”前面时，也不会划到还没写的行上。
  static List<TimedAct> timeline(BeatBlock beat) {
    final length = beat.say.runes.length;
    var floor = 0;
    final out = <TimedAct>[];
    for (final act in beat.acts) {
      floor = math.max(floor, math.min(math.max(act.at, 0), length));
      out.add(TimedAct(act, floor));
    }
    return out;
  }

  /// 播到第 [beat] 拍、说到第 [chars] 个字时题目上亮着的标注：只有这一拍里、字数已到的 `mark`
  /// （讲完一句就淡出，下一句还讲它要再标一次）。同一处标了两次只算一处，按出现的先后排。
  static List<ProblemMark> problemMarks(
    List<BeatBlock> beats, {
    required int beat,
    required int chars,
  }) {
    if (beat < 0 || beat >= beats.length) return const [];
    final out = <ProblemMark>[];
    for (final timed in timeline(beats[beat])) {
      if (timed.at > chars) break;
      final act = timed.act;
      final quote = act.quote;
      if (act.act != BoardActKind.mark || quote == null || quote.isEmpty) {
        continue;
      }
      final mark = ProblemMark(quote, option: act.option);
      if (!out.contains(mark)) out.add(mark);
    }
    return out;
  }

  /// 开这张卡的那一拍（「点步骤跳转」）；找不到时 -1。
  static int beatOfCard(List<BeatBlock> beats, String card) => beats.indexWhere(
    (beat) => beat.acts.any(
      (act) => act.act == BoardActKind.card && act.card == card,
    ),
  );

  /// 写这一行的那一拍；找不到时 -1。
  static int beatOfLine(List<BeatBlock> beats, String line) => beats.indexWhere(
    (beat) => beat.acts.any(
      (act) => act.act == BoardActKind.write && act.line == line,
    ),
  );

  /// 这一拍说到第 [chars] 个字时，已经触发了几个动作。页面靠它判断板要不要重画。
  static int fired(BeatBlock beat, int chars) {
    var count = 0;
    for (final timed in timeline(beat)) {
      if (timed.at > chars) break;
      count++;
    }
    return count;
  }

  static BoardState _apply(BoardState state, BoardAct act) {
    switch (act.act) {
      case BoardActKind.card:
        final id = act.card;
        if (id == null || state.cards.any((c) => c.id == id)) return state;
        return state.copyWith(
          cards: [
            ...state.cards,
            BoardCard(
              id: id,
              kind: _cardKind(act.kind),
              title: act.title ?? '',
            ),
          ],
          focus: id,
        );
      case BoardActKind.write:
        final id = act.line;
        final content = act.content;
        if (id == null || content == null || state.line(id) != null) {
          return state;
        }
        // 没有卡片就写：补一张解题卡，免得这一行没处放
        final cards = state.cards.isEmpty
            ? const [BoardCard(id: '_auto', kind: BoardCardKind.step)]
            : state.cards;
        final last = cards.last;
        return state.copyWith(
          cards: [
            ...cards.take(cards.length - 1),
            last.copyWith(
              lines: [
                ...last.lines,
                BoardLine(
                  id: id,
                  kind: act.kind == 'formula'
                      ? BoardLineKind.formula
                      : BoardLineKind.text,
                  content: content,
                ),
              ],
            ),
          ],
          focus: id,
        );
      case BoardActKind.highlight:
        final id = act.line;
        if (id == null || state.line(id) == null) return state;
        final previous = state.highlighted;
        return state.copyWith(
          highlighted: id,
          spoken: {
            ...state.spoken.where((s) => s != id),
            if (previous != null && previous != id) previous,
          },
          focus: id,
        );
      case BoardActKind.underline:
      case BoardActKind.circle:
        final id = act.line;
        if (id == null || state.line(id) == null) return state;
        final underline = act.act == BoardActKind.underline;
        return state.copyWith(
          cards: [
            for (final card in state.cards)
              card.copyWith(
                lines: [
                  for (final line in card.lines)
                    if (line.id == id)
                      line.copyWith(
                        underlined: underline ? true : null,
                        circled: underline ? null : true,
                      )
                    else
                      line,
                ],
              ),
          ],
          focus: id,
        );
      case BoardActKind.mark:
      // 题目上的标注不在板上（见 [problemMarks]）
      case BoardActKind.unknown:
        return state;
    }
  }

  static BoardCardKind _cardKind(String? kind) => switch (kind) {
    'given' => BoardCardKind.given,
    'method' => BoardCardKind.method,
    'result' => BoardCardKind.result,
    _ => BoardCardKind.step,
  };
}
