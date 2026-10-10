import 'dart:ui';

import 'package:aiclass_pad/features/capture/domain/capture_models.dart';
import 'package:aiclass_pad/features/capture/domain/steady_gate.dart';
import 'package:flutter_test/flutter_test.dart';

/// 什么时候算"拿稳了、该自动拍了"（capture.md「自动扫描」）。
void main() {
  final start = DateTime(2026, 10, 10, 9);
  DateTime ms(int milliseconds) =>
      start.add(Duration(milliseconds: milliseconds));

  LiveDocument paper({
    double dx = 0,
    double dy = 0,
    double left = 0.2,
    double right = 0.8,
    double top = 0.1,
    double bottom = 0.9,
  }) => LiveDocument(
    Quad(
      Offset(left + dx, top + dy),
      Offset(right + dx, top + dy),
      Offset(right + dx, bottom + dy),
      Offset(left + dx, bottom + dy),
    ),
    aspectRatio: 1.5,
  );

  /// 每 100 毫秒喂一次，直到 [until] 毫秒（含）；返回第一次触发的时刻，没触发为 null。
  int? run(SteadyGate gate, LiveDocument? Function(int t) at, int until) {
    for (var t = 0; t <= until; t += 100) {
      if (gate.update(at(t), ms(t))) return t;
    }
    return null;
  }

  /// 同 [run]，可以指定看得见的范围和起始时刻。
  int? run2(
    SteadyGate gate,
    LiveDocument? Function(int t) at,
    int until, {
    required Rect area,
    int from = 0,
  }) {
    for (var t = from; t <= from + until; t += 100) {
      if (gate.update(at(t), ms(t), area: area)) return t;
    }
    return null;
  }

  test('整张纸不动 0.9 秒才触发，之前不触发；只触发一次', () {
    final gate = SteadyGate();
    expect(run(gate, (_) => paper(), 800), isNull);
    expect(gate.update(paper(), ms(900)), isTrue);
    // 触发后纸还在原处：不再触发
    expect(run(gate, (t) => paper(), 3000), isNull);
    expect(gate.armed, isFalse);
  });

  test('只看屏幕上看得见的那一块：纸的角落在被裁掉的一条里，不算拍全，不触发', () {
    // 预览铺满屏幕，左右各裁掉约 9.5%
    const visible = Rect.fromLTRB(0.095, 0, 0.905, 1);
    final gate = SteadyGate();
    final cut = paper(left: 0.05, right: 0.7);
    var fired = false;
    for (var t = 0; t <= 3000; t += 100) {
      fired |= gate.update(cut, ms(t), area: visible);
    }
    expect(fired, isFalse, reason: '整帧里是全的，但左边的角学生看不见');
    // 同样的纸往里挪一点，进了看得见的范围：照常触发
    final inside = paper();
    expect(
      run2(gate, (t) => inside, 3000, area: visible, from: 3100),
      isNotNull,
    );
  });

  test('拿稳的进度从 0 涨到 1', () {
    final gate = SteadyGate();
    gate.update(paper(), ms(0));
    expect(gate.progress, 0);
    gate.update(paper(), ms(450));
    expect(gate.progress, closeTo(0.5, 1e-9));
    gate.update(paper(), ms(900));
    expect(gate.progress, 0);
  });

  test('手抖在容许范围内不重新计时：照样 0.9 秒触发', () {
    final gate = SteadyGate();
    // 在原位置和偏 1% 之间来回抖（离开始位置不超过 2.5%）
    expect(
      run(gate, (t) => paper(dx: (t ~/ 100).isEven ? 0 : 0.01), 2000),
      900,
    );
  });

  test('挪动超过容许范围就从头计时', () {
    final gate = SteadyGate();
    // 500 毫秒时挪了 5%：计时从那里重新开始，要到 1400 毫秒才触发
    expect(run(gate, (t) => paper(dx: t >= 500 ? 0.05 : 0), 2000), 1400);
  });

  test('慢慢往一个方向挪：按开始位置算，累计超过容许范围就重新计时', () {
    final gate = SteadyGate();
    // 每次只挪 0.5%，但 600 毫秒就累计 3%（每次都在上一次的容许范围之内）
    expect(run(gate, (t) => paper(dx: t / 100 * 0.005), 3000), isNull);
  });

  test('纸没拍全（有角贴着画面边缘）不触发，计时重来', () {
    final gate = SteadyGate();
    expect(run(gate, (_) => paper(left: 0), 2000), isNull);
    // 补全以后重新计时
    for (var t = 0; t <= 800; t += 100) {
      expect(gate.update(paper(), ms(3000 + t)), isFalse);
    }
    expect(gate.update(paper(), ms(3900)), isTrue);
  });

  test('纸太小（不到画面的 20%）不触发', () {
    final gate = SteadyGate();
    final small = paper(left: 0.4, right: 0.6, top: 0.4, bottom: 0.6);
    expect(small.quad.area, closeTo(0.04, 1e-9));
    expect(run(gate, (_) => small, 3000), isNull);
  });

  test('中间有一帧没找到纸：计时重来', () {
    final gate = SteadyGate();
    // 500 毫秒那一帧没有纸，从 600 毫秒重新计时，1500 毫秒才触发
    expect(run(gate, (t) => t == 500 ? null : paper(), 2000), 1500);
  });

  test('拍过之后纸还在原处不会再拍；纸移开 0.6 秒后重新准备好', () {
    final gate = SteadyGate();
    expect(run(gate, (_) => paper(), 900), 900);
    // 纸移开不到 0.6 秒又回来：还不算
    expect(gate.update(null, ms(1000)), isFalse);
    expect(gate.update(null, ms(1500)), isFalse);
    expect(gate.armed, isFalse);
    expect(gate.update(paper(), ms(1590)), isFalse);
    expect(gate.armed, isFalse);
    // 移开满 0.6 秒
    gate.update(null, ms(2000));
    gate.update(null, ms(2600));
    expect(gate.armed, isTrue);
    // 重新对准、拿稳 0.9 秒后又触发
    expect(gate.update(paper(), ms(2700)), isFalse);
    expect(gate.update(paper(), ms(3600)), isTrue);
  });

  test('拍过之后纸挪动超过 8% 也算换了位置，重新准备好', () {
    final gate = SteadyGate();
    expect(run(gate, (_) => paper(), 900), 900);
    expect(gate.update(paper(dx: 0.05), ms(1000)), isFalse);
    expect(gate.armed, isFalse);
    expect(gate.update(paper(dx: 0.09), ms(1100)), isFalse);
    expect(gate.armed, isTrue);
    expect(gate.update(paper(dx: 0.09), ms(2000)), isTrue);
  });

  test('按快门拍的也一样不再自动拍（spend）；拍的时候没找到纸，纸一出现就准备好', () {
    final gate = SteadyGate();
    gate.spend(paper().quad);
    expect(run(gate, (_) => paper(), 3000), isNull);

    final blank = SteadyGate()..spend(null);
    expect(blank.update(paper(), ms(0)), isFalse);
    expect(blank.armed, isTrue);
  });

  test('reset 清掉计时但不改变是否准备好', () {
    final gate = SteadyGate();
    gate.update(paper(), ms(0));
    gate.update(paper(), ms(500));
    gate.reset();
    expect(gate.progress, 0);
    expect(gate.armed, isTrue);
    // 从头计时
    expect(gate.update(paper(), ms(600)), isFalse);
    expect(gate.update(paper(), ms(1400)), isFalse);
    expect(gate.update(paper(), ms(1500)), isTrue);
  });
}
