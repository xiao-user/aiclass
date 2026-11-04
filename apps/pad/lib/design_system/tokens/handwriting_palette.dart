import 'radix_colors.dart';

/// 手写提问背景：浅深主题各自对应的 Purple / Orange 色雾。
abstract final class HandwritingPalette {
  static const base = AppRadixLight.gray2;
  static const pink = AppRadixLight.purple4;
  static const lavender = AppRadixLight.purple5;
  static const peach = AppRadixLight.orange4;
  static const darkBase = AppRadixDark.gray1;
  static const darkPink = AppRadixDark.purple4;
  static const darkLavender = AppRadixDark.purple5;
  static const darkPeach = AppRadixDark.orange4;
}
