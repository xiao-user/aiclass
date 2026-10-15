import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/analytics/analytics.dart';
import '../../../core/storage/app_database.dart';
import '../../../core/utils/clock.dart';
import '../../../design_system/design_system.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/data/knowledge_catalog.dart';
import '../../../shared/data/learning_memory_access.dart';
import '../../../shared/data/parent_pin_service.dart';
import '../../../shared/data/problem_image_store.dart';
import '../../../shared/data/settings_providers.dart';
import '../../../shared/domain/enums.dart';
import '../../../shared/domain/parent_settings.dart';
import '../../../shared/eye_care/usage_repository.dart';
import '../../learning/learning.dart';
import '../../mistakes/mistakes.dart';
import '../../tutor/tutor.dart';
import '../domain/weekly_report.dart';
import 'parent_gate_controller.dart';

final weeklyReportProvider = FutureProvider.autoDispose<WeeklyReport>((
  ref,
) async {
  final now = ref.read(clockProvider).now();
  final sessions = await ref
      .read(tutorSessionRepositoryProvider)
      .startedSince(now.startOfWeek.addDays(-7));
  final mistakes = await ref.read(mistakeRepositoryProvider).getAll();
  final usage = await ref.read(usageRepositoryProvider).since(now.startOfWeek);
  // 练习和掌握：作答记录（最近的 2000 条够覆盖一周）和现在的学情
  final practice = await ref
      .read(learningRepositoryProvider)
      .recentRecords(limit: 2000);
  final learning = await (await ref.read(learningServiceProvider.future))
      .snapshot();
  return const WeeklyReportBuilder().build(
    now: now,
    sessions: sessions,
    mistakes: mistakes,
    usageByDay: usage,
    practice: practice,
    learning: learning,
  );
});

/// 家长模式：周报 + 设置（docs/product/features/parent.md）。
class ParentDashboardPage extends ConsumerStatefulWidget {
  const ParentDashboardPage({super.key});

  @override
  ConsumerState<ParentDashboardPage> createState() =>
      _ParentDashboardPageState();
}

class _ParentDashboardPageState extends ConsumerState<ParentDashboardPage> {
  @override
  void initState() {
    super.initState();
    ref.read(analyticsProvider).track('parent_report_view');
  }

  void _exit() {
    ref.read(parentGateProvider.notifier).lock();
    context.pop();
  }

  Future<void> _update(
    ParentSettings Function(ParentSettings) change,
    String key,
  ) async {
    await ref.read(parentSettingsProvider.notifier).update(change);
    ref.read(analyticsProvider).track('parent_setting_change', {'key': key});
  }

  Future<void> _changePin() async {
    final l10n = context.l10n;
    final padKey = GlobalKey<PinPadState>();
    String? first;
    String? error;
    final newPin = await showAppDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AppDialog(
          title: first == null ? l10n.pinSetTitle : l10n.pinConfirmTitle,
          content: Center(
            child: PinPad(
              key: padKey,
              errorText: error,
              backspaceLabel: l10n.commonDelete,
              onCompleted: (pin) {
                if (first == null) {
                  setState(() => first = pin);
                  padKey.currentState?.clear();
                } else if (first == pin) {
                  Navigator.pop(context, pin);
                } else {
                  setState(() {
                    first = null;
                    error = l10n.pinMismatch;
                  });
                  padKey.currentState?.clear();
                }
              },
            ),
          ),
          actions: [
            AppButton.text(
              onPressed: () => Navigator.pop(context),
              label: l10n.commonCancel,
            ),
          ],
        ),
      ),
    );
    if (newPin == null) return;
    await ref.read(parentPinServiceProvider).setPin(newPin);
    if (mounted) showAppToast(context, l10n.pinChanged, tone: AppTone.success);
  }

  Future<void> _clearData() async {
    final l10n = context.l10n;
    final ok = await showAppConfirm(
      context: context,
      title: l10n.parentClearDataTitle,
      message: l10n.parentClearDataMessage,
      confirmLabel: l10n.parentClearDataConfirm,
      cancelLabel: l10n.commonCancel,
      destructive: true,
    );
    if (!ok || !mounted) return;
    final memory = ref.read(learningMemoryAccessProvider);
    final database = ref.read(appDatabaseProvider);
    final images = ref.read(problemImageStoreProvider);
    await memory?.forget();
    await database.clearLearningData();
    await images.deleteAll();
    if (!mounted) return;
    ref.invalidate(weeklyReportProvider);
    showAppToast(context, l10n.parentDataCleared, tone: AppTone.success);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final report = ref.watch(weeklyReportProvider);
    final settings = ref.watch(parentSettingsProvider);

    return AppScaffold(
      title: Text(l10n.parentTitle),
      actions: [
        AppButton.text(
          onPressed: _exit,
          icon: AppIcons.logout,
          label: l10n.parentExit,
        ),
      ],
      automaticallyImplyLeading: false,
      body: SingleChildScrollView(
        child: PageBody(
          maxWidth: AppSizes.contentMedium,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionHeader(title: l10n.parentReportTitle),
              switch (report) {
                AsyncData(:final value) => _ReportView(report: value),
                AsyncError(:final error) => ErrorView(
                  message: l10n.errorMessage(error),
                ),
                _ => const SizedBox(height: 200, child: LoadingView()),
              },
              const SizedBox(height: AppSpacing.xxl),
              SectionHeader(title: l10n.parentSettingsTitle),
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _SettingLabel(l10n.parentDailyLimit),
                    Wrap(
                      spacing: AppSpacing.s,
                      runSpacing: AppSpacing.s,
                      children: [
                        for (final minutes in ParentSettings.dailyLimitOptions)
                          AppChip(
                            label: l10n.dailyLimitLabel(minutes),
                            selected: settings.dailyLimitMinutes == minutes,
                            onPressed: () => _update(
                              (s) => s.copyWith(dailyLimitMinutes: minutes),
                              'daily_limit',
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.l),
                    _SettingLabel(l10n.parentBreakInterval),
                    Wrap(
                      spacing: AppSpacing.s,
                      runSpacing: AppSpacing.s,
                      children: [
                        for (final minutes
                            in ParentSettings.breakIntervalOptions)
                          AppChip(
                            label: l10n.minutesValue(minutes),
                            selected: settings.breakIntervalMinutes == minutes,
                            onPressed: () => _update(
                              (s) => s.copyWith(breakIntervalMinutes: minutes),
                              'break_interval',
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.l),
                    _SettingLabel(l10n.parentStrictness),
                    AppSegmented<HintStrictness>(
                      segments: [
                        for (final s in HintStrictness.values)
                          AppSegment(value: s, label: l10n.strictnessLabel(s)),
                      ],
                      selected: settings.hintStrictness,
                      onChanged: (value) => _update(
                        (s) => s.copyWith(hintStrictness: value),
                        'hint_strictness',
                      ),
                    ),
                    const SizedBox(height: AppSpacing.s),
                    Text(
                      l10n.strictnessDescription(settings.hintStrictness),
                      style: context.textStyles.bodyMedium?.copyWith(
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.l),
                    _SettingLabel(l10n.parentDailySetLimit),
                    Wrap(
                      spacing: AppSpacing.s,
                      runSpacing: AppSpacing.s,
                      children: [
                        for (final count in ParentSettings.dailySetLimitOptions)
                          AppChip(
                            label: l10n.dailySetLimitLabel(count),
                            selected: settings.dailySetLimit == count,
                            onPressed: () => _update(
                              (s) => s.copyWith(dailySetLimit: count),
                              'daily_set_limit',
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.s),
                    Text(
                      l10n.parentDailySetLimitHint,
                      style: context.textStyles.bodyMedium?.copyWith(
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.m),
                    AppSwitchTile(
                      flush: true,
                      value: settings.soundAllowed,
                      onChanged: (v) => _update(
                        (s) => s.copyWith(soundAllowed: v),
                        'sound_allowed',
                      ),
                      title: Text(l10n.parentSoundAllowed),
                      subtitle: Text(l10n.parentSoundAllowedDesc),
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: AppSpacing.l),
                      child: AppDivider(),
                    ),
                    AppListTile(
                      flush: true,
                      leading: const Icon(AppIcons.pin),
                      title: Text(l10n.parentChangePin),
                      trailing: const Icon(AppIcons.chevronRight),
                      onTap: _changePin,
                    ),
                    AppListTile(
                      flush: true,
                      leading: Icon(
                        AppIcons.delete,
                        color: context.tone(AppTone.danger).accent,
                      ),
                      title: Text(l10n.parentClearData),
                      subtitle: Text(l10n.parentClearDataSubtitle),
                      onTap: _clearData,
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

class _SettingLabel extends StatelessWidget {
  const _SettingLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.s),
    child: Text(text, style: context.textStyles.titleMedium),
  );
}

/// 一行：图标 + "标题：知识点 A、知识点 B"。
class _PointsLine extends StatelessWidget {
  const _PointsLine({
    required this.icon,
    required this.tone,
    required this.label,
    required this.names,
  });

  final IconData icon;
  final AppTone tone;
  final String label;
  final List<String> names;

  @override
  Widget build(BuildContext context) {
    final colors = context.tone(tone);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: AppIconSizes.s, color: colors.accent),
        const SizedBox(width: AppSpacing.s),
        Expanded(
          child: Text(
            '$label：${names.join('、')}',
            style: context.textStyles.bodyMedium,
          ),
        ),
      ],
    );
  }
}

class _ReportView extends ConsumerWidget {
  const _ReportView({required this.report});

  final WeeklyReport report;

  String _percent(double? rate) =>
      rate == null ? '—' : '${(rate * 100).round()}%';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final catalog = ref.watch(knowledgeCatalogProvider).value;
    String name(String id) => catalog?.nameOf(id) ?? id;

    final stats = [
      StatTile(
        icon: AppIcons.calendar,
        value: '${report.studyDays}',
        label: l10n.parentStatDays,
      ),
      StatTile(
        icon: AppIcons.timer,
        value: '${report.totalMinutes}',
        label: l10n.parentStatMinutes,
      ),
      StatTile(
        icon: AppIcons.learn,
        value: '${report.sessionsCompleted}',
        label: l10n.parentStatSessions,
      ),
      StatTile(
        icon: AppIcons.star,
        value: report.sessionsCompleted == 0
            ? '—'
            : '${report.independentCompleted}/${report.sessionsCompleted}',
        label: l10n.parentStatIndependent,
      ),
      StatTile(
        icon: AppIcons.review,
        value: '${report.reviewsDone}',
        label: l10n.parentStatReviews,
      ),
      // 知识点掌握与错题巩固分别统计。
      StatTile(
        icon: AppIcons.trophy,
        value: '${report.newlyMastered}',
        label: l10n.parentStatMastered,
        tone: AppTone.success,
        highlight: report.newlyMastered > 0,
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth > 700 ? 3 : 2;
            final width =
                (constraints.maxWidth - AppSpacing.m * (columns - 1)) / columns;
            return Wrap(
              spacing: AppSpacing.m,
              runSpacing: AppSpacing.m,
              children: [
                for (final tile in stats) SizedBox(width: width, child: tile),
              ],
            );
          },
        ),
        const SizedBox(height: AppSpacing.l),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.parentPracticeTitle,
                style: context.textStyles.titleMedium,
              ),
              const SizedBox(height: AppSpacing.s),
              Text(
                report.practiceSets == 0
                    ? l10n.parentPracticeNone
                    : l10n.parentPracticeSummary(
                        report.practiceSets,
                        report.practiceAnswered,
                        _percent(report.practiceRate),
                      ),
                style: context.textStyles.bodyLarge,
              ),
              const SizedBox(height: AppSpacing.s),
              Text(
                l10n.parentEvidenceSummary(
                  report.assistedPracticeAnswered,
                  report.consolidatedMistakes,
                ),
                style: context.textStyles.bodyMedium,
              ),
              if (report.masteredPoints.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.m),
                _PointsLine(
                  icon: AppIcons.trophy,
                  tone: AppTone.success,
                  label: l10n.parentMasteredPoints,
                  names: [for (final id in report.masteredPoints) name(id)],
                ),
              ],
              if (report.stuckPoints.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.s),
                _PointsLine(
                  icon: AppIcons.alert,
                  tone: AppTone.corrective,
                  label: l10n.parentStuckPoints,
                  names: [for (final id in report.stuckPoints) name(id)],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.l),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.parentWeakPoints,
                style: context.textStyles.titleMedium,
              ),
              const SizedBox(height: AppSpacing.s),
              if (report.weakPoints.isEmpty)
                Text(l10n.parentNoWeakPoints)
              else
                for (final point in report.weakPoints)
                  AppListTile(
                    flush: true,
                    leading: const Icon(AppIcons.knowledge),
                    title: Text(name(point.knowledgePointId)),
                    trailing: Text(l10n.parentWeakPointCount(point.count)),
                  ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.l),
        AppCard(
          tone: AppTone.brand,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.parentSuggestions,
                style: context.textStyles.titleMedium?.copyWith(
                  color: context.tone(AppTone.brand).onContainer,
                ),
              ),
              for (final suggestion in report.suggestions)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.s),
                  child: Text(
                    switch (suggestion) {
                      FocusOnWeakPoint(:final knowledgePointId) =>
                        l10n.parentSuggestWeakPoint(name(knowledgePointId)),
                      FocusOnStuckPoint(:final knowledgePointId) =>
                        l10n.parentSuggestStuck(name(knowledgePointId)),
                      PraiseIndependence(:final percent) =>
                        l10n.parentSuggestPraise(percent),
                      ReviewBacklog(:final dueCount) =>
                        l10n.parentSuggestBacklog(dueCount),
                      StartUsing() => l10n.parentSuggestStart,
                      KeepGoing() => l10n.parentSuggestKeepGoing,
                    },
                    style: context.textStyles.bodyLarge?.copyWith(
                      color: context.tone(AppTone.brand).onContainer,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
