import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'tutor_block.dart';

/// 倍速 1× 时每秒显示多少个字（docs/product/features/explain.md「一拍」）。
const explainCharsPerSecond = 10.0;

/// 一拍说完以后停多久，再进下一拍。
const explainBeatGap = Duration(milliseconds: 400);

/// 学生可选的倍速，按钮依次轮换。
const explainSpeeds = [1.0, 1.25, 1.5];

enum ExplainStatus {
  playing,

  /// 学生暂停了。
  paused,

  /// 播到现在收到的最后一拍的末尾，后面的还在生成：显示“正在想下一步……”。
  waiting,

  /// 整块板播完了。
  finished,
}

/// 板书讲解的播放状态：播到第几拍、这一拍说到第几个字。纯逻辑，页面用 `Ticker` 推进，测试里直接 `advance`。
///
/// 动作在说到它的 `at` 个字时触发（见 `ExplainBoard.timeline`），所以这里只管“第几拍、第几个字”：
/// 上一拍、下一拍、重看都是换一个位置，板由 `ExplainBoard.reduce` 按位置重算。
@immutable
class ExplainPlayback {
  const ExplainPlayback({
    this.beat = 0,
    this.position = 0,
    this.hold = Duration.zero,
    this.paused = false,
    this.speed = 1,
  });

  /// 第几拍（从 0 开始）。
  final int beat;

  /// 这一拍已经说了多少个字。带小数：不满一个字的时间攒着，帧率再低也不丢。
  final double position;

  /// 这一拍说完以后已经停了多久。
  final Duration hold;
  final bool paused;
  final double speed;

  /// 字幕里已经显示的字数。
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
    // 最后一拍说完还要停一小会儿（和拍与拍之间一样，让最后一句读完），之后才算“等”或“播完”
    final ended = atEnd(beats) && hold >= explainBeatGap;
    // 播完了就是播完了，暂停键没有可继续的东西
    if (ended && complete) return ExplainStatus.finished;
    if (paused) return ExplainStatus.paused;
    return ended || beats.isEmpty
        ? ExplainStatus.waiting
        : ExplainStatus.playing;
  }

  /// 收到的最后一拍已经说完了。
  bool atEnd(List<BeatBlock> beats) =>
      beats.isNotEmpty &&
      beat >= beats.length - 1 &&
      position >= beats.last.say.runes.length;

  /// 往前走 [dt]。暂停时不动；说完最后一拍就停在那里（等生成，或者播完了）。
  /// 一次可以走很多（测试里 `pump` 一大段，或者切走 App 回来），拍与拍之间的停顿照算。
  ExplainPlayback advance(Duration dt, List<BeatBlock> beats) {
    if (paused || beats.isEmpty || dt <= Duration.zero) return this;
    var beat = math.min(this.beat, beats.length - 1);
    var position = this.position;
    var hold = this.hold;
    var left = dt.inMicroseconds;
    final perSecond = explainCharsPerSecond * speed;
    while (left > 0) {
      final length = beats[beat].say.runes.length;
      if (position < length) {
        final need = ((length - position) / perSecond * 1e6).ceil();
        if (left < need) {
          // 取整到百万分之一个字：一百个 10 毫秒加起来不会因为浮点误差少一个字
          position = ((position + left * perSecond / 1e6) * 1e6).round() / 1e6;
          left = 0;
        } else {
          position = length.toDouble();
          left -= need;
        }
      } else if (beat + 1 >= beats.length) {
        // 没有下一拍：停在这拍末尾，停顿记满为止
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

  /// 倍速在 [explainSpeeds] 里轮换。
  ExplainPlayback nextSpeed() {
    final index = explainSpeeds.indexOf(speed);
    return copyWith(speed: explainSpeeds[(index + 1) % explainSpeeds.length]);
  }

  /// 下一拍的开头。已经是最后一拍：跳到它的末尾。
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

  /// 跳过当前分析段：前进到下一张板书卡；尚未收到下一段时到已收到内容的末尾。
  /// 不请求模型、不推测未收到的动作；流继续到达后仍按现有等待语义播放。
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

  /// 上一拍的开头。已经是第一拍：回到它的开头。
  ExplainPlayback previous() =>
      copyWith(beat: math.max(beat - 1, 0), position: 0, hold: Duration.zero);

  /// 从某一拍的开头继续（退出再进来）。
  ExplainPlayback at(int beat) =>
      copyWith(beat: math.max(beat, 0), position: 0, hold: Duration.zero);

  /// 从头再看一遍，沿用倍速，不暂停。
  ExplainPlayback restart() => ExplainPlayback(speed: speed);
}

/// 说到第 [chars] 个字时字幕显示什么。字数按 Unicode 码点；
/// 停在一个还没写完的 `$…$` 公式里时，把这个公式整个先藏起来（半截的 LaTeX 渲染出来是乱的）。
String explainCaption(String say, int chars) {
  final runes = say.runes.toList();
  if (chars >= runes.length) return say;
  final shown = String.fromCharCodes(runes.take(math.max(chars, 0)));
  var open = -1; // 还没关上的公式从哪里开始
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
