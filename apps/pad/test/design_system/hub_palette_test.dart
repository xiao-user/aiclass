import 'dart:math' as math;

import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

/// WCAG 相对亮度与对比度（和 color_contrast_test 同一个算法）。
double _linear(double c) =>
    c <= 0.03928 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();

double _luminance(Color c) =>
    0.2126 * _linear(c.r) + 0.7152 * _linear(c.g) + 0.0722 * _linear(c.b);

double _contrast(Color a, Color b) {
  final la = _luminance(a);
  final lb = _luminance(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

/// [top] 叠在 [bottom] 上之后看到的颜色。
Color _over(Color top, Color bottom) => Color.alphaBlend(top, bottom);

const _text = 4.5;
const _graphic = 3.0;

void main() {
  group('枢纽页配色的对比度', () {
    test('每个色相：白字（标题）和 86% 白字（说明）在浅端和深端都 ≥ 4.5', () {
      for (final hue in HubHue.values) {
        for (final stop in [hue.light, hue.deep]) {
          expect(
            _contrast(HubPalette.onHub, stop),
            greaterThanOrEqualTo(_text),
            reason: '${hue.name}: 白字',
          );
          expect(
            _contrast(_over(HubPalette.onHubSecondary, stop), stop),
            greaterThanOrEqualTo(_text),
            reason: '${hue.name}: 说明文字',
          );
        }
      }
    });

    test('每个色相：块上的信息胶囊（黑 24% 玻璃）里的白字 ≥ 4.5', () {
      for (final hue in HubHue.values) {
        final pill = _over(HubPalette.chipFill, hue.light);
        expect(
          _contrast(HubPalette.onHub, pill),
          greaterThanOrEqualTo(_text),
          reason: hue.name,
        );
      }
    });

    test('坞里的图标方块：白色图标和渐变 ≥ 3', () {
      for (final hue in HubHue.values) {
        expect(
          _contrast(HubPalette.onHub, hue.light),
          greaterThanOrEqualTo(_graphic),
          reason: hue.name,
        );
      }
    });

    test('背景上的字：标题（白）、没选中的页签和坞里的小字（64% 白）都 ≥ 4.5', () {
      for (final backdrop in [
        HubPalette.backdropTop,
        HubPalette.backdropBottom,
      ]) {
        expect(
          _contrast(HubPalette.onHub, backdrop),
          greaterThanOrEqualTo(_text),
        );
        expect(
          _contrast(_over(HubPalette.onHubMuted, backdrop), backdrop),
          greaterThanOrEqualTo(_text),
        );
      }
    });

    test('图谱的两层面板：节点区（后层）上的字 ≥ 4.5，前层面板（盖在后层上）上的字 ≥ 4.5', () {
      for (final backdrop in [
        HubPalette.backdropTop,
        HubPalette.backdropBottom,
      ]) {
        final area = _over(HubPalette.panelFill, backdrop);
        final front = _over(HubPalette.overlayFill, area);
        for (final ground in [area, front]) {
          expect(
            _contrast(HubPalette.onHub, ground),
            greaterThanOrEqualTo(_text),
          );
          expect(
            _contrast(_over(HubPalette.onHubSecondary, ground), ground),
            greaterThanOrEqualTo(_text),
          );
          expect(
            _contrast(_over(HubPalette.onHubMuted, ground), ground),
            greaterThanOrEqualTo(_text),
          );
        }
      }
    });

    test('筛选块（白 10% 玻璃）里的深色胶囊（黑 24%）：白字 ≥ 4.5；选中的胶囊（白 22%）：白字 ≥ 4.5', () {
      for (final backdrop in [
        HubPalette.backdropTop,
        HubPalette.backdropBottom,
      ]) {
        final block = _over(HubPalette.glassFill, backdrop);
        for (final fill in [HubPalette.chipFill, HubPalette.selectedFill]) {
          final pill = _over(fill, block);
          expect(
            _contrast(HubPalette.onHub, pill),
            greaterThanOrEqualTo(_text),
          );
        }
      }
    });

    test('顶带的状态胶囊（白 10% 玻璃）里的白字 ≥ 4.5', () {
      for (final backdrop in [
        HubPalette.backdropTop,
        HubPalette.backdropBottom,
      ]) {
        final pill = _over(HubPalette.glassFill, backdrop);
        expect(_contrast(HubPalette.onHub, pill), greaterThanOrEqualTo(_text));
      }
    });

    test('行动胶囊：深色字在渐变两端都 ≥ 4.5（实际 ≥ 8）', () {
      for (final stop in [HubPalette.actionTop, HubPalette.actionBottom]) {
        expect(_contrast(HubPalette.onAction, stop), greaterThanOrEqualTo(8));
      }
    });

    test('坞上的数字角标：蓝字在白底上 ≥ 4.5', () {
      expect(
        _contrast(HubHue.blue.deep, HubPalette.onHub),
        greaterThanOrEqualTo(_text),
      );
    });

    test('色相各不相同；渐变是浅端到深端', () {
      expect(
        {for (final hue in HubHue.values) hue.light}.length,
        HubHue.values.length,
      );
      for (final hue in HubHue.values) {
        expect(
          _luminance(hue.light),
          greaterThan(_luminance(hue.deep)),
          reason: '${hue.name}: 浅端比深端亮',
        );
        expect(hue.gradient.colors, [hue.light, hue.deep]);
      }
    });

    test('行动胶囊是整屏唯一的亮色：任何色相的块都不如它亮', () {
      final action = _luminance(HubPalette.actionBottom);
      for (final hue in HubHue.values) {
        expect(_luminance(hue.light), lessThan(action), reason: hue.name);
      }
    });
  });
}
