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

/// 坞里的一个目的地。
class HubDestination {
  const HubDestination({
    required this.icon,
    this.iconAsset,
    required this.label,
    required this.hue,
    this.badgeCount = 0,
  });

  final IconData icon;

  /// 原色导航 PNG；为空时使用语义图标。
  final String? iconAsset;
  final String label;

  /// 入口所属色相；原色导航素材保持自身色彩。
  final HubHue hue;

  /// 大于 0 时方块右上角显示数字（白底蓝字，不用红色：红点会把"有 2 道要复习"变成催促）。
  final int badgeCount;
}

/// 主导航：浮在页面底部的五个目的地（原色素材图标 + 小字）。
/// 所有窗口尺寸都是它；规范见 docs/product/06-hub-style.md 第 3.5 节。
///
/// **没有外层的长条、背景模糊和描边**，方块和小字直接浮在背景上。选中的只靠**大小**区分：
/// 选中的方块是满尺寸，其余缩到 [unselectedScale]；没有光圈、发光和描边，小字的颜色和字重也不变。
/// 方块在固定大小的格子里缩放，下面的小字不会跟着动。切换有 `tab` 的声音和触感。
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

  /// 页面翻动的连续位置（0 = 第一页，1.4 = 第二页和第三页之间）。传了它，方块的大小跟着它连续变化
  /// （手指左右滑动时一个变大一个变小）；不传就按 [selectedIndex] 弹到位。
  final ValueListenable<double>? position;

  /// 没选中的方块缩到这么大。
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

    // 留白和舞台一致：坞离上面的块（舞台的下边距）、离屏幕底边都是 HubInsets.bottom，左右边距同舞台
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
            // 高度随字号长：字号放大时也不溢出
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

  /// 当前页（读屏用）。
  final bool selected;

  /// 0～1：越大越像"选中"，决定方块的大小。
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
            // 固定大小的格子：方块在里面缩放，小字的位置不动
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
