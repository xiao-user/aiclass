import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'tutor_block.dart';

const explainCharsPerSecond = 10.0;

const explainVoiceCharsPerSecond = 5.0;

const explainBeatGap = Duration(milliseconds: 400);

const explainSpeeds = [0.75, 1.0, 1.25, 1.5];

@immutable
class Narration {
  const Narration({
    required this.beat,
    this.spoken = 0,
    this.done = false,
    this.tracking = false,
  });

  final int beat;

  final int spoken;

  final bool done;

  final bool tracking;

  Narration copyWith({int? spoken, bool? done, bool? tracking}) => Narration(
    beat: beat,
    spoken: spoken ?? this.spoken,
    done: done ?? this.done,
    tracking: tracking ?? this.tracking,
  );

  @override
  bool operator ==(Object other) =>
      other is Narration &&
      other.beat == beat &&
      other.spoken == spoken &&
      other.done == done &&
      other.tracking == tracking;

  @override
  int get hashCode => Object.hash(beat, spoken, done, tracking);
}

enum ExplainStatus { playing, paused, waiting, finished }

@immutable
class ExplainPlayback {
  const ExplainPlayback({
    this.beat = 0,
    this.position = 0,
    this.hold = Duration.zero,
    this.paused = false,
    this.speed = 1,
  });

  final int beat;

  final double position;

  final Duration hold;
  final bool paused;
  final double speed;

  int get chars => position.floor();

  ExplainPlayback copyWith({
    int? beat,
    double? position,
    Duration? hold,
    bool? paused,
    double? speed,
  }) => ExplainPlayback(
    beat: beat ?? this.beat,
    position: position ?? this.position,
    hold: hold ?? this.hold,
    paused: paused ?? this.paused,
    speed: speed ?? this.speed,
  );

  ExplainStatus status(List<BeatBlock> beats, {required bool complete}) {
    final ended = atEnd(beats) && hold >= explainBeatGap;
    if (ended && complete) return ExplainStatus.finished;
    if (paused) return ExplainStatus.paused;
    return ended || beats.isEmpty
        ? ExplainStatus.waiting
        : ExplainStatus.playing;
  }

  bool atEnd(List<BeatBlock> beats) =>
      beats.isNotEmpty &&
      beat >= beats.length - 1 &&
      position >= beats.last.say.runes.length;

  ExplainPlayback advance(
    Duration dt,
    List<BeatBlock> beats, {
    Narration? narration,
  }) {
    if (paused || beats.isEmpty || dt <= Duration.zero) return this;
    var beat = math.min(this.beat, beats.length - 1);
    var position = this.position;
    var hold = this.hold;
    var left = dt.inMicroseconds;
    final voiced = narration != null;
    final perSecond =
        (voiced ? explainVoiceCharsPerSecond : explainCharsPerSecond) * speed;
    while (true) {
      final length = beats[beat].say.runes.length;
      final heard = narration != null && narration.beat == beat
          ? narration
          : null;
      if (heard != null) {
        final floor = heard.done ? length : math.min(heard.spoken, length);
        if (floor > position) position = floor.toDouble();
      }
      if (left <= 0) break;
      if (position < length) {
        if (voiced && narration.tracking) break;
        final need = ((length - position) / perSecond * 1e6).ceil();
        if (left < need) {
          position = ((position + left * perSecond / 1e6) * 1e6).round() / 1e6;
          left = 0;
        } else {
          position = length.toDouble();
          left -= need;
        }
      } else if (voiced && !(heard?.done ?? false)) {
        break;
      } else if (beat + 1 >= beats.length) {
        hold = Duration(
          microseconds: math.min(
            explainBeatGap.inMicroseconds,
            hold.inMicroseconds + left,
          ),
        );
        left = 0;
      } else {
        final remaining = (explainBeatGap - hold).inMicroseconds;
        if (left < remaining) {
          hold += Duration(microseconds: left);
          left = 0;
        } else {
          left -= remaining;
          beat++;
          position = 0;
          hold = Duration.zero;
        }
      }
    }
    return ExplainPlayback(
      beat: beat,
      position: position,
      hold: hold,
      paused: paused,
      speed: speed,
    );
  }

  ExplainPlayback togglePaused() => copyWith(paused: !paused);

  ExplainPlayback nextSpeed() {
    final index = explainSpeeds.indexOf(speed);
    return copyWith(speed: explainSpeeds[(index + 1) % explainSpeeds.length]);
  }

  ExplainPlayback next(List<BeatBlock> beats) {
    if (beats.isEmpty) return this;
    if (beat + 1 < beats.length) {
      return copyWith(beat: beat + 1, position: 0, hold: Duration.zero);
    }
    return copyWith(
      beat: beats.length - 1,
      position: beats.last.say.runes.length.toDouble(),
      hold: explainBeatGap,
    );
  }

  ExplainPlayback previousSection(List<BeatBlock> beats) {
    final starts = [
      for (var i = 0; i < beats.length; i++)
        if (beats[i].acts.any((act) => act.act == BoardActKind.card)) i,
    ];
    final current = starts.lastWhere((s) => s <= beat, orElse: () => 0);
    return at(starts.lastWhere((s) => s < current, orElse: () => 0));
  }

  ExplainPlayback skipSection(List<BeatBlock> beats) {
    for (var i = beat + 1; i < beats.length; i++) {
      if (beats[i].acts.any((act) => act.act == BoardActKind.card)) {
        return at(i);
      }
    }
    if (beats.isEmpty) return this;
    return copyWith(
      beat: beats.length - 1,
      position: beats.last.say.runes.length.toDouble(),
      hold: explainBeatGap,
    );
  }

  ExplainPlayback previous() =>
      copyWith(beat: math.max(beat - 1, 0), position: 0, hold: Duration.zero);

  ExplainPlayback at(int beat) =>
      copyWith(beat: math.max(beat, 0), position: 0, hold: Duration.zero);

  ExplainPlayback restart() => ExplainPlayback(speed: speed);
}

String explainCaption(String say, int chars) {
  final runes = say.runes.toList();
  if (chars >= runes.length) return say;
  final shown = String.fromCharCodes(runes.take(math.max(chars, 0)));
  var open = -1;
  var display = false;
  for (var i = 0; i < shown.length; i++) {
    if (shown[i] != r'$' || (i > 0 && shown[i - 1] == r'\')) continue;
    final double = i + 1 < shown.length && shown[i + 1] == r'$';
    if (open < 0) {
      open = i;
      display = double;
      if (double) i++;
    } else if (display == double) {
      open = -1;
      if (double) i++;
    }
  }
  return open < 0 ? shown : shown.substring(0, open);
}
