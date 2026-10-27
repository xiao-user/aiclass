import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  double contrast(Color a, Color b) {
    final light = a.computeLuminance();
    final dark = b.computeLuminance();
    return light > dark
        ? (light + .05) / (dark + .05)
        : (dark + .05) / (light + .05);
  }

  test('硬封皮五科标题与底部题数在实际区域可读', () {
    for (final color in AppBookColor.values) {
      Color sample(double position) {
        final gradient = color.gradient;
        final stops = gradient.stops!;
        final i = position <= stops[1] ? 0 : 1;
        return Color.lerp(
          gradient.colors[i],
          gradient.colors[i + 1],
          (position - stops[i]) / (stops[i + 1] - stops[i]),
        )!;
      }

      // 科目名为大字号；题数在封面的下部，按正文要求校验。
      for (final y in [.12, .2, .3]) {
        expect(
          contrast(color.foreground, sample(y)),
          greaterThanOrEqualTo(3),
          reason: color.name,
        );
      }
      for (final y in [.70, .8, .9]) {
        expect(
          contrast(color.foreground, sample(y)),
          greaterThanOrEqualTo(4.5),
          reason: color.name,
        );
      }
    }
  });
}
