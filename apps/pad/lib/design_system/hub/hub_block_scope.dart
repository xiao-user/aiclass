import 'package:flutter/widgets.dart';

import '../tokens.dart';

class HubBlockScope extends InheritedWidget {
  const HubBlockScope({
    super.key,
    required this.highlighted,
    this.colored = false,
    required super.child,
  });

  final bool highlighted;
  final bool colored;
  static bool coloredOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<HubBlockScope>()?.colored ??
      false;

  static bool highlightedOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<HubBlockScope>()
          ?.highlighted ??
      false;

  @override
  bool updateShouldNotify(HubBlockScope oldWidget) =>
      highlighted != oldWidget.highlighted || colored != oldWidget.colored;
}

extension HubBlockColorContext on BuildContext {
  bool get hubHighlighted => HubBlockScope.highlightedOf(this);
  Color get hubBlockText => HubPalette.onHub;
  Color get hubBlockSecondary => HubPalette.onHub;
  Color get hubBlockMuted => HubPalette.onHubMuted;
  Color get hubBlockChip => HubPalette.chipFill;
  Color get hubChipText =>
      HubBlockScope.coloredOf(this) ? HubPalette.onChip : HubPalette.onHub;
  Color get hubBlockTrack => HubPalette.glassStrong;
  Color get hubArtFill => HubPalette.placeholderFill;
  Color get hubArtStroke => HubPalette.placeholderStroke;
}
