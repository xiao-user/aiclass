import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../forui/forui_overlays.dart';
import '../motion/spring.dart';
import '../tokens.dart';
import 'app_button.dart';

/// 手写工具托盘（草稿纸、手写提问共用）：一条白色的药丸形浮条，工具像笔一样从浮条底边探出头来，
/// 选中的那支被抬高一截（参照 iPad 备忘录的书写工具栏）。规格见 docs/product/features/tutor.md「手写工具托盘」。
///
/// - 高 [AppSizes.toolTrayHeight]、药丸形、轻阴影、不描边；底色和悬浮层一样（浅色白、深色比页面亮一档）
/// - 从左到右：[leading]（撤销 / 重做）、[tools]（[AppTrayTool]，紧挨着排）、[trailing]（笔色等）；
///   三组之间留一个 [AppSpacing.l]，末尾 [actions] 放清空、识别等统一的浅底图标按钮。
/// - 只占内容那么宽；工具区可横向滚动，[pinActions] 为 false 时整条滚动，不换行、不缩小。
/// - 整条浮条都吃掉触摸：手指或笔落在浮条上不会穿过去写到下面的画布（原生手写视图在它后面）
/// - 专注区：里面的按钮都不放声音、没有触感
class AppToolTray extends StatelessWidget {
  const AppToolTray({
    super.key,
    this.leading,
    required this.tools,
    this.trailing,
    this.actions,
    this.pinActions = true,
  });

  final Widget? leading;
  final List<AppTrayTool> tools;
  final Widget? trailing;

  /// 清空、识别等动作仍在浮条内部；有空间时固定在滚动工具区之后。
  final Widget? actions;
  final bool pinActions;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    const shape = AppShapes.pill;
    Widget scrollable({bool includeActions = false}) => SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.l),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (leading != null) ...[
            leading!,
            const SizedBox(width: AppSpacing.l),
          ],
          ...tools,
          if (trailing != null) ...[
            const SizedBox(width: AppSpacing.l),
            trailing!,
          ],
          if (includeActions && actions != null) ...[
            const SizedBox(width: AppSpacing.s),
            actions!,
          ],
        ],
      ),
    );
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: AppForuiOverlays.surface(scheme),
        shape: shape,
        shadows: AppForuiOverlays.shadow(scheme),
      ),
      // 工具图的底部被浮条的下沿（连同两头的圆角）裁掉；阴影在外面，不被裁
      child: ClipPath(
        clipper: const ShapeBorderClipper(shape: shape),
        child: SizedBox(
          height: AppSizes.toolTrayHeight,
          child: actions == null || !pinActions
              ? scrollable(includeActions: true)
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(child: scrollable()),
                    Padding(
                      padding: const EdgeInsets.only(right: AppSpacing.l),
                      child: actions!,
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

/// 托盘里的一件工具：只有工具图的顶端（笔尖朝上）探出浮条，[selected] 的比其他的高 [AppSizes.toolTrayRaise]。
///
/// 触控区域是 [AppSizes.toolTrayToolWidth] 宽 × 整条浮条高。读屏读作按钮，选中的带"已选中"。
/// 抬高用弹簧（[AppSprings.snappy]），系统开了"减少动态效果"时直接到位。
class AppTrayTool extends StatelessWidget {
  const AppTrayTool({
    super.key,
    required this.image,
    required this.imageSize,
    required this.label,
    required this.selected,
    required this.onPressed,
  });

  /// 工具图：顶端朝上，笔身一直画到图的底边（底部会被浮条裁掉）。
  final ImageProvider image;

  /// 工具图的逻辑尺寸（4 倍图的像素 ÷ 4）。
  final Size imageSize;

  /// 读屏用的名字（笔、铅笔、橡皮）。
  final String label;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final peek =
        AppSizes.toolTrayPeek + (selected ? AppSizes.toolTrayRaise : 0);
    return FTappable.static(
      semanticsLabel: label,
      selected: selected,
      selectable: true,
      behavior: HitTestBehavior.opaque,
      onPress: onPressed,
      child: SizedBox(
        width: AppSizes.toolTrayToolWidth,
        height: AppSizes.toolTrayHeight,
        child: Stack(
          children: [
            AnimatedPositioned(
              duration: context.springDuration(AppSprings.snappy),
              curve: AppSprings.snappy.curve,
              left: (AppSizes.toolTrayToolWidth - imageSize.width) / 2,
              top: AppSizes.toolTrayHeight - peek,
              width: imageSize.width,
              height: imageSize.height,
              child: Image(
                image: image,
                // 4 倍图缩到逻辑尺寸：Image 默认的 medium 采样带 mipmap，边缘不会发毛
                fit: BoxFit.fill,
                excludeFromSemantics: true,
                gaplessPlayback: true,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 托盘里的圆形浅灰图标按钮（撤销、重做、清空）：视觉 [AppSizes.toolTrayButton]、触控 48，
/// [onPressed] 为空时变淡。[tooltip] 给读屏用。
class AppTrayButton extends StatelessWidget {
  const AppTrayButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.loading = false,
    this.size = AppButtonSize.medium,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool loading;
  final AppButtonSize size;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final enabled = onPressed != null && !loading;
    return FTappable.static(
      semanticsLabel: tooltip,
      behavior: HitTestBehavior.opaque,
      onPress: enabled ? onPressed : null,
      builder: (context, variants, _) {
        final pressed = variants.contains(FTappableVariant.pressed);
        return SizedBox.square(
          dimension: size.height < AppSizes.minTouchTarget
              ? AppSizes.minTouchTarget
              : size.height,
          child: Center(
            child: DecoratedBox(
              decoration: ShapeDecoration(
                shape: const CircleBorder(),
                color: scheme.onSurface.withValues(
                  alpha: !enabled
                      ? 0.05
                      : pressed
                      ? 0.16
                      : 0.1,
                ),
              ),
              child: SizedBox.square(
                dimension: size.height,
                child: loading
                    ? Center(
                        child: SizedBox.square(
                          dimension: AppIconSizes.s,
                          child: CircularProgressIndicator(
                            color: scheme.onSurfaceVariant,
                            strokeWidth: AppSizes.borderStrong,
                          ),
                        ),
                      )
                    : Icon(
                        icon,
                        size: AppIconSizes.s,
                        color: enabled
                            ? scheme.onSurfaceVariant
                            : AppButtonStyles.disabledForeground(scheme),
                      ),
              ),
            ),
          ),
        );
      },
    );
  }
}
