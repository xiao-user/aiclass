import 'package:flutter/widgets.dart';

import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';
import '../../../learning/learning.dart';
import '../../domain/practice_session.dart';
import '../practice_labels.dart';

/// 一组做完的小结：成绩、掌握度变化（进度环弹簧式填充）、最需要加油的、下一步。
///
/// 彩纸只在这一组大体做对了、或者有知识点真正稳下来的时候出现；0 分也放彩纸是敷衍。
class PracticeResultView extends StatelessWidget {
  const PracticeResultView({
    super.key,
    required this.result,
    required this.nameOf,
    required this.onAgain,
    required this.onGraph,
    required this.onPracticeWeak,
    required this.onDone,
    this.skillName,
    this.quotaLimit,
  });

  final PracticeResult result;
  final String Function(String id) nameOf;

  /// 「练这个细则」的组里细则的名字（小结里多一行说明这一组有几题直接练它）；别的组是 null。
  final String? skillName;
  final VoidCallback onAgain;
  final VoidCallback onGraph;
  final VoidCallback onPracticeWeak;
  final VoidCallback onDone;

  /// 家长设的"每天最多练几组"，并且今天已经做满了：不再给「再来一组」「练这个」，「完成」是主按钮。
  /// 没做满（或不限）时为 null。
  final int? quotaLimit;

  bool get _quotaReached => quotaLimit != null;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final session = result.session;
    final celebrate =
        session.size > 0 &&
        (session.correct * 2 >= session.size || result.promoted.isNotEmpty);
    final minutes = (session.duration.inSeconds / 60).ceil().clamp(1, 999);
    final changes = [
      for (final c in result.changes)
        if (c.notable) c,
    ].take(5).toList();
    final weak = result.weakKp;
    // 逐题模式的一组提前结束了：说一句为什么（做满了不用说）
    final stopLine = l10n.practiceStopLabel(result.stop);

    // 成绩：环 + 标题 + 副标题
    final headline = <Widget>[
      Center(
        child: PopIn(
          child: MasteryRing(
            value: session.size == 0 ? 0 : session.correct / session.size,
            size: AppSizes.masteryRingLarge,
            tone: result.perfect ? AppTone.success : AppTone.brand,
            child: Text(
              '${session.correct}/${session.size}',
              style: context.textStyles.headlineMedium,
            ),
          ),
        ),
      ),
      const SizedBox(height: AppSpacing.l),
      Text(
        result.perfect
            ? l10n.practiceResultPerfect(session.size)
            : l10n.practiceResultTitle(session.correct, session.size),
        style: context.textStyles.headlineSmall,
        textAlign: TextAlign.center,
      ),
      const SizedBox(height: AppSpacing.xs),
      Text(
        l10n.practiceResultSubtitle(session.independent, minutes),
        style: context.textStyles.bodyLarge?.copyWith(
          color: context.colors.onSurfaceVariant,
        ),
        textAlign: TextAlign.center,
      ),
      if (skillName != null) ...[
        const SizedBox(height: AppSpacing.xs),
        Text(
          result.plan.skillMatched >= session.size
              ? l10n.practiceSkillResultAll(session.size, skillName!)
              : l10n.practiceSkillResultPart(
                  result.plan.skillMatched,
                  skillName!,
                ),
          style: context.textStyles.bodyMedium?.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
          textAlign: TextAlign.center,
        ),
      ],
      if (stopLine != null) ...[
        const SizedBox(height: AppSpacing.xs),
        Text(
          stopLine,
          style: context.textStyles.bodyMedium?.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
          textAlign: TextAlign.center,
        ),
      ],
    ];

    // 细节：掌握度变化、最需要加油的、错题、休息提醒
    final details = <Widget>[
      if (changes.isNotEmpty) ...[
        SectionHeader(title: l10n.practiceResultChanges),
        for (var i = 0; i < changes.length; i++) ...[
          if (i > 0) const SizedBox(height: AppSpacing.s),
          StaggerIn(
            index: i,
            child: _ChangeRow(
              change: changes[i],
              name: nameOf(changes[i].kpId),
            ),
          ),
        ],
      ],
      if (weak != null) ...[
        const SizedBox(height: AppSpacing.xl),
        AppCard(
          tone: AppTone.corrective,
          padding: AppInsets.cardRoomy,
          child: Row(
            children: [
              const Icon(AppIcons.route),
              const SizedBox(width: AppSpacing.m),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${l10n.practiceResultWeakTitle}：${nameOf(weak)}',
                      style: context.textStyles.titleMedium,
                    ),
                    Text(
                      l10n.practiceResultWeakReason(
                        session.answers
                            .where(
                              (a) =>
                                  a.outcome == PracticeOutcome.wrong &&
                                  a.kpIds.firstOrNull == weak,
                            )
                            .length,
                      ),
                      style: context.textStyles.bodyMedium,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.m),
              if (!_quotaReached)
                AppButton.secondary(
                  label: l10n.practiceResultPracticeThis,
                  onPressed: onPracticeWeak,
                ),
            ],
          ),
        ),
      ],
      if (result.mistakesAdded > 0) ...[
        const SizedBox(height: AppSpacing.l),
        Text(
          l10n.practiceResultMistakes(result.mistakesAdded),
          style: context.textStyles.bodyMedium?.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
          textAlign: TextAlign.center,
        ),
      ],
      if (quotaLimit != null) ...[
        const SizedBox(height: AppSpacing.l),
        AppCallout(
          tone: AppTone.success,
          icon: AppIcons.done,
          message:
              '${l10n.practiceQuotaTitle(quotaLimit!)}。${l10n.practiceQuotaBody}',
        ),
      ],
      if (result.shouldRest) ...[
        const SizedBox(height: AppSpacing.l),
        AppCallout(
          tone: AppTone.hint,
          icon: AppIcons.rest,
          message: l10n.practiceRestSuggestion,
        ),
      ],
    ];

    // 下一步固定在底部，最后一个始终是主行动。
    final actions = <Widget>[
      if (!_quotaReached)
        AppButton.text(label: l10n.practiceResultDone, onPressed: onDone),
      AppButton.outline(
        label: l10n.practiceResultGraph,
        icon: AppIcons.knowledge,
        onPressed: onGraph,
      ),
      if (_quotaReached)
        AppButton.primary(label: l10n.practiceResultDone, onPressed: onDone)
      else
        AppButton.primary(
          label: l10n.practiceResultAgain,
          icon: AppIcons.arrowForward,
          onPressed: onAgain,
        ),
    ];
    final score = AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ...headline,
          const SizedBox(height: AppSpacing.xl),
          Text(
            l10n.practiceQuestionResults,
            style: context.textStyles.titleSmall,
          ),
          const SizedBox(height: AppSpacing.m),
          Wrap(
            spacing: AppSpacing.s,
            runSpacing: AppSpacing.s,
            children: [
              for (var i = 0; i < session.answers.length; i++)
                _QuestionResult(
                  index: i + 1,
                  outcome: session.answers[i].outcome,
                ),
            ],
          ),
        ],
      ),
    );

    final Widget content;
    if (context.windowSize.atLeastExpanded) {
      // 横屏：左边成绩和下一步（按钮始终看得见），右边掌握度变化
      content = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: AppSizes.practiceResultSideWidth, child: score),
          const SizedBox(width: AppSpacing.l),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: details,
            ),
          ),
        ],
      );
    } else {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          score,
          const SizedBox(height: AppSpacing.xl),
          ...details,
        ],
      );
    }

    return Column(
      children: [
        Expanded(
          child: Stack(
            children: [
              SingleChildScrollView(
                child: PageBody(
                  maxWidth: double.infinity,
                  padding: const EdgeInsets.all(AppSpacing.l),
                  child: content,
                ),
              ),
              if (celebrate)
                const Positioned.fill(
                  child: ConfettiBurst(origin: Alignment(0, -0.5)),
                ),
            ],
          ),
        ),
        AppBottomPanel(
          padding: const EdgeInsets.all(AppSpacing.l),
          child: Center(
            heightFactor: 1,
            child: SizedBox(
              width: double.infinity,
              child: Wrap(
                spacing: AppSpacing.m,
                runSpacing: AppSpacing.s,
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: actions,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ChangeRow extends StatelessWidget {
  const _ChangeRow({required this.change, required this.name});

  final MasteryChange change;
  final String name;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final status = change.statusAfter;
    final delta = (change.delta * 100).round();
    return AppCard(
      child: Row(
        children: [
          MasteryRing(
            value: change.after,
            from: change.before,
            size: AppSizes.masteryRingSmall,
            tone: status.tone,
          ),
          const SizedBox(width: AppSpacing.l),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: context.textStyles.titleMedium),
                const SizedBox(height: AppSpacing.xs),
                Wrap(
                  spacing: AppSpacing.s,
                  runSpacing: AppSpacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (change.isNew)
                      TagChip(
                        label: l10n.practiceResultNew,
                        tone: AppTone.brand,
                      )
                    else if (delta != 0)
                      Text(
                        delta > 0 ? '+$delta%' : '$delta%',
                        style: context.textStyles.labelLarge?.copyWith(
                          color: delta > 0
                              ? context.tone(AppTone.success).onContainer
                              : context.tone(AppTone.corrective).onContainer,
                        ),
                      ),
                    if (change.statusChanged)
                      PopIn(
                        delay: const Duration(milliseconds: 300),
                        child: TagChip(
                          label: l10n.practiceResultStatusChange(
                            l10n.kpStatusLabel(change.statusBefore),
                            l10n.kpStatusLabel(change.statusAfter),
                          ),
                          icon: status.icon,
                          tone: status.tone,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _QuestionResult extends StatelessWidget {
  const _QuestionResult({required this.index, required this.outcome});

  final int index;
  final PracticeOutcome outcome;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final (tone, icon, label) = switch (outcome) {
      PracticeOutcome.independent => (
        AppTone.success,
        AppIcons.check,
        l10n.practiceOutcomeIndependent,
      ),
      PracticeOutcome.helped => (
        AppTone.hint,
        AppIcons.hint,
        l10n.practiceOutcomeHelped,
      ),
      PracticeOutcome.tutored => (
        AppTone.hint,
        AppIcons.ai,
        l10n.practiceOutcomeTutored,
      ),
      PracticeOutcome.wrong => (
        AppTone.corrective,
        AppIcons.corrective,
        l10n.practiceOutcomeWrong,
      ),
      PracticeOutcome.skipped => (
        AppTone.neutral,
        AppIcons.arrowForward,
        l10n.practiceOutcomeSkipped,
      ),
    };
    final colors = context.tone(tone);
    return Semantics(
      label: '${l10n.practiceKpProblemTitle(index)}，$label',
      excludeSemantics: true,
      child: Container(
        width: context.scaled(AppSizes.practiceResultItemWidth),
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.s),
        decoration: ShapeDecoration(
          color: colors.container,
          shape: AppShapes.control,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '$index',
              style: context.textStyles.labelLarge?.copyWith(
                color: colors.onContainer,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Icon(icon, size: AppIconSizes.s, color: colors.onContainer),
          ],
        ),
      ),
    );
  }
}
