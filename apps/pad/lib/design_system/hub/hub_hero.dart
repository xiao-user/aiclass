import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../feedback/app_feedback.dart';
import '../tokens.dart';
import 'art_slot.dart';
import 'hub_block.dart';
import 'hub_block_scope.dart';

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
    this.backgroundArt,
    this.onTap,
    this.semanticsLabel,
  });

  final HubHue hue;

  final String? caption;

  final Widget? tag;
  final String title;

  final String? body;

  final List<String> lines;
  final IconData lineIcon;

  final String? meta;

  final Widget? ring;

  final Widget? art;
  final ArtSlot? backgroundArt;

  final Widget? actions;

  final VoidCallback? onTap;
  final String? semanticsLabel;

  static const double _ringMinHeight = 300;

  static const double _artMinHeight = 140;

  @override
  Widget build(BuildContext context) {
    return HubBlock(
      hue: hue,
      featured: true,
      backgroundArt: backgroundArt,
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

    final reasonHeight = lineHeight * 2;
    final metaHeight = text(AppFontSizes.bodyMedium, 1.4) + AppSpacing.xs;

    var room = inner.maxHeight - titleLine;
    if (actions != null) room -= AppSizes.hubActionHeight + AppSpacing.m;
    final captionHeight = text(AppFontSizes.labelLarge, 1.4) + AppSpacing.s;
    final showCaption =
        caption != null && room >= captionHeight + AppSizes.hubPillHeight;
    if (showCaption) room -= captionHeight;
    final showRing =
        ring != null && inner.maxHeight >= context.scaled(_ringMinHeight);
    final tagHeight = tag is HubPill && (tag as HubPill).action
        ? AppSizes.hubActionHeight
        : AppSizes.hubPillHeight;
    final headerHeight = showRing
        ? AppSizes.masteryRingSmall
        : (tag == null ? 0.0 : tagHeight);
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
    final showArt =
        AssetSlot.available(art) && room >= context.scaled(_artMinHeight);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showCaption)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.s),
            child: Row(
              children: [
                Icon(
                  AppIcons.filled(AppIcons.ai),
                  size: AppIconSizes.xs,
                  color: context.hubBlockSecondary,
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    caption!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: styles.labelLarge?.copyWith(
                      color: context.hubBlockSecondary,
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
        if (showArt)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.m),
              child: art,
            ),
          )
        else
          const Spacer(),
        Text(
          title,
          maxLines: room >= titleLine ? 2 : 1,
          overflow: TextOverflow.ellipsis,
          style: styles.headlineSmall?.copyWith(color: context.hubBlockText),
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
                    AppIcons.filled(lineIcon),
                    size: AppIconSizes.xs,
                    color: context.hubBlockSecondary,
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    line,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: styles.bodyLarge?.copyWith(
                      color: context.hubBlockSecondary,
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
                color: context.hubBlockSecondary,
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
                color: context.hubBlockSecondary,
              ),
            ),
          ),
        if (actions != null) const SizedBox(height: AppSpacing.m),
        ?actions,
      ],
    );
  }
}
