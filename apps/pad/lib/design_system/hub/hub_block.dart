import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../feedback/app_feedback.dart';
import '../perf/perf_scope.dart';
import '../tokens.dart';
import '../widgets/app_chip.dart';
import '../widgets/mastery_ring.dart';
import 'art_slot.dart';
import 'hub_block_scope.dart';

/// 功能块：枢纽页上的一个入口。纯色、超椭圆大圆角，**没有描边**，整块可点
/// （按压时轻微缩小并提亮）。规范见 docs/product/06-hub-style.md 第 3.2 节。
///
/// 块里的东西很少：一个图标、一个标题（1 行）、一句说明（最多 2 行）、至多一个胶囊、一块插图位。
/// 说明和插图按块的大小自己取舍：块窄就不放插图，块矮就少一行说明。
/// 特别的内容用 [child] 或 [builder] 自己排（builder 能拿到块里面可用的大小）。
class HubBlock extends StatelessWidget {
  const HubBlock({
    super.key,
    required this.hue,
    this.title,
    this.subtitle,
    this.detail,
    this.detailMaxLines = 3,
    this.value,
    this.icon,
    this.inlineHeader = false,
    this.art,
    this.backgroundArt,
    this.footer,
    this.onTap,
    this.featured = false,
    this.neutral = false,
    this.semanticsLabel,
    this.subtitleMaxLines,
    this.child,
    this.builder,
  }) : assert(child == null || builder == null, 'child 和 builder 只能传一个');

  final HubHue hue;
  final String? title;
  final String? subtitle;

  /// 真实内容摘要（例如题干）；和 subtitle 二选一，按剩余空间显示。
  final Widget? detail;
  final int detailMaxLines;

  /// 数据入口的真实数量，作为内容区的视觉重点。
  final String? value;

  /// 标题旁或上方的白色图标。
  final IconData? icon;

  /// 数据块的图标和标题始终同排，窄窗保留紧凑布局。
  final bool inlineHeader;

  /// 插图位（`AssetSlot`）：块够宽（≥ [artMinBlockWidth]）才放，占右边约 4 成，靠下。
  final Widget? art;

  /// 原图铺在内容后方，不占用内容高度，裁切沿用卡片形状。
  final ArtSlot? backgroundArt;

  /// 钉在块底部的胶囊（`HubPill` / `HubActionPill`）。
  final Widget? footer;

  /// 点整块。为空时只是展示。
  final VoidCallback? onTap;

  /// 主推块：内边距和字号都大一档。
  final bool featured;

  /// 信息面板使用中性纯色，减少装饰性的功能色块。
  final bool neutral;

  /// 读屏的说法；默认是"标题，说明"。
  final String? semanticsLabel;

  /// 说明最多几行（块够高才放得下）；默认 2 行，主推块 3 行。
  final int? subtitleMaxLines;

  /// 自己排内容（外面仍然是块的底、圆角和内边距）。
  final Widget? child;

  /// 自己排内容，拿到块里面可用的大小。
  final Widget Function(BuildContext context, BoxConstraints inner)? builder;

  /// 块宽到这个值（乘字号缩放）才放插图。
  static const double artMinBlockWidth = 280;

  /// 块里面的可用宽度到这个值（乘字号缩放）才把图标徽章和标题排在一行；
  /// 更窄的块里徽章放在标题上面（够高的话），否则不放。
  static const double _inlineBadgeMinInnerWidth = 220;

  /// 窄块里，可用高度到这个值（乘字号缩放）才放徽章（在标题上面）；到 [_stackedArtMinInnerHeight] 才放插图。
  static const double _stackedMinInnerHeight = 170;
  static const double _stackedArtMinInnerHeight = 240;

  /// 插图位的空间不到这个高度（乘字号缩放）就不放，免得留一条细缝。
  static const double _artMinHeight = 72;

  EdgeInsets get _padding =>
      EdgeInsets.all(featured ? AppSpacing.xl : AppSpacing.l);

  String? get _label =>
      semanticsLabel ?? [?title, ?value, ?subtitle].join('，').nullIfEmpty;

  @override
  Widget build(BuildContext context) {
    Widget surface({required bool pressed}) => _HubSurface(
      featured: featured,
      neutral: neutral,
      hue: hue,
      pressed: pressed,
      backgroundArt: backgroundArt,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final inner = BoxConstraints(
            maxWidth: constraints.maxWidth - _padding.horizontal,
            maxHeight: constraints.maxHeight - _padding.vertical,
          );
          final content =
              child ??
              builder?.call(context, inner) ??
              _standard(context, inner, constraints.maxWidth);
          return Padding(padding: _padding, child: content);
        },
      ),
    );

    if (onTap == null) return surface(pressed: false);
    return FTappable(
      behavior: HitTestBehavior.opaque,
      semanticsLabel: _label,
      onPress: onTap,
      builder: (context, variants, _) =>
          surface(pressed: variants.contains(FTappableVariant.pressed)),
    );
  }

  Widget _standard(
    BuildContext context,
    BoxConstraints inner,
    double blockWidth,
  ) {
    final styles = context.textStyles;
    final titleStyle = (featured ? styles.headlineSmall : styles.titleLarge)
        ?.copyWith(color: context.hubBlockText);
    final subtitleStyle = (featured ? styles.bodyLarge : styles.bodyMedium)
        ?.copyWith(color: context.hubBlockSecondary);

    // 按块的大小取舍：宽块把插图放在右边；窄而高的块把插图放在说明和胶囊之间；
    // 窄块的图标徽章放在标题上面（宽块里和标题一行）；又窄又矮的块只留标题和说明
    final wideArt =
        AssetSlot.available(art) &&
        blockWidth >= context.scaled(artMinBlockWidth);
    final narrow = inner.maxWidth < context.scaled(_inlineBadgeMinInnerWidth);
    final tall = inner.maxHeight >= context.scaled(_stackedMinInnerHeight);
    final tallArt =
        AssetSlot.available(art) &&
        !wideArt &&
        inner.maxHeight >= context.scaled(_stackedArtMinInnerHeight);

    // 标题和说明已经在块的读屏标签里（默认标签）：不再重复读一遍
    final spoken = onTap != null && semanticsLabel == null;
    Widget quiet(Widget w) => spoken ? ExcludeSemantics(child: w) : w;

    final titleText = title == null
        ? null
        : quiet(
            Text(
              title!,
              style: titleStyle,
              maxLines: featured || tall ? 2 : 1,
              overflow: TextOverflow.ellipsis,
            ),
          );
    Widget? head;
    if (icon != null && (!narrow || inlineHeader)) {
      head = Row(
        children: [
          _IconBadge(icon: icon!),
          if (titleText != null) ...[
            const SizedBox(width: AppSpacing.m),
            Expanded(child: titleText),
          ],
        ],
      );
    } else if (icon != null && tall) {
      head = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _IconBadge(icon: icon!),
          if (titleText != null) ...[
            const SizedBox(height: AppSpacing.s),
            titleText,
          ],
        ],
      );
    } else {
      head = titleText;
    }

    final subtitleText = detail != null
        ? SizedBox(
            height:
                MediaQuery.textScalerOf(context)
                    .scale(AppFontSizes.bodyMedium) *
                (subtitleStyle?.height ?? 1.55) *
                detailMaxLines,
            child: detail,
          )
        : subtitle == null
        ? null
        : quiet(
            _FitText(
              subtitle!,
              style: subtitleStyle,
              maxLines: subtitleMaxLines ?? (featured ? 3 : 2),
            ),
          );

    // 图标、标题和状态集中在下方；空间不足时改为紧凑标题行。
    if (!AssetSlot.available(art)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: LayoutBuilder(
              builder: (context, available) {
                final showTopIcon =
                    !inlineHeader &&
                    tall &&
                    icon != null &&
                    available.maxHeight >=
                        context.scaled(
                          AppIconSizes.l +
                              AppSpacing.m +
                              AppFontSizes.titleLarge *
                                  (titleStyle?.height ?? 1.4),
                        );
                final compactHeader =
                    (tall && !showTopIcon) ||
                    available.maxHeight < context.scaled(AppIconSizes.l);
                final compactHead = Row(
                  children: [
                    if (icon != null) ...[
                      Icon(
                        AppIcons.filled(icon!),
                        size: AppIconSizes.m,
                        color: context.hubBlockText,
                      ),
                      const SizedBox(width: AppSpacing.m),
                    ],
                    if (title != null)
                      Expanded(
                        child: quiet(
                          Text(
                            title!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: styles.titleMedium?.copyWith(
                              color: context.hubBlockText,
                            ),
                          ),
                        ),
                      ),
                  ],
                );
                return Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (showTopIcon) ...[
                      Icon(
                        AppIcons.filled(icon!),
                        size: AppIconSizes.l,
                        color: context.hubBlockText,
                      ),
                      const SizedBox(height: AppSpacing.m),
                    ],
                    if (showTopIcon)
                      ?titleText
                    else if (compactHeader)
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.bottomStart,
                          child: SizedBox(
                            width: available.maxWidth,
                            child: compactHead,
                          ),
                        ),
                      )
                    else
                      ?head,
                    if (value != null) ...[
                      const SizedBox(height: AppSpacing.xs),
                      quiet(
                        Text(
                          value!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style:
                              (tall
                                      ? styles.displaySmall
                                      : styles.headlineSmall)
                                  ?.copyWith(color: context.hubBlockText),
                        ),
                      ),
                    ],
                    if (subtitleText != null) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Flexible(child: subtitleText),
                    ],
                  ],
                );
              },
            ),
          ),
          if (footer != null) ...[
            const SizedBox(height: AppSpacing.m),
            Align(alignment: AlignmentDirectional.centerStart, child: footer),
          ],
        ],
      );
    }

    // 宽块：左边文字、右边插图，胶囊横跨整块放在最下面（窄了两个胶囊才不用叠成两行）
    final footerRow = footer == null
        ? null
        : Padding(
            padding: const EdgeInsets.only(top: AppSpacing.s),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: footer,
            ),
          );

    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ?head,
        if (subtitleText != null) ...[
          const SizedBox(height: AppSpacing.xs),
          if (tallArt)
            subtitleText
          else
            Expanded(
              child: Align(
                alignment: AlignmentDirectional.topStart,
                child: subtitleText,
              ),
            ),
        ] else if (!tallArt)
          const Spacer(),
        if (tallArt)
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) =>
                  constraints.maxHeight < context.scaled(_artMinHeight)
                  ? const SizedBox.shrink()
                  : Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: AppSpacing.s,
                      ),
                      child: art,
                    ),
            ),
          ),
        if (!wideArt) ?footerRow,
      ],
    );

    if (!wideArt) return text;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Row(
            children: [
              Expanded(flex: 3, child: text),
              const SizedBox(width: AppSpacing.m),
              Expanded(
                flex: 2,
                child: Align(
                  alignment: AlignmentDirectional.bottomEnd,
                  child: art,
                ),
              ),
            ],
          ),
        ),
        ?footerRow,
      ],
    );
  }
}

extension on String {
  String? get nullIfEmpty => isEmpty ? null : this;
}

/// 块的底：纯色 + 超椭圆圆角（没有描边）；按下时提亮。
class _HubSurface extends StatelessWidget {
  const _HubSurface({
    required this.featured,
    required this.neutral,
    required this.hue,
    required this.pressed,
    required this.child,
    this.backgroundArt,
  });

  final bool featured;
  final bool neutral;
  final HubHue hue;
  final bool pressed;
  final Widget child;
  final ArtSlot? backgroundArt;

  @override
  Widget build(BuildContext context) {
    return HubBlockScope(
      highlighted: featured && !neutral,
      colored: !neutral || (backgroundArt?.ready ?? false),
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: neutral
              ? HubPalette.blockFill
              : (featured ? HubHue.blue : hue).fill,
          shape: AppShapes.hubBlock,
        ),
        child: ClipRSuperellipse(
          borderRadius: AppRadii.hubBlock,
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              color: pressed ? HubPalette.pressedOverlay : null,
            ),
            child: backgroundArt?.ready == true
                ? Stack(
                    fit: StackFit.passthrough,
                    children: [
                      Positioned.fill(
                        child: HubArtBackdrop(slot: backgroundArt!),
                      ),
                      child,
                    ],
                  )
                : child,
          ),
        ),
      ),
    );
  }
}

/// 枢纽页上的玻璃卡片：白 10% 的底，超椭圆圆角，没有描边，用在不是"功能块"的列表行上（图谱的列表视图）。
/// 传了 [onTap] 就整块可点；[selected] 选中时底更亮（白 22%）。
class HubGlassCard extends StatelessWidget {
  const HubGlassCard({
    super.key,
    required this.child,
    this.onTap,
    this.selected = false,
    this.padding = AppInsets.card,
  });

  final Widget child;
  final VoidCallback? onTap;
  final bool selected;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    Widget card({bool pressed = false}) => DecoratedBox(
      decoration: ShapeDecoration(
        color: pressed
            ? HubPalette.glassStrong
            : selected
            ? HubPalette.selectedFill
            : HubPalette.glassFill,
        shape: AppShapes.card,
      ),
      child: Padding(padding: padding, child: child),
    );
    if (onTap == null) return card();
    return FTappable.static(
      onPress: onTap,
      builder: (context, variants, _) =>
          card(pressed: variants.contains(FTappableVariant.pressed)),
    );
  }
}

/// [HubPanel] 的三种质地。
enum HubPanelStyle {
  /// 一整块玻璃（白 10%）：放一排胶囊的筛选块。
  glass,

  /// 一整块深色玻璃（深靛蓝 55%）：图谱的节点区，里面是后层的画布。
  deep,

  /// 叠在别的东西上面的前层面板：深靛蓝 94%、更小的圆角、柔和的投影——图谱的详情面板。
  overlay,
}

/// 枢纽页上不是"功能块"的大块面板（图谱页的筛选块、节点区、详情面板）：超椭圆圆角、**没有描边**，
/// 里面的内容按形状裁剪。规范见 docs/product/06-hub-style.md 第 3.2、4.3 节。
///
/// 前层面板（[HubPanelStyle.overlay]）的柔和投影用几层实心形状叠出来（不用模糊，
/// docs/tech/performance.md 规则 4），`lite` 档不画。
class HubPanel extends StatelessWidget {
  const HubPanel({
    super.key,
    required this.child,
    this.style = HubPanelStyle.glass,
    this.padding = EdgeInsets.zero,
  });

  final Widget child;
  final HubPanelStyle style;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final overlay = style == HubPanelStyle.overlay;
    final panel = DecoratedBox(
      decoration: ShapeDecoration(
        color: switch (style) {
          HubPanelStyle.glass => HubPalette.glassFill,
          HubPanelStyle.deep => HubPalette.panelFill,
          HubPanelStyle.overlay => HubPalette.overlayFill,
        },
        shape: overlay ? AppShapes.card : AppShapes.panel,
      ),
      child: ClipRSuperellipse(
        borderRadius: overlay ? AppRadii.card : AppRadii.panel,
        child: Padding(padding: padding, child: child),
      ),
    );
    if (!overlay || !context.perfTier.panelShadow) return panel;
    return CustomPaint(
      painter: const _SteppedShadow(
        shape: AppShapes.card,
        color: HubPalette.overlayShadow,
      ),
      child: panel,
    );
  }
}

/// 前层面板的投影：六层实心形状，每层比上一层向外多一点、淡一点，向下偏 12。
/// 近似原来"模糊半径 32、向下偏 12"的高斯投影——每层的透明度是高斯曲线在那一段上的增量。
class _SteppedShadow extends CustomPainter {
  const _SteppedShadow({required this.shape, required this.color});

  final ShapeBorder shape;

  /// 最里面一层叠加后的整体浓度；每层取它的一个比例。
  final Color color;

  /// （向外多少，这一层透明度占 [color] 的比例），由外到内。
  static const _steps = [
    (32.0, .034),
    (26.4, .036),
    (20.8, .060),
    (15.2, .089),
    (9.6, .116),
    (4.0, .115),
  ];
  static const _dy = 12.0;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).shift(const Offset(0, _dy));
    for (final (spread, weight) in _steps) {
      canvas.drawPath(
        shape.getOuterPath(rect.inflate(spread)),
        Paint()..color = color.dimmed(weight),
      );
    }
  }

  @override
  bool shouldRepaint(_SteppedShadow old) =>
      old.shape != shape || old.color != color;
}

/// 彩色块上的进度条：半透明白的底、白色的填充，值变化时平滑填充。
class HubProgressBar extends StatelessWidget {
  const HubProgressBar({super.key, required this.value});

  /// 0～1。
  final double value;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '${(value * 100).round()}%',
      excludeSemantics: true,
      child: SizedBox(
        height: AppSizes.progressBarHeight,
        width: double.infinity,
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: value.clamp(0.0, 1.0)),
          duration: context.motion(AppMotion.slow),
          curve: AppMotion.standard,
          builder: (context, t, _) => DecoratedBox(
            decoration: ShapeDecoration(
              color: context.hubBlockTrack,
              shape: const StadiumBorder(),
            ),
            child: FractionallySizedBox(
              alignment: AlignmentDirectional.centerStart,
              widthFactor: t,
              child: DecoratedBox(
                decoration: ShapeDecoration(
                  color: context.hubBlockText,
                  shape: const StadiumBorder(),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 块的标题行：白色图标 + 标题，排在一行。自己排内容的块用它，和标准块的标题一致。
class HubBlockHeader extends StatelessWidget {
  const HubBlockHeader({
    super.key,
    required this.title,
    this.icon,
    this.maxLines = 1,
    this.large = false,
  });

  final String title;
  final IconData? icon;
  final int maxLines;

  /// 主推块的大标题。
  final bool large;

  @override
  Widget build(BuildContext context) {
    final styles = context.textStyles;
    final text = Text(
      title,
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
      style: (large ? styles.headlineSmall : styles.titleLarge)?.copyWith(
        color: context.hubBlockText,
      ),
    );
    if (icon == null) return text;
    return Row(
      children: [
        _IconBadge(icon: icon!),
        const SizedBox(width: AppSpacing.m),
        Expanded(child: text),
      ],
    );
  }
}

/// 彩色块上的掌握度环：白色的环和字，底圈是半透明的白。
class HubMasteryRing extends StatelessWidget {
  const HubMasteryRing({
    super.key,
    required this.value,
    this.size = AppSizes.masteryRingSmall,
    this.emptyLabel = '—',
  });

  final double? value;
  final double size;
  final String emptyLabel;

  @override
  Widget build(BuildContext context) {
    return MasteryRing(
      value: value,
      size: size,
      emptyLabel: emptyLabel,
      colors: MasteryRingColors(
        fill: context.hubBlockText,
        track: context.hubBlockTrack,
        label: context.hubBlockText,
      ),
    );
  }
}

class _IconBadge extends StatelessWidget {
  const _IconBadge({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Icon(
      AppIcons.filled(icon),
      size: AppIconSizes.l,
      color: context.hubBlockText,
    );
  }
}

/// 说明文字：按剩下的高度决定放几行（最多 [maxLines]），放不下的行直接去掉并加省略号，
/// 免得被半截裁掉。
class _FitText extends StatelessWidget {
  const _FitText(this.text, {required this.style, required this.maxLines});

  final String text;
  final TextStyle? style;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        var lines = maxLines;
        if (constraints.maxHeight.isFinite) {
          final fontSize = style?.fontSize ?? AppFontSizes.bodyMedium;
          final lineHeight =
              MediaQuery.textScalerOf(context).scale(fontSize) *
              (style?.height ?? 1.4);
          if (constraints.maxHeight < lineHeight) {
            return const SizedBox.shrink();
          }
          lines = (constraints.maxHeight / lineHeight).floor().clamp(
            1,
            maxLines,
          );
        }
        return Text(
          text,
          style: style,
          maxLines: lines,
          overflow: TextOverflow.ellipsis,
        );
      },
    );
  }
}

/// 图谱筛选保留紧凑视觉，标准操作胶囊与其他枢纽页一致。
enum HubPillAppearance { standard, graphFilter }

/// 白色半透明胶囊：状态标签高 32，标准操作胶囊高 48。
/// [onTap] 或 [action] 表示操作；图谱外观视觉高 32，触控仍补足 48。
class HubPill extends StatelessWidget {
  const HubPill({
    super.key,
    required this.label,
    this.icon,
    this.trailingIcon,
    this.onTap,
    this.glass = false,
    this.selected = false,
    this.action = false,
    this.appearance = HubPillAppearance.standard,
  });

  final HubPillAppearance appearance;

  final String label;
  final IconData? icon;

  /// 下拉等复用胶囊外观的控件，在文字后追加图标。
  final IconData? trailingIcon;
  final VoidCallback? onTap;

  /// 整块可点时，底部动作也用统一按钮尺寸。
  final bool action;

  /// 选中态（年级、筛选）：玻璃更亮、字加粗；读屏报告"已选中"。
  final bool selected;

  /// 放在背景上（顶带的状态胶囊）：白 10%；默认是块上的白 24% 填充。
  final bool glass;

  @override
  Widget build(BuildContext context) {
    final graphFilter = appearance == HubPillAppearance.graphFilter;
    final actionable = !graphFilter && (action || onTap != null);
    final cardAction = actionable && !glass;
    final foreground = context.hubBlockText;
    final fill = graphFilter ? HubPalette.graphChipFill : context.hubBlockChip;
    Widget pill({bool pressed = false}) => DecoratedBox(
      decoration: ShapeDecoration(
        color: pressed
            ? HubPalette.glassStrong
            : selected
            ? HubPalette.selectedFill
            : (glass ? HubPalette.glassFill : fill),
        shape: AppShapes.pill,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minWidth: cardAction ? context.scaled(AppSizes.hubActionMinWidth) : 0,
          minHeight: actionable
              ? AppSizes.hubActionHeight
              : AppSizes.hubPillHeight,
        ),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: cardAction ? AppSpacing.l : AppSpacing.m,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(
                  !glass && !graphFilter ? AppIcons.filled(icon!) : icon!,
                  size: actionable ? AppIconSizes.s : AppIconSizes.xs,
                  color: foreground,
                ),
                SizedBox(width: actionable ? AppSpacing.s : AppSpacing.xs),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style:
                      (actionable
                              ? context.textStyles.labelLarge
                              : context.textStyles.labelMedium)
                          ?.copyWith(
                            color: foreground,
                            fontWeight: selected || actionable
                                ? FontWeight.w700
                                : null,
                          ),
                ),
              ),
              if (trailingIcon != null) ...[
                SizedBox(width: actionable ? AppSpacing.s : AppSpacing.xs),
                Icon(
                  trailingIcon,
                  size: actionable ? AppIconSizes.s : AppIconSizes.xs,
                  color: foreground,
                ),
              ],
            ],
          ),
        ),
      ),
    );

    if (onTap == null) return pill();
    return AppTouchHeight(
      child: FTappable.static(
        selected: selected,
        semanticsLabel: label,
        excludeSemantics: true,
        onPress: onTap,
        builder: (context, variants, _) =>
            pill(pressed: variants.contains(FTappableVariant.pressed)),
      ),
    );
  }
}

/// 主行动胶囊：白字与白色箭头，高 48；继续可显式保留原浅底配色。
/// **一个枢纽页最多一个**（一屏一个主按钮）；点一下有 `press` 的声音和触感。
class HubActionPill extends StatelessWidget {
  const HubActionPill({
    super.key,
    required this.label,
    this.onPressed,
    this.expand = false,
    this.preserveForeground = false,
  });

  /// Continue actions retain the original light background and blue foreground.
  final bool preserveForeground;

  final String label;

  /// 为空时只是示意（整块已经可点，胶囊不再单独响应）。
  final VoidCallback? onPressed;

  /// 撑满一行；默认只有内容那么宽。
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final light = preserveForeground && context.hubHighlighted;
    final foreground = light ? HubPalette.blockAccent : HubPalette.onAction;
    Widget pill({bool pressed = false}) => DecoratedBox(
      decoration: ShapeDecoration(
        color: light
            ? AppPalette.paperWhite
            : context.hubHighlighted
            ? (pressed ? HubPalette.glassStrong : HubPalette.chipFill)
            : null,
        gradient: context.hubHighlighted
            ? null
            : LinearGradient(
                colors: [
                  HubPalette.actionTop,
                  pressed ? HubPalette.actionTop : HubPalette.actionBottom,
                ],
              ),
        shape: const StadiumBorder(),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: AppSizes.hubActionHeight,
          minWidth: context.scaled(AppSizes.hubActionMinWidth),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.l),
          child: Row(
            mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.textStyles.labelLarge?.copyWith(
                    color: foreground,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.s),
              Icon(
                AppIcons.arrowForward,
                size: AppIconSizes.s,
                color: foreground,
              ),
            ],
          ),
        ),
      ),
    );

    final callback = onPressed;
    if (callback == null) return pill();
    return FTappable(
      behavior: HitTestBehavior.opaque,
      semanticsLabel: label,
      excludeSemantics: true,
      onPress: () {
        context.feedback.fire(FeedbackEvent.press);
        callback();
      },
      builder: (context, variants, _) =>
          pill(pressed: variants.contains(FTappableVariant.pressed)),
    );
  }
}
