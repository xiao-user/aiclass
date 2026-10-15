import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../../../core/utils/clock.dart';
import '../../../design_system/design_system.dart';
import '../../../l10n/l10n.dart';
import '../../mistakes/mistakes.dart';
import 'review_providers.dart';

/// 错题复习的枢纽页内容（练习页的「错题复习」页签）：今天待复习的数量、未来 7 天的安排、
/// 累计掌握数。一屏装得下，不滚动；点「开始复习」进入复习（功能区）。
class ReviewHub extends ConsumerWidget {
  const ReviewHub({super.key, this.sessionRoute = AppRoutes.reviewSession});

  /// 「开始复习」去哪里。
  final String sessionRoute;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final queue = ref.watch(todayReviewQueueProvider);
    final forecast = ref.watch(reviewForecastProvider);
    final all = ref.watch(allMistakesProvider).value ?? const <MistakeEntry>[];
    final mastered = all.where((e) => !e.isActive).length;
    final minutes = (queue.length * secondsPerReviewItem / 60).ceil();
    final now = ref.watch(clockProvider).now();
    final done = queue.isEmpty;

    return HubMosaic(
      hero: HubHeroBlock(
        hue: done ? HubHue.emerald : HubHue.amber,
        tag: HubPill(
          icon: done ? AppIcons.done : AppIcons.review,
          label: l10n.practiceReviewCardTitle,
        ),
        title: done
            ? l10n.reviewAllDoneTitle
            : l10n.reviewTodayCount(queue.length),
        body: done ? l10n.reviewAllDoneMessage : l10n.reviewEstimate(minutes),
        art: const AssetSlot(ArtSlots.homeReview),
        semanticsLabel: done
            ? l10n.reviewAllDoneTitle
            : '${l10n.reviewTodayCount(queue.length)}，${l10n.reviewStart}',
        onTap: done ? null : () => context.push(sessionRoute),
        actions: done ? null : HubActionPill(label: l10n.reviewStart),
      ),
      blocks: [
        HubBlock(
          hue: HubHue.indigo,
          builder: (context, inner) => _Forecast(
            counts: forecast,
            today: now,
            title: l10n.reviewForecastTitle,
            dayLabel: l10n.forecastDayLabel,
          ),
        ),
        _StatBlock(
          hue: HubHue.emerald,
          icon: AppIcons.trophy,
          label: l10n.reviewMasteredTotal,
          value: mastered,
        ),
        _StatBlock(
          hue: HubHue.coral,
          icon: AppIcons.mistakes,
          label: l10n.reviewActiveTotal,
          value: all.length - mastered,
        ),
        if (all.isNotEmpty)
          HubBlock(
            hue: HubHue.cyan,
            builder: (context, inner) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.reviewMasteredShare(mastered, all.length),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: context.textStyles.titleMedium?.copyWith(
                    color: HubPalette.onHub,
                  ),
                ),
                const Spacer(),
                HubProgressBar(value: mastered / all.length),
              ],
            ),
          ),
        HubBlock(
          hue: HubHue.violet,
          icon: AppIcons.thinking,
          subtitle: l10n.reviewExplanation,
          subtitleMaxLines: 5,
        ),
      ],
    );
  }
}

/// 一个数字的块：图标 + 说明 + 大数字。
class _StatBlock extends StatelessWidget {
  const _StatBlock({
    required this.hue,
    required this.icon,
    required this.label,
    required this.value,
  });

  final HubHue hue;
  final IconData icon;
  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    return HubBlock(
      hue: hue,
      semanticsLabel: '$label，$value',
      builder: (context, inner) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          HubBlockHeader(icon: icon, title: label),
          const Spacer(),
          Text(
            '$value',
            style: context.textStyles.displaySmall?.copyWith(
              color: HubPalette.onHub,
            ),
          ),
        ],
      ),
    );
  }
}

/// 未来 7 天每天有多少道要复习：今天是白色柱，其余是半透明白。
class _Forecast extends StatelessWidget {
  const _Forecast({
    required this.counts,
    required this.today,
    required this.title,
    required this.dayLabel,
  });

  final List<int> counts;
  final DateTime today;
  final String title;
  final String Function(int index, DateTime date) dayLabel;

  @override
  Widget build(BuildContext context) {
    final maxCount = counts.fold<int>(1, (m, c) => c > m ? c : m);
    final styles = context.textStyles;
    final scaler = MediaQuery.textScalerOf(context);
    // 数字和日期各占一行：柱子用剩下的高度
    final labels =
        scaler.scale(AppFontSizes.labelLarge) * 1.5 +
        scaler.scale(AppFontSizes.labelMedium) * 1.5 +
        2 * AppSpacing.xs;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        HubBlockHeader(icon: AppIcons.calendar, title: title),
        const SizedBox(height: AppSpacing.s),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final room = (constraints.maxHeight - labels - AppSpacing.xs)
                  .clamp(0.0, double.infinity);
              return Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var i = 0; i < counts.length; i++)
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Text(
                            '${counts[i]}',
                            style: styles.labelLarge?.copyWith(
                              color: HubPalette.onHub,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          AnimatedContainer(
                            duration: context.motion(AppMotion.normal),
                            curve: AppMotion.standard,
                            width: AppSpacing.l,
                            height: room * counts[i] / maxCount + AppSpacing.xs,
                            decoration: ShapeDecoration(
                              color: i == 0
                                  ? HubPalette.onHub
                                  : HubPalette.onHubMuted,
                              shape: AppShapes.control,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            dayLabel(i, today.add(Duration(days: i))),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: styles.labelMedium?.copyWith(
                              color: HubPalette.onHubSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}
