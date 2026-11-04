import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Brightness, Color;

import 'package:aiclass_pad/design_system/tokens.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, (RadixScale, RadixScale)> _scales(RadixThemePalette palette) => {
  'gray': (palette.gray, palette.grayAlpha),
  'red': (palette.red, palette.redAlpha),
  'purple': (palette.purple, palette.purpleAlpha),
  'blue': (palette.blue, palette.blueAlpha),
  'green': (palette.green, palette.greenAlpha),
  'orange': (palette.orange, palette.orangeAlpha),
  'amber': (palette.amber, palette.amberAlpha),
  'mint': (palette.mint, palette.mintAlpha),
};

void main() {
  test('全部八组浅深色与源 JSON 一致，CSS 的 Alpha 顺序正确转换为 Flutter', () {
    final source = jsonDecode(
      File('../../tools/colors/palette.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    for (final theme in ['light', 'dark']) {
      final palette = theme == 'light'
          ? AppRadixColors.light
          : AppRadixColors.dark;
      final jsonThemes = source['themes'] as Map<String, dynamic>;
      final jsonScales = jsonThemes[theme] as Map<String, dynamic>;
      expect(jsonScales.keys, _scales(palette).keys);
      for (final entry in _scales(palette).entries) {
        final (solid, alpha) = entry.value;
        for (final (kind, scale) in [('solid', solid), ('alpha', alpha)]) {
          final jsonFamily = jsonScales[entry.key] as Map<String, dynamic>;
          final values = jsonFamily[kind] as List<dynamic>;
          expect(scale.values, hasLength(12));
          for (var index = 0; index < values.length; index++) {
            final css = (values[index] as String).substring(1);
            final rgb = int.parse(css.substring(0, 6), radix: 16);
            final a = css.length == 8
                ? int.parse(css.substring(6), radix: 16)
                : 255;
            expect(
              scale[index + 1].toARGB32(),
              (a << 24) | rgb,
              reason: '$theme ${entry.key} $kind step${index + 1}',
            );
          }
        }
      }
    }
  });

  test('两套主题的 Blue9 与现有品牌色一致，随 Brightness 选整套色板', () {
    expect(AppPalette.brand, const Color(0xFF1CB0F6));
    expect(AppRadixColors.light.blue.step9, AppPalette.brand);
    expect(AppRadixColors.dark.blue.step9, AppPalette.brand);
    expect(
      AppRadixColors.forBrightness(Brightness.light),
      same(AppRadixColors.light),
    );
    expect(
      AppRadixColors.forBrightness(Brightness.dark),
      same(AppRadixColors.dark),
    );
    expect(
      AppRadixColors.dark.blue.step11,
      isNot(AppRadixColors.light.blue.step11),
    );
  });

  test('Green 完整采用用户提供的 Lime 浅深实色和 Alpha，成功色继承同源 Green9', () {
    for (final (scale, expected) in <(RadixScale, List<int>)>[
      (
        AppRadixColors.light.green,
        [
          0xFFFAFEF9,
          0xFFF4FCF1,
          0xFFDBFED0,
          0xFFC4FBB1,
          0xFFAEF495,
          0xFF98E879,
          0xFF7CD757,
          0xFF4FC400,
          0xFF58CC02,
          0xFF4CC000,
          0xFF268600,
          0xFF1E460B,
        ],
      ),
      (
        AppRadixColors.light.greenAlpha,
        [
          0x062BD500,
          0x0E37C900,
          0x2F3CFA00,
          0x4E3FF200,
          0x6A3DE501,
          0x863BD400,
          0xA838C300,
          0xFF4FC400,
          0xFD57CC00,
          0xFF4CC000,
          0xFF268600,
          0xF4143E00,
        ],
      ),
      (
        AppRadixColors.dark.green,
        [
          0xFF0D130B,
          0xFF131B11,
          0xFF192C12,
          0xFF1C3B0E,
          0xFF234913,
          0xFF2C5819,
          0xFF35691F,
          0xFF3E7C22,
          0xFF58CC02,
          0xFF59BE24,
          0xFF63D721,
          0xFFBAF3A6,
        ],
      ),
      (
        AppRadixColors.dark.greenAlpha,
        [
          0x0300BB00,
          0x0B40F912,
          0x1D58FF1A,
          0x2D50FF00,
          0x3C5EFF1A,
          0x4D6BFD2C,
          0x5F72FD37,
          0x7375FF37,
          0xC96BFE00,
          0xBA73FE2B,
          0xD573FE24,
          0xF3C2FEAD,
        ],
      ),
    ]) {
      expect(scale.values.map((color) => color.toARGB32()), expected);
    }
    expect(AppPalette.success, const Color(0xFF58CC02));
    expect(AppRadixColors.light.green.step9, AppPalette.success);
    expect(AppRadixColors.dark.green.step9, AppPalette.success);
  });

  test('刻度使用 1–12，拒绝越界，源色板不可变', () {
    final scale = AppRadixColors.light.blue;
    expect(scale[1], scale.step1);
    expect(scale[12], scale.step12);
    expect(() => scale[0], throwsRangeError);
    expect(() => scale[13], throwsRangeError);
    expect(
      () => scale.values[0] = const Color(0xFF000000),
      throwsUnsupportedError,
    );
  });
}
