import 'package:aiclass_pad/features/capture/domain/capture_models.dart';
import 'package:aiclass_pad/features/capture/domain/quad_tracker.dart';
import 'package:flutter_test/flutter_test.dart';

/// 实时找边的结果怎么变成预览里画的框（capture.md「实时找边」）。
void main() {
  final start = DateTime(2026, 10, 1, 9);
  DateTime ms(int milliseconds) =>
      start.add(Duration(milliseconds: milliseconds));

  /// 平滑时坐标有浮点误差，按位置比较。
  Matcher isAt(Quad expected) => predicate<Quad?>(
    (actual) =>
        actual != null &&
        [
          for (var i = 0; i < 4; i++)
            (actual.corners[i] - expected.corners[i]).distance,
        ].every((d) => d < 1e-9),
    '在 ${expected.corners} 附近',
  );

  Quad paper(double dx, [double dy = 0]) => Quad(
    Offset(0.2 + dx, 0.1 + dy),
    Offset(0.8 + dx, 0.1 + dy),
    Offset(0.8 + dx, 0.9 + dy),
    Offset(0.2 + dx, 0.9 + dy),
  );

  test('只找到一次不画；连续两次找到差不多的位置才画', () {
    final tracker = QuadTracker();
    expect(tracker.update(paper(0), ms(0)), isNull);
    expect(tracker.update(paper(0.02), ms(200)), isAt(paper(0.02)));
    expect(tracker.current, isAt(paper(0.02)));
  });

  test('中间隔了一帧没找到，要重新连续找到两次', () {
    final tracker = QuadTracker();
    tracker.update(paper(0), ms(0));
    tracker.update(null, ms(200));
    expect(tracker.update(paper(0), ms(400)), isNull);
    expect(tracker.update(paper(0), ms(600)), isNotNull);
  });

  test('画着的时候：只抖了一点点就挪一半（稳）；真的在移动就直接跟上（不拖）', () {
    final tracker = QuadTracker();
    tracker
      ..update(paper(0), ms(0))
      ..update(paper(0), ms(100));
    // 手抖、找边误差（1%）：只挪一半
    final jitter = tracker.update(paper(0.01), ms(200))!;
    expect(jitter.topLeft.dx, closeTo(0.2 + 0.01 * 0.5, 1e-9));
    // 在移动平板（离现在画的位置 5%）：直接到新位置
    expect(tracker.update(paper(0.055), ms(300)), isAt(paper(0.055)));
    // 中间（2.25%，在 1.5% 和 3% 正中）：挪四分之三
    final between = tracker.update(paper(0.0775), ms(400))!;
    expect(between.topLeft.dx, closeTo(0.255 + 0.0225 * 0.75, 1e-9));
  });

  test('偶尔一帧找到别处：不跟过去；在新位置连续找到两次才跟', () {
    final tracker = QuadTracker();
    tracker
      ..update(paper(0), ms(0))
      ..update(paper(0), ms(200));
    final far = paper(0.3, 0.05);
    expect(tracker.update(far, ms(400)), isAt(paper(0)));
    expect(tracker.update(paper(0), ms(600)), isAt(paper(0)));
    expect(tracker.update(far, ms(800)), isAt(paper(0)));
    expect(tracker.update(far, ms(1000)), isAt(far));
  });

  test('找不到时保留 0.5 秒，偶尔漏一帧不闪；超过就消失', () {
    final tracker = QuadTracker();
    tracker
      ..update(paper(0), ms(0))
      ..update(paper(0), ms(200));
    expect(tracker.update(null, ms(400)), isAt(paper(0)));
    expect(tracker.update(null, ms(700)), isAt(paper(0)));
    expect(tracker.update(null, ms(701)), isNull);
    // 消失以后重新找到，也要连续两次
    expect(tracker.update(paper(0), ms(1000)), isNull);
  });

  test('找到别处、但一直没确认：原来的位置照样按时消失', () {
    final tracker = QuadTracker();
    tracker
      ..update(paper(0), ms(0))
      ..update(paper(0), ms(200));
    expect(tracker.update(paper(0.3), ms(400)), isAt(paper(0)));
    expect(tracker.update(paper(-0.15), ms(800)), isNull);
  });

  test('reset 之后从头来', () {
    final tracker = QuadTracker()
      ..update(paper(0), ms(0))
      ..update(paper(0), ms(200))
      ..reset();
    expect(tracker.current, isNull);
    expect(tracker.update(paper(0), ms(400)), isNull);
  });
}
