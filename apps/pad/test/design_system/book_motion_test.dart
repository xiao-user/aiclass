import 'package:aiclass_pad/design_system/motion/book_motion.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('参考曲线先到位，21.8%过冲后多次衰减并准确收稳', () {
    const curve = AppBookMotion.curve;
    expect(curve.transform(0), 0);
    expect(curve.transform(.127), closeTo(1.001, 1e-9));
    expect(curve.transform(.197), closeTo(1.218, 1e-9));
    expect(curve.transform(.397), closeTo(.952, 1e-9));
    expect(curve.transform(.59), closeTo(1.01, 1e-9));
    expect(curve.transform(1), 1);
  });

  test('吸附保留释放初速度，80ms后回到参考轨迹，两个方向都不漂移', () {
    for (final end in [264.0, -264.0]) {
      for (final velocity in [0.0, 1200.0, -1200.0]) {
        final simulation = AppBookSnapSimulation(
          start: 0,
          end: end,
          velocity: velocity,
        );
        expect(simulation.x(0), 0);
        expect(simulation.dx(0), closeTo(velocity, 1e-8));
        final seconds = AppBookMotion.duration.inMicroseconds / 1e6;
        expect(simulation.x(seconds * .197), closeTo(end * 1.218, 1e-7));
        expect(simulation.x(seconds), end);
        expect(simulation.dx(seconds), 0);
        expect(simulation.isDone(seconds), isTrue);
        expect(simulation.isDone(seconds - .001), isFalse);
        const join = AppBookMotion.velocityBlend;
        expect(
          (simulation.x(join - 1e-7) - simulation.x(join)).abs(),
          lessThan(.001),
        );
        expect(
          (simulation.dx(join - 1e-7) - simulation.dx(join)).abs(),
          lessThan(.01),
        );
      }
    }
  });
}
