import 'package:aiclass_pad/features/tutor/domain/explain_playback.dart';
import 'package:aiclass_pad/features/tutor/presentation/explain_narrator.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_speech.dart';

const _say = r'先算 $80\times0.8$，就是售价。';

void main() {
  late FakeSpeechEngine engine;
  late List<Narration> heard;
  late int failures;
  late ExplainNarrator narrator;

  setUp(() {
    engine = FakeSpeechEngine();
    heard = [];
    failures = 0;
    narrator = ExplainNarrator(
      engine,
      onProgress: heard.add,
      onFailed: () => failures++,
    );
  });

  tearDown(() => narrator.dispose());

  test('念一拍：念的是换成读法的话；开口、念到哪（对回字数）、念完', () async {
    narrator.speak(2, _say, from: 0, speed: 1.25);
    expect(engine.spoken.single, (text: '先算 80乘0.8，就是售价。', rate: 1.25));
    expect(narrator.speaking, 2);

    engine.start();
    await pumpEventQueue();
    expect(heard.last, const Narration(beat: 2));

    const spoken = '先算 80乘0.8，就是售价。';
    engine.progress(spoken.indexOf('就'), spoken.indexOf('就') + 2);
    await pumpEventQueue();
    expect(heard.last.spoken, _say.indexOf('就') + 2);
    expect(heard.last.tracking, isTrue);
    expect(narrator.tracking, isTrue);

    engine.done();
    await pumpEventQueue();
    expect(heard.last.done, isTrue);
    expect(heard.last.spoken, _say.runes.length);
    expect(narrator.speaking, isNull);
    expect(failures, 0);
  });

  test('从中间接着念：只念后半句，报的进度加上前面的字，不往回退', () async {
    final from = _say.indexOf('就');
    narrator.speak(0, _say, from: from, speed: 1);
    expect(engine.lastText, '就是售价。');
    engine.progress(0, 2);
    await pumpEventQueue();
    expect(heard.last.spoken, from + 2);
    // 引擎报了一个更靠前的（换行重报之类）：不往回退
    engine.progress(0, 1);
    await pumpEventQueue();
    expect(heard.last.spoken, from + 2);
  });

  test('停下：掐掉这一段，引擎停，之后的回调不收', () async {
    narrator.speak(0, _say, from: 0, speed: 1);
    narrator.stop();
    expect(engine.stops, 1);
    expect(narrator.speaking, isNull);
    engine.done(); // 已经停了：引擎这一段的回调不再到
    await pumpEventQueue();
    expect(heard, isEmpty);
    // 没在念的时候再停：不打扰引擎
    narrator.stop();
    expect(engine.stops, 1);
  });

  test('换下一拍：上一段直接被新的顶掉', () async {
    narrator.speak(0, '第一句。', from: 0, speed: 1);
    narrator.speak(1, '第二句。', from: 0, speed: 1);
    expect(engine.spoken.map((s) => s.text), ['第一句。', '第二句。']);
    expect(narrator.speaking, 1);
  });

  test('念的那半句是空的（只剩标点）：直接算念完', () async {
    narrator.speak(3, '好。', from: 2, speed: 1);
    expect(engine.spoken, isEmpty);
    expect(heard.single, const Narration(beat: 3, spoken: 2, done: true));
  });

  test('引擎出错：报念不了，不再算正在念', () async {
    narrator.speak(0, _say, from: 0, speed: 1);
    engine.fail();
    await pumpEventQueue();
    expect(failures, 1);
    expect(narrator.speaking, isNull);
    expect(narrator.narration, isNull);
  });

  testWidgets('叫念以后迟迟不开口：过了时限报念不了', (tester) async {
    narrator.speak(0, _say, from: 0, speed: 1);
    await tester.pump(ExplainNarrator.startLimit - const Duration(milliseconds: 1));
    expect(failures, 0);
    await tester.pump(const Duration(milliseconds: 2));
    expect(failures, 1);
    expect(engine.stops, 1);
  });

  testWidgets('念到一半没了回音：过了时限报念不了；有进度就重新计时', (tester) async {
    narrator.speak(0, _say, from: 0, speed: 1);
    engine.start();
    await tester.pump();
    final limit = ExplainNarrator.silenceLimit('先算 80乘0.8，就是售价。', 1);
    await tester.pump(limit - const Duration(seconds: 1));
    engine.progress(0, 2);
    await tester.pump(limit - const Duration(seconds: 1));
    expect(failures, 0);
    await tester.pump(const Duration(seconds: 2));
    expect(failures, 1);
  });
}
