import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../feedback/app_feedback.dart';
import '../motion/spring.dart';
import '../tokens.dart';
import '../window_size.dart';
import 'hub_layout.dart';

class HubDestination {
  const HubDestination({
    required this.icon,
    this.iconAsset,
    required this.label,
    required this.hue,
    this.badgeCount = 0,
  });

  final IconData icon;

  final String? iconAsset;
  final String label;

  final HubHue hue;

  final int badgeCount;
}

class HubDock extends StatelessWidget {
  const HubDock({
    super.key,
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
    this.position,
  });

  final List<HubDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  final ValueListenable<double>? position;

  static const double unselectedScale = 0.86;

  @override
  Widget build(BuildContext context) {
    final compact = context.windowSize.isCompact;
    final tile = compact ? AppSizes.hubDockTileCompact : AppSizes.hubDockTile;
    final insets = HubInsets.of(context);

    Widget item(int i) {
      Widget build(double emphasis) => _DockItem(
        destination: destinations[i],
        selected: i == selectedIndex,
        emphasis: emphasis,
        tile: tile,
        onTap: () {
          context.feedback.fire(FeedbackEvent.tab);
          onSelected(i);
        },
      );

      final live = position;
      if (live != null) {
        return ValueListenableBuilder<double>(
          valueListenable: live,
          builder: (context, value, _) =>
              build((1 - (value - i).abs()).clamp(0.0, 1.0)),
        );
      }
      return TweenAnimationBuilder<double>(
        tween: Tween(end: i == selectedIndex ? 1.0 : 0.0),
        duration: context.springDuration(AppSprings.snappy),
        curve: AppSprings.snappy.curve,
        builder: (context, value, _) => build(value),
      );
    }

    return SafeArea(
      top: false,
      minimum: EdgeInsets.only(bottom: insets.bottom),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: insets.horizontal),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppSizes.hubDockMaxWidth,
              minHeight: AppSizes.hubDockHeight,
            ),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < destinations.length; i++)
                    Expanded(child: item(i)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DockItem extends StatelessWidget {
  const _DockItem({
    required this.destination,
    required this.selected,
    required this.emphasis,
    required this.tile,
    required this.onTap,
  });

  final HubDestination destination;

  final bool selected;

  final double emphasis;
  final double tile;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final compact = tile == AppSizes.hubDockTileCompact;
    final base = lerpDouble(HubDock.unselectedScale, 1, emphasis)!;
    return FTappable.static(
      selected: selected,
      semanticsLabel: destination.label,
      excludeSemantics: true,
      onPress: onTap,
      builder: (context, variants, _) {
        final pressed = variants.contains(FTappableVariant.pressed);
        return Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox.square(
              dimension: tile,
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: pressed ? AppSizes.pressDepth : 0.0),
                duration: context.springDuration(AppSprings.snappy),
                curve: AppSprings.snappy.curve,
                builder: (context, press, child) => Transform.translate(
                  offset: Offset(0, press),
                  child: Transform.scale(scale: base, child: child),
                ),
                child: _Tile(
                  destination: destination,
                  emphasis: emphasis,
                  size: tile,
                  iconSize: compact ? AppIconSizes.m : AppIconSizes.m + 4,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              destination.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.textStyles.labelMedium?.copyWith(
                color: HubPalette.onHubMuted,
              ),
            ),
          ],
        );
      },
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.destination,
    required this.emphasis,
    required this.size,
    required this.iconSize,
  });

  final HubDestination destination;
  final double emphasis;
  final double size;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        if (destination.iconAsset case final asset?)
          Image.asset(
            asset,
            key: ValueKey(asset),
            width: size,
            height: size,
            fit: BoxFit.contain,
            cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).ceil(),
            excludeFromSemantics: true,
          )
        else
          DecoratedBox(
            decoration: ShapeDecoration(
              color: Color.lerp(
                HubPalette.blockFill,
                HubPalette.highlightFill,
                emphasis,
              ),
              shape: AppShapes.of(BorderRadius.circular(size * 0.3)),
            ),
            child: SizedBox.square(
              dimension: size,
              child: Center(
                child: Icon(
                  destination.icon,
                  size: iconSize,
                  color: Color.lerp(
                    HubPalette.blockAccent,
                    HubPalette.onHub,
                    emphasis,
                  ),
                ),
              ),
            ),
          ),
        if (destination.badgeCount > 0)
          PositionedDirectional(
            top: -AppSpacing.xs,
            end: -AppSpacing.s,
            child: _Badge(count: destination.badgeCount),
          ),
      ],
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const ShapeDecoration(
        color: HubPalette.onHub,
        shape: StadiumBorder(),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.s,
          vertical: 2,
        ),
        child: Text(
          '$count',
          style: context.textStyles.labelMedium?.copyWith(
            color: HubPalette.blockAccent,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}
