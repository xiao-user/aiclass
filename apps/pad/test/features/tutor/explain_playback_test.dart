import 'package:aiclass_pad/features/tutor/domain/explain_playback.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_block.dart';
import 'package:flutter_test/flutter_test.dart';

BeatBlock beat(int length, {String id = 'b'}) =>
    BeatBlock(id: id, say: List.filled(length, '字').join());

Duration ms(int value) => Duration(milliseconds: value);

void main() {
  // 三拍：10 字、20 字、10 字。倍速 1× 时分别要 1 秒、2 秒、1 秒，拍间停 0.4 秒
  final beats = [beat(10), beat(20), beat(10)];

  test('跳段只使用已收到的分组，流尾等待后可接着播放', () {
    const sectioned = [
      BeatBlock(
        id: 'a',
        say: '第一段',
        acts: [BoardAct(act: BoardActKind.card, card: 'a', title: '段一')],
      ),
      BeatBlock(id: 'a2', say: '同一段的下一拍'),
      BeatBlock(
        id: 'b',
        say: '第二段',
        acts: [BoardAct(act: BoardActKind.card, card: 'b', title: '段二')],
      ),
    ];
    final next = const ExplainPlayback().skipSection(sectioned);
    expect(next.beat, 2);
    expect(next.position, 0);
    final tail = next.skipSection(sectioned);
    expect(tail.status(sectioned, complete: false), ExplainStatus.waiting);
    expect(tail.status(sectioned, complete: true), ExplainStatus.finished);
    final extended = [...sectioned, const BeatBlock(id: 'c', say: '新到的一拍')];
    expect(tail.advance(ms(100), extended).beat, 3);
  });

  group('推进', () {
    test('每秒 10 个字', () {
      final p = const ExplainPlayback().advance(ms(500), beats);
      expect(p.beat, 0);
      expect(p.chars, 5);
    });

    test('帧很碎也不丢字：100 个 10 毫秒加起来正好 10 个字', () {
      var p = const ExplainPlayback();
      for (var i = 0; i < 100; i++) {
        p = p.advance(ms(10), beats);
      }
      expect(p.chars, 10);
    });

    test('倍速按比例', () {
      final p = const ExplainPlayback(speed: 1.5).advance(ms(1000), beats);
      expect(p.chars, 10); // 15 个字，但这一拍只有 10 个
      final q = const ExplainPlayback(speed: 1.5).advance(ms(400), beats);
      expect(q.chars, 6);
      final r = const ExplainPlayback(speed: 1.25).advance(ms(800), beats);
      expect(r.chars, 10);
    });

    test('说完先停 0.4 秒，再进下一拍', () {
      final done = const ExplainPlayback().advance(ms(1000), beats);
      expect(done.beat, 0);
      expect(done.chars, 10);
      final gap = const ExplainPlayback().advance(ms(1300), beats);
      expect(gap.beat, 0);
      final next = const ExplainPlayback().advance(ms(1400), beats);
      expect(next.beat, 1);
      expect(next.chars, 0);
    });

    test('停顿跨了两次推进：进下一拍时清零，下一拍照样完整地说、完整地停', () {
      final inGap = const ExplainPlayback().advance(ms(1300), beats);
      expect(inGap.beat, 0);
      expect(inGap.hold, ms(300));
      final next = inGap.advance(ms(100), beats);
      expect(next.beat, 1);
      expect(next.hold, Duration.zero);

      // 一路走到最后一拍：它说完以后同样要停满 0.4 秒才算等 / 播完
      final last = const ExplainPlayback()
          .advance(ms(3700), beats) // 第二拍说完，停了 0.3 秒
          .advance(ms(100), beats); // 进第三拍
      expect(last.beat, 2);
      final shown = last.advance(ms(1000), beats);
      expect(shown.atEnd(beats), isTrue);
      expect(
        shown.advance(ms(100), beats).status(beats, complete: true),
        ExplainStatus.playing,
      );
      expect(
        shown.advance(ms(400), beats).status(beats, complete: true),
        ExplainStatus.finished,
      );
    });

    test('一次走很多：停顿照算，多出来的时间带到下一拍', () {
      final p = const ExplainPlayback().advance(ms(1900), beats);
      expect(p.beat, 1);
      expect(p.chars, 5);
      // 1 + 0.4 + 2 + 0.4 + 1 = 4.8 秒走完
      final end = const ExplainPlayback().advance(ms(4800), beats);
      expect(end.beat, 2);
      expect(end.chars, 10);
      expect(end.atEnd(beats), isTrue);
      expect(
        const ExplainPlayback().advance(ms(4700), beats).atEnd(beats),
        isFalse,
      );
    });

    test('暂停时不动，继续后接着走', () {
      final paused = const ExplainPlayback(paused: true)
          .advance(ms(5000), beats);
      expect(paused.beat, 0);
      expect(paused.chars, 0);
      final resumed = paused.togglePaused().advance(ms(300), beats);
      expect(resumed.chars, 3);
    });

    test('没有拍、零时长：原样', () {
      const p = ExplainPlayback();
      expect(p.advance(ms(100), const []), same(p));
      expect(p.advance(Duration.zero, beats), same(p));
    });

    test('拍序号超过现有的拍数（重新生成了更短的板）：落在最后一拍', () {
      final p = const ExplainPlayback(beat: 9).advance(ms(100), beats);
      expect(p.beat, 2);
    });
  });

  group('状态', () {
    test('一拍都没有：等', () {
      expect(
        const ExplainPlayback().status(const [], complete: false),
        ExplainStatus.waiting,
      );
    });

    test('在播', () {
      expect(
        const ExplainPlayback()
            .advance(ms(100), beats)
            .status(beats, complete: false),
        ExplainStatus.playing,
      );
    });

    test('播到收到的最后一拍的末尾：生成没完是等，生成完了是播完', () {
      final end = const ExplainPlayback().advance(ms(9000), beats);
      expect(end.status(beats, complete: false), ExplainStatus.waiting);
      expect(end.status(beats, complete: true), ExplainStatus.finished);
    });

    test('最后一拍的字显示完了，还要停 0.4 秒让它读完，才算等 / 播完', () {
      // 1 + 0.4 + 2 + 0.4 + 1 = 4.8 秒，最后一拍的字显示完
      final shown = const ExplainPlayback().advance(ms(4800), beats);
      expect(shown.atEnd(beats), isTrue);
      expect(shown.status(beats, complete: true), ExplainStatus.playing);
      expect(shown.status(beats, complete: false), ExplainStatus.playing);
      final dwelling = shown.advance(ms(300), beats);
      expect(dwelling.status(beats, complete: true), ExplainStatus.playing);
      final settled = shown.advance(ms(400), beats);
      expect(settled.status(beats, complete: true), ExplainStatus.finished);
      expect(settled.status(beats, complete: false), ExplainStatus.waiting);
    });

    test('等的时候来了新拍，不用再等 0.4 秒就接着播', () {
      final waiting = const ExplainPlayback().advance(ms(9000), beats);
      final more = [...beats, beat(10)];
      expect(waiting.status(more, complete: false), ExplainStatus.playing);
      final next = waiting.advance(ms(16), more);
      expect(next.beat, 3);
      expect(next.chars, 0);
    });

    test('暂停：没播完是暂停，播完了还是播完', () {
      const paused = ExplainPlayback(paused: true);
      expect(paused.status(beats, complete: true), ExplainStatus.paused);
      final end = const ExplainPlayback()
          .advance(ms(9000), beats)
          .togglePaused();
      expect(end.status(beats, complete: true), ExplainStatus.finished);
      expect(end.status(beats, complete: false), ExplainStatus.paused);
    });
  });

  group('控制', () {
    test('下一拍：到下一拍的开头；最后一拍：跳到它的末尾', () {
      final p = const ExplainPlayback().advance(ms(300), beats).next(beats);
      expect(p.beat, 1);
      expect(p.chars, 0);
      final last = const ExplainPlayback(beat: 2).next(beats);
      expect(last.beat, 2);
      expect(last.atEnd(beats), isTrue);
      // 跳到末尾就是说完了，不再多停 0.4 秒
      expect(last.status(beats, complete: true), ExplainStatus.finished);
      expect(last.status(beats, complete: false), ExplainStatus.waiting);
    });

    test('上一拍：回到上一拍的开头；第一拍：回到它的开头', () {
      final p = const ExplainPlayback(beat: 2, position: 6).previous();
      expect(p.beat, 1);
      expect(p.chars, 0);
      final first = const ExplainPlayback(position: 6).previous();
      expect(first.beat, 0);
      expect(first.chars, 0);
    });

    test('上一拍、下一拍不改变暂停和倍速', () {
      const p = ExplainPlayback(beat: 1, paused: true, speed: 1.5);
      expect(p.next(beats).paused, isTrue);
      expect(p.next(beats).speed, 1.5);
      expect(p.previous().paused, isTrue);
    });

    test('倍速轮换：1 → 1.25 → 1.5 → 0.75 → 1（语音太快可以放慢）', () {
      var p = const ExplainPlayback();
      final seen = <double>[];
      for (var i = 0; i < 4; i++) {
        p = p.nextSpeed();
        seen.add(p.speed);
      }
      expect(seen, [1.25, 1.5, 0.75, 1.0]);
    });

    test('重看：回到开头，不暂停，倍速不变', () {
      final p = const ExplainPlayback(
        beat: 2,
        position: 5,
        paused: true,
        speed: 1.5,
      ).restart();
      expect(p.beat, 0);
      expect(p.chars, 0);
      expect(p.paused, isFalse);
      expect(p.speed, 1.5);
    });

    test('从某一拍的开头继续', () {
      final p = const ExplainPlayback(speed: 1.25).at(2);
      expect(p.beat, 2);
      expect(p.chars, 0);
      expect(p.speed, 1.25);
      expect(const ExplainPlayback().at(-3).beat, 0);
    });
  });

  group('字幕', () {
    test('按字数截，超过就是整句', () {
      expect(explainCaption('先把括号去掉。', 0), '');
      expect(explainCaption('先把括号去掉。', 3), '先把括');
      expect(explainCaption('先把括号去掉。', 7), '先把括号去掉。');
      expect(explainCaption('先把括号去掉。', 99), '先把括号去掉。');
      expect(explainCaption('先把括号去掉。', -2), '');
    });

    test('字数按 Unicode 码点：不会把一个字符切成两半', () {
      expect(explainCaption('😀你好', 1), '😀');
      expect(explainCaption('😀你好', 2), '😀你');
    });

    test('停在没写完的公式里：整个公式先藏起来', () {
      const say = r'这里 $2x+3=11$ 成立';
      expect(explainCaption(say, 3), '这里 ');
      expect(explainCaption(say, 4), '这里 ');
      expect(explainCaption(say, 8), '这里 ');
      expect(explainCaption(say, 12), r'这里 $2x+3=11$');
      expect(explainCaption(say, 13), r'这里 $2x+3=11$ ');
    });

    test('两个公式：藏的是还没写完的那一个', () {
      const say = r'$a$ 加 $b$ 等于 $c$';
      expect(explainCaption(say, 5), r'$a$ 加');
      expect(explainCaption(say, 7), r'$a$ 加 ');
      expect(explainCaption(say, 9), r'$a$ 加 $b$');
    });

    test('独占一行的 \$\$ 公式也一样', () {
      const say = r'得到 $$x^2=4$$ 了';
      expect(explainCaption(say, 6), '得到 ');
      expect(explainCaption(say, 12), r'得到 $$x^2=4$$');
      expect(explainCaption(say, 11), '得到 ', reason: r'收尾的 $$ 只出来了一个 $，公式还没写完');
    });

    test(r'\$ 是普通的美元符号，不开公式', () {
      expect(explainCaption(r'花了 \$5 元', 6), r'花了 \$5');
    });
  });

  group('语音当时钟（explain.md「语音讲解」）', () {
    // 一拍 10 个字
    final two = [beat(10, id: 'a'), beat(10)];

    test('报得出进度：字数等于念到的字，不按时间走；只进不退', () {
      const heard = Narration(beat: 0, spoken: 4, tracking: true);
      var p = const ExplainPlayback().advance(ms(100), two, narration: heard);
      expect(p.position, 4);
      // 时间过去很多，语音没报新的进度：字数不动
      p = p.advance(ms(3000), two, narration: heard);
      expect(p.position, 4);
      // 语音报得比画面少（暂停后从标点处重念）：画面不往回退
      p = p.advance(ms(100), two, narration: heard.copyWith(spoken: 2));
      expect(p.position, 4);
      p = p.advance(ms(100), two, narration: heard.copyWith(spoken: 7));
      expect(p.position, 7);
    });

    test('报不出进度：按每秒 5 个字估算，走到句末等语音念完，不开始拍间停顿', () {
      const heard = Narration(beat: 0);
      var p = const ExplainPlayback().advance(ms(1000), two, narration: heard);
      expect(p.position, closeTo(explainVoiceCharsPerSecond, 1e-6));
      p = p.advance(ms(5000), two, narration: heard);
      expect((p.beat, p.position, p.hold), (0, 10.0, Duration.zero));
      expect(p.status(two, complete: true), ExplainStatus.playing);
    });

    test('念完了才停 0.4 秒进下一拍；下一拍还没开口就停在开头', () {
      const tracking = Narration(beat: 0, spoken: 10, tracking: true);
      var p = const ExplainPlayback().advance(ms(100), two, narration: tracking);
      expect(p.position, 10);
      p = p.advance(ms(1000), two, narration: tracking);
      expect((p.beat, p.hold), (0, Duration.zero)); // 字幕走完了，语音还在念
      final done = tracking.copyWith(done: true);
      p = p.advance(ms(399), two, narration: done);
      expect((p.beat, p.hold), (0, ms(399)));
      p = p.advance(ms(500), two, narration: done);
      // 进了下一拍；语音说的还是上一拍，当作这一拍还没开口：报得出进度的引擎停在开头
      expect((p.beat, p.position), (1, 0.0));
    });

    test('语音先念完（比估算快）：直接跳到句末', () {
      final p = const ExplainPlayback(position: 3).advance(
        ms(50),
        two,
        narration: const Narration(beat: 0, spoken: 5, done: true),
      );
      expect(p.position, 10);
    });

    test('最后一拍念完也要停满 0.4 秒才算播完', () {
      final p = const ExplainPlayback(beat: 1).advance(
        ms(1000),
        two,
        narration: const Narration(beat: 1, done: true),
      );
      expect(p.status(two, complete: true), ExplainStatus.finished);
    });

    test('倍速同时作用在估算的语速上', () {
      final p = const ExplainPlayback(speed: 1.5).advance(
        ms(1000),
        two,
        narration: const Narration(beat: 0),
      );
      expect(p.position, closeTo(explainVoiceCharsPerSecond * 1.5, 1e-6));
    });

    test('暂停时语音的进度也不推字幕', () {
      final p = const ExplainPlayback(paused: true).advance(
        ms(100),
        two,
        narration: const Narration(beat: 0, spoken: 6, tracking: true),
      );
      expect(p.position, 0);
    });
  });

  group('上一步（按分组跳）', () {
    BeatBlock opens(String id) => BeatBlock(
      id: id,
      say: '一句话',
      acts: [BoardAct(act: BoardActKind.card, card: id)],
    );
    const plain = BeatBlock(id: 'p', say: '一句话');
    final sections = [plain, opens('c1'), plain, opens('c2'), plain, plain];

    test('在一组中间：回到上一组的开头', () {
      expect(const ExplainPlayback(beat: 4).previousSection(sections).beat, 1);
    });

    test('在一组的开头：回到上一组的开头', () {
      expect(const ExplainPlayback(beat: 3).previousSection(sections).beat, 1);
    });

    test('在第一组（或第一组之前）：回到最开头，从这句的开头讲', () {
      const p = ExplainPlayback(beat: 2, position: 2);
      expect((p.previousSection(sections).beat, p.previousSection(sections).position), (0, 0.0));
      expect(const ExplainPlayback().previousSection(sections).beat, 0);
    });
  });
}
