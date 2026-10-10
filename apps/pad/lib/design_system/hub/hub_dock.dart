import 'dart:ui' show ImageFilter;

import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../feedback/app_feedback.dart';
import '../motion/spring.dart';
import '../tokens.dart';
import '../window_size.dart';
import 'hub_layout.dart';

/// 坞里的一个目的地。
class HubDestination {
  const HubDestination({
    required this.icon,
    required this.label,
    required this.hue,
    this.badgeCount = 0,
  });

  final IconData icon;
  final String label;

  /// 图标方块的色相；对应的功能块用同一个色相。
  final HubHue hue;

  /// 大于 0 时方块右上角显示数字（白底蓝字，不用红色：红点会把"有 2 道要复习"变成催促）。
  final int badgeCount;
}

/// 主导航：底部悬浮的深色玻璃长条，五个目的地（渐变圆角方块 + 小字），左边是 AI 球（拍题）。
/// 所有窗口尺寸都是它；规范见 docs/product/06-hub-style.md 第 3.5 节。
///
/// 选中的方块略放大并带白色光圈、小字加粗；切换有 `tab` 的声音和触感。
class HubDock extends StatelessWidget {
  const HubDock({
    super.key,
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
    required this.orbLabel,
    required this.onOrbPressed,
  });

  final List<HubDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  /// AI 球的文字和读屏标签（"拍题"）。
  final String orbLabel;
  final VoidCallback onOrbPressed;

  @override
  Widget build(BuildContext context) {
    final window = context.windowSize;
    final compact = window.isCompact;
    final tile = compact ? AppSizes.hubDockTileCompact : AppSizes.hubDockTile;
    final bar = ClipRRect(
      borderRadius: _barRadius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
        child: DecoratedBox(
          decoration: const ShapeDecoration(
            color: HubPalette.dockFill,
            shape: RoundedRectangleBorder(
              borderRadius: _barRadius,
              side: BorderSide(color: HubPalette.glassStroke),
            ),
          ),
          child: Row(
            children: [
              for (var i = 0; i < destinations.length; i++)
                Expanded(
                  child: _DockItem(
                    destination: destinations[i],
                    selected: i == selectedIndex,
                    tile: tile,
                    onTap: () {
                      context.feedback.fire(FeedbackEvent.tab);
                      onSelected(i);
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );

    // 留白和舞台一致：坞离上面的块（舞台的下边距）、离屏幕底边都是 HubInsets.bottom，左右边距同舞台
    return SafeArea(
      top: false,
      minimum: EdgeInsets.only(bottom: HubInsets.bottom(window)),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: HubInsets.horizontal(window)),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppSizes.hubDockMaxWidth,
              minHeight: AppSizes.hubDockHeight,
            ),
            // 高度随字号长：球和长条一样高，字号放大时也不溢出
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: _Orb(
                      label: orbLabel,
                      onPressed: onOrbPressed,
                      showLabel: !compact,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.m),
                  Expanded(child: bar),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  static const BorderRadius _barRadius = BorderRadius.all(
    Radius.circular(AppSizes.hubDockHeight / 2),
  );
}

class _DockItem extends StatelessWidget {
  const _DockItem({
    required this.destination,
    required this.selected,
    required this.tile,
    required this.onTap,
  });

  final HubDestination destination;
  final bool selected;
  final double tile;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final compact = tile == AppSizes.hubDockTileCompact;
    return FTappable.static(
      selected: selected,
      semanticsLabel: destination.label,
      excludeSemantics: true,
      onPress: onTap,
      builder: (context, variants, _) {
        final pressed = variants.contains(FTappableVariant.pressed);
        final scale = pressed ? 0.94 : (selected ? 1.06 : 1.0);
        return Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedScale(
              scale: scale,
              duration: context.springDuration(AppSprings.snappy),
              curve: AppSprings.snappy.curve,
              child: AnimatedOpacity(
                opacity: selected ? 1 : 0.86,
                duration: context.motion(AppMotion.fast),
                child: _Tile(
                  destination: destination,
                  selected: selected,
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
                color: selected ? HubPalette.onHub : HubPalette.onHubMuted,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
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
    required this.selected,
    required this.size,
    required this.iconSize,
  });

  final HubDestination destination;
  final bool selected;
  final double size;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(size * 0.3);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: destination.hue.gradient,
            borderRadius: radius,
            border: selected
                ? Border.all(
                    color: HubPalette.onHub,
                    width: AppSizes.borderStrong,
                  )
                : null,
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: destination.hue.light.withValues(alpha: 0.6),
                      blurRadius: 16,
                    ),
                  ]
                : null,
          ),
          child: SizedBox.square(
            dimension: size,
            child: Center(
              child: Icon(
                destination.icon,
                size: iconSize,
                color: HubPalette.onHub,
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
            color: HubHue.blue.deep,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

/// AI 球：渐变球体 + 相机图标，坞的左边，全局主操作"拍题"。
/// 形象还是待定项（05 第 4 节）：素材到位后换成 `AssetSlot`。
class _Orb extends StatelessWidget {
  const _Orb({
    required this.label,
    required this.onPressed,
    required this.showLabel,
  });

  final String label;
  final VoidCallback onPressed;
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    final size = showLabel ? AppSizes.hubOrb : AppSizes.hubOrbCompact;
    return FTappable(
      semanticsLabel: label,
      excludeSemantics: true,
      onPress: () {
        context.feedback.fire(FeedbackEvent.press);
        onPressed();
      },
      builder: (context, variants, _) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const RadialGradient(
                center: Alignment(-0.35, -0.45),
                radius: 1,
                colors: HubPalette.orb,
                stops: [0, 0.28, 0.62, 1],
              ),
              boxShadow: [
                BoxShadow(
                  color: HubPalette.glowBlue.withValues(alpha: 0.5),
                  blurRadius: 20,
                ),
              ],
            ),
            child: SizedBox.square(
              dimension: size,
              child: const Center(
                child: Icon(
                  AppIcons.camera,
                  size: AppIconSizes.m + 4,
                  color: HubPalette.onOrb,
                ),
              ),
            ),
          ),
          if (showLabel) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              label,
              maxLines: 1,
              style: context.textStyles.labelMedium?.copyWith(
                color: HubPalette.onHub,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
