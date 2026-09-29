import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../../../core/utils/clock.dart';
import '../../../design_system/design_system.dart';
import '../../../l10n/l10n.dart';
import '../../mistakes/mistakes.dart';
import 'review_providers.dart';

/// 复习主页：今天待复习的数量、未来 7 天的安排、累计掌握数。
class ReviewPage extends ConsumerWidget {
  const ReviewPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final queue = ref.watch(todayReviewQueueProvider);
    final forecast = ref.watch(reviewForecastProvider);
    final all = ref.watch(allMistakesProvider).value ?? const <MistakeEntry>[];
    final mastered = all.where((e) => !e.isActive).length;
    final minutes = (queue.length * secondsPerReviewItem / 60).ceil();
    final now = ref.watch(clockProvider).now();
    final doneTone = queue.isEmpty ? AppTone.success : AppTone.brand;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.reviewTitle)),
      body: SingleChildScrollView(
        child: PageBody(
          maxWidth: AppSizes.contentMedium,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppCard(
                padding: AppInsets.cardRoomy,
                child: Row(
                  children: [
                    Icon(
                      queue.isEmpty
                          ? Icons.task_alt_rounded
                          : Icons.event_repeat_rounded,
                      size: AppIconSizes.xl,
                      color: context.tone(doneTone).accent,
                    ),
                    const SizedBox(width: AppSpacing.xl),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            queue.isEmpty
                                ? l10n.reviewAllDoneTitle
                                : l10n.reviewTodayCount(queue.length),
                            style: context.textStyles.headlineSmall,
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            queue.isEmpty
                                ? l10n.reviewAllDoneMessage
                                : l10n.reviewEstimate(minutes),
                            style: context.textStyles.bodyLarge?.copyWith(
                              color: context.colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (queue.isNotEmpty)
                      AppButton.primary(
                        onPressed: () => context.push(AppRoutes.reviewSession),
                        icon: Icons.play_arrow_rounded,
                        label: l10n.reviewStart,
                      ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              SectionHeader(title: l10n.reviewForecastTitle),
              AppCard(
                child: _Forecast(counts: forecast, today: now),
              ),
              const SizedBox(height: AppSpacing.xl),
              Row(
                children: [
                  Expanded(
                    child: StatTile(
                      icon: Icons.emoji_events_outlined,
                      value: '$mastered',
                      label: l10n.reviewMasteredTotal,
                      tone: AppTone.success,
                      highlight: mastered > 0,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.l),
                  Expanded(
                    child: StatTile(
                      icon: Icons.menu_book_outlined,
                      value: '${all.length - mastered}',
                      label: l10n.reviewActiveTotal,
                    ),
                  ),
                ],
              ),
              // 北极星指标"真正掌握的知识点数"：已掌握占全部错题的比例
              if (all.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.l),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.reviewMasteredShare(mastered, all.length),
                        style: context.textStyles.titleSmall,
                      ),
                      const SizedBox(height: AppSpacing.s),
                      AppProgressBar(
                        value: mastered / all.length,
                        tone: AppTone.success,
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.xl),
              AppCard(
                tone: AppTone.neutral,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.psychology_outlined),
                    const SizedBox(width: AppSpacing.m),
                    Expanded(
                      child: Text(
                        l10n.reviewExplanation,
                        style: context.textStyles.bodyMedium,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Forecast extends StatelessWidget {
  const _Forecast({required this.counts, required this.today});

  final List<int> counts;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final maxCount = counts.fold<int>(1, (m, c) => c > m ? c : m);
    return SizedBox(
      height: 160,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < counts.length; i++)
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text('${counts[i]}', style: context.textStyles.labelLarge),
                  const SizedBox(height: AppSpacing.xs),
                  AnimatedContainer(
                    duration: context.motion(AppMotion.normal),
                    curve: AppMotion.standard,
                    width: 28,
                    height: 90 * counts[i] / maxCount + 4,
                    decoration: BoxDecoration(
                      color: i == 0
                          ? context.colors.primary
                          : context.colors.primaryContainer,
                      borderRadius: AppRadii.control,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.s),
                  Text(
                    l10n.forecastDayLabel(i, today.add(Duration(days: i))),
                    style: context.textStyles.labelMedium,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
