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
    test('主题蓝主块遵循用户指定的系统蓝与白字，中性面板说明清晰可读', () {
      expect(HubHue.blue.fill, AppPalette.brand);
      expect(HubPalette.onHighlight, AppPalette.paperWhite);
      expect(
        _contrast(
          _over(HubPalette.onHubSecondary, HubPalette.blockFill),
          HubPalette.blockFill,
        ),
        greaterThanOrEqualTo(_text),
      );
    });

    test('每个色相：白色半透明胶囊的深色前景 ≥ 4.5', () {
      for (final hue in HubHue.values) {
        for (final fill in [
          HubPalette.chipFill,
          HubPalette.glassStrong,
          HubPalette.selectedFill,
        ]) {
          final pill = _over(fill, hue.fill);
          expect(
            _contrast(HubPalette.onChip, pill),
            greaterThanOrEqualTo(_text),
            reason: hue.name,
          );
        }
      }
    });

    test('坞的未选图标：主题蓝在中性底上 ≥ 3；选中沿用蓝底白图标', () {
      expect(
        _contrast(HubPalette.blockAccent, HubPalette.blockFill),
        greaterThanOrEqualTo(_graphic),
      );
      expect(HubPalette.onHub, AppPalette.paperWhite);
      expect(HubPalette.highlightFill, AppPalette.brand);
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

    test('筛选块（白 10% 玻璃）里的白色胶囊（白 24%）：白字 ≥ 4.5；选中的胶囊（白 22%）：白字 ≥ 4.5', () {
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

    test('行动胶囊：按用户指定的实色按钮规则使用白字', () {
      expect(HubPalette.onAction, const Color(0xFFFFFFFF));
    });

    test('坞上的数字角标：使用白底主题蓝字', () {
      expect(HubPalette.blockAccent, AppPalette.brand);
      expect(HubPalette.onHub, AppPalette.paperWhite);
    });

    test('蓝色入口统一品牌蓝，其他功能色保持区别', () {
      expect(
        {for (final hue in HubHue.values) hue.fill}.length,
        HubHue.values.length - 1,
      );
      expect(HubHue.blue.fill, HubPalette.highlightFill);
      expect(HubHue.indigo.fill, AppPalette.brand);
    });
  });
}
