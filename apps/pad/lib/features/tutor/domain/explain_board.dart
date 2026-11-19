import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'explain_playback.dart';
import 'tutor_block.dart';

enum BoardCardKind { given, method, step, result }

enum BoardLineKind { text, formula }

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

  final String? highlighted;

  final Set<String> spoken;

  final String? focus;

  bool get isEmpty => cards.isEmpty;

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

@immutable
class TimedAct {
  const TimedAct(this.act, this.at);

  final BoardAct act;
  final int at;
}

abstract final class ExplainBoard {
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

  static int beatOfCard(List<BeatBlock> beats, String card) => beats.indexWhere(
    (beat) => beat.acts.any(
      (act) => act.act == BoardActKind.card && act.card == card,
    ),
  );

  static int beatOfLine(List<BeatBlock> beats, String line) => beats.indexWhere(
    (beat) => beat.acts.any(
      (act) => act.act == BoardActKind.write && act.line == line,
    ),
  );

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
