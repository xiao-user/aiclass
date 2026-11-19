import 'package:flutter/painting.dart';

import 'palette.dart';
import 'radix_colors.dart';

extension HubColorOpacity on Color {
  Color dimmed(double opacity) =>
      opacity >= 1 ? this : withValues(alpha: a * opacity);
}

abstract final class HubPalette {
  static const Color backdropTop = AppRadixDark.gray2;
  static const Color backdropBottom = AppRadixDark.gray1;

  static const Color glowTop = AppRadixDark.blue7;
  static const Color glowBottom = AppRadixDark.blue5;

  static const Color highlightFill = AppPalette.brand;
  static const Color onHighlight = AppPalette.paperWhite;
  static const Color blockFill = AppRadixDark.gray4;
  static const Color blockAccent = AppPalette.brand;

  static const Color onHub = AppPalette.paperWhite;

  static const Color onHubSecondary = AppRadixDark.gray12;

  static const Color onHubMuted = AppRadixDark.gray11;

  static const Color graphBadgeBlue = AppPalette.brand;
  static const Color graphBadgeNeutral = AppRadixDark.gray9;
  static const Color graphBadgeBottom = AppRadixDark.blue11;
  static const Color graphBadgeShell = AppRadixLight.blue12;
  static const Color graphBadgeGlow = AppRadixDark.blue8;
  static const Color graphBadgeRim = AppRadixDark.blue12;
  static const Color graphBadgeStarTop = AppRadixLight.blue2;
  static const Color graphBadgeStarBottom = AppRadixDark.blue12;
  static const Color graphLink = AppRadixDark.gray9;
  static const Color graphLinkSelected = AppRadixDark.blue11;
  static const Color graphLinkDownstream = AppRadixDark.gray11;

  static const Color graphStarBlue = AppRadixDark.blue11;
  static const Color graphStarIce = AppRadixDark.blue12;
  static const Color graphStarWarm = AppRadixDark.amber11;

  static const Color chipFill = AppRadixDark.grayA7;
  static const Color onChip = AppPalette.black;

  static const Color graphChipFill = AppRadixLight.grayA7;

  static const Color glassFill = AppRadixDark.grayA4;

  static const Color glassStrong = AppRadixDark.grayA6;

  static const Color selectedFill = AppRadixDark.grayA7;

  static final Color panelFill = AppRadixDark.gray2.withValues(alpha: 0.65);

  static const Color overlayFill = AppRadixDark.gray2;

  static const Color overlayShadow = AppRadixLight.grayA9;

  static const Color pressedOverlay = AppRadixDark.grayA3;

  static final Color artTintBottom = AppPalette.brand.withValues(alpha: 0.8);
  static final Color artTintTop = AppPalette.brand.withValues(alpha: 0);

  static const Color placeholderFill = AppRadixDark.grayA3;
  static const Color placeholderStroke = AppRadixDark.grayA7;

  static const Color actionTop = AppRadixDark.blue11;
  static const Color actionBottom = AppPalette.brand;
  static const Color onAction = AppPalette.paperWhite;
}

enum HubHue {
  blue(AppPalette.brand),
  purple(AppPalette.summary),
  mint(AppPalette.confident),
  green(AppPalette.success),
  amber(AppPalette.hint),
  red(AppPalette.corrective),
  orange(AppPalette.orange),
  gray(AppRadixDark.gray9);

  const HubHue(this.fill);

  final Color fill;
}
