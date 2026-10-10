import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../feedback/app_feedback.dart';
import '../tokens.dart';
import 'hub_block.dart';

/// 主推块：枢纽页最大的一块，整页唯一的行动胶囊所在（"AI 为你选好的下一步"、"待复习"）。
///
/// 排法：顶行（标签 + 右上角的环）→ 标题 → 说明（"为什么"，每条一行）→ 一行小字 → 插图位 → 底部的行动。
/// 按块里可用的高度取舍：放不下的部分直接不放（先去插图，再去小字、说明、环），
/// 最矮（舞台装不下、块保持最小高度）时只剩标签、标题和行动胶囊。
class HubHeroBlock extends StatelessWidget {
  const HubHeroBlock({
    super.key,
    required this.title,
    this.actions,
    this.hue = HubHue.blue,
    this.caption,
    this.tag,
    this.body,
    this.lines = const [],
    this.lineIcon = AppIcons.hint,
    this.meta,
    this.ring,
    this.art,
    this.onTap,
    this.semanticsLabel,
  });

  final HubHue hue;

  /// 最上面的一行小字（"✦ AI 为你选好的下一步"）：AI 推荐的标识；高度不够就不放。
  final String? caption;

  /// 标题上面的标签（`HubPill`）。
  final Widget? tag;
  final String title;

  /// 一段说明（最多 3 行，高度不够就少显示几行）。和 [lines] 二选一。
  final String? body;

  /// 说明（为什么推荐这一组），每条一行；高度不够就少显示几条。
  final List<String> lines;
  final IconData lineIcon;

  /// 标题下面的一行小字（"6 题 · 约 12 分钟 · 预计答对率 64%"）。
  final String? meta;

  /// 右上角的环（`HubMasteryRing`）；块够高才放。
  final Widget? ring;

  /// 插图位（`AssetSlot`）：块够高才放，占满剩下的空间。
  final Widget? art;

  /// 底部的一行：行动胶囊（可以带一个次要胶囊）。没有行动（"今天做完了"）时为空。
  final Widget? actions;

  /// 点整块；行动胶囊没有单独的回调时，点它就是点整块。
  final VoidCallback? onTap;
  final String? semanticsLabel;

  /// 块里面有这么高（乘字号缩放）才放右上角的环。
  static const double _ringMinHeight = 300;

  /// 剩下的空间有这么高（乘字号缩放）才放插图位。
  static const double _artMinHeight = 140;

  @override
  Widget build(BuildContext context) {
    return HubBlock(
      hue: hue,
      featured: true,
      // 主推块是整页的主按钮：点一下有 press 的声音和触感
      onTap: onTap == null
          ? null
          : () {
              context.feedback.fire(FeedbackEvent.press);
              onTap!();
            },
      semanticsLabel: semanticsLabel,
      builder: _body,
    );
  }

  Widget _body(BuildContext context, BoxConstraints inner) {
    final styles = context.textStyles;
    final scaler = MediaQuery.textScalerOf(context);
    double text(double size, double factor) => scaler.scale(size) * factor;

    final titleLine = text(AppFontSizes.headlineSmall, 1.3);
    final lineHeight = text(AppFontSizes.bodyLarge, 1.6) + AppSpacing.xs;

    // 每条"为什么"最多两行，预算也按两行算（没放下的条数直接不放）
    final reasonHeight = lineHeight * 2;
    final metaHeight = text(AppFontSizes.bodyMedium, 1.4) + AppSpacing.xs;

    // 一项一项扣预算：必放的先扣（行动、标题），剩下的再依次分给标签行、小字、说明、插图
    var room = inner.maxHeight - titleLine;
    if (actions != null) room -= AppSizes.hubActionHeight + AppSpacing.m;
    final captionHeight = text(AppFontSizes.labelLarge, 1.4) + AppSpacing.s;
    final showCaption =
        caption != null && room >= captionHeight + AppSizes.hubPillHeight;
    if (showCaption) room -= captionHeight;
    final showRing =
        ring != null && inner.maxHeight >= context.scaled(_ringMinHeight);
    final headerHeight = showRing
        ? AppSizes.masteryRingSmall
        : (tag == null ? 0.0 : AppSizes.hubPillHeight);
    final headerFits = headerHeight > 0 && room >= headerHeight + AppSpacing.m;
    if (headerFits) room -= headerHeight + AppSpacing.m;

    final showMeta = meta != null && room >= metaHeight;
    if (showMeta) room -= metaHeight;

    final shownLines = math.min(
      lines.length,
      math.max(0, (room / reasonHeight).floor()),
    );
    room -= shownLines * reasonHeight;
    final bodyLines = body == null
        ? 0
        : math.min(3, math.max(0, (room / lineHeight).floor()));
    room -= bodyLines * lineHeight;
    final showArt = art != null && room >= context.scaled(_artMinHeight);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showCaption)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.s),
            child: Row(
              children: [
                const Icon(
                  AppIcons.ai,
                  size: AppIconSizes.xs,
                  color: HubPalette.onHubSecondary,
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    caption!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: styles.labelLarge?.copyWith(
                      color: HubPalette.onHubSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (headerFits)
          SizedBox(
            height: headerHeight,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: tag,
                  ),
                ),
                if (showRing) ring!,
              ],
            ),
          ),
        if (headerFits) const SizedBox(height: AppSpacing.m),
        Text(
          title,
          maxLines: room >= titleLine ? 2 : 1,
          overflow: TextOverflow.ellipsis,
          style: styles.headlineSmall?.copyWith(color: HubPalette.onHub),
        ),
        for (final line in lines.take(shownLines))
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.xs),
                  child: Icon(
                    lineIcon,
                    size: AppIconSizes.xs,
                    color: HubPalette.onHubSecondary,
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    line,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: styles.bodyLarge?.copyWith(
                      color: HubPalette.onHubSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (bodyLines > 0)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: Text(
              body!,
              maxLines: bodyLines,
              overflow: TextOverflow.ellipsis,
              style: styles.bodyLarge?.copyWith(
                color: HubPalette.onHubSecondary,
              ),
            ),
          ),
        if (showMeta)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: Text(
              meta!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: styles.labelLarge?.copyWith(
                color: HubPalette.onHubSecondary,
              ),
            ),
          ),
        if (showArt)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.m),
              child: art,
            ),
          )
        else
          const Spacer(),
        ?actions,
      ],
    );
  }
}
