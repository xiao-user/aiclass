import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router/app_routes.dart';
import '../../../../core/analytics/analytics.dart';
import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';
import '../../../../shared/data/skill_catalog.dart';
import '../../../../shared/domain/skill.dart';
import '../../../learning/learning.dart';
import '../../../practice/practice.dart';

/// 一个细分知识点的详情：名称、一句话说明、先学、学了它之后能学（别的章的标章名）、常见易错、例子、容易混淆、所在章。
/// 横屏在右侧，竖屏在底部面板里。内容是 AI 整理的，带「AI 生成」标识；掌握度按章记，这里只显示所在章的状态。
class SkillDetailPanel extends ConsumerWidget {
  const SkillDetailPanel({
    super.key,
    required this.skill,
    required this.catalog,
    required this.snapshot,
    required this.onSelect,
    required this.onClose,
    this.pinActions = false,
  });

  final Skill skill;
  final SkillCatalog catalog;
  final LearningSnapshot? snapshot;

  /// 点先学、后学、易混、所在章：选中那个（细则 id 或章级知识点 id）。
  final ValueChanged<String> onSelect;
  final VoidCallback onClose;

  /// true：详情在上面滚动，按钮钉在底部（横屏右边的面板）；false：全部排成一列（底部面板里，外面套滚动）。
  final bool pinActions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final kpName = ref.watch(kpNameProvider);
    final status = snapshot?.statusOf(skill.kpId) ?? KpStatus.notStarted;
    final requiredBy = catalog.requiredBy(skill.id);
    final confused = catalog
        .confusedWith(skill.id)
        .where((id) => !skill.requires.contains(id))
        .toList();

    Widget section(String title, Widget child) => Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: context.textStyles.titleMedium),
          const SizedBox(height: AppSpacing.s),
          child,
        ],
      ),
    );

    // 别的章里的细则，写上是哪一章
    String? foreignChapter(String id) {
      final kpId = catalog.byId(id)?.kpId;
      return kpId == null || kpId == skill.kpId ? null : kpName(kpId);
    }

    Widget chips(List<String> ids) => Wrap(
      spacing: AppSpacing.s,
      runSpacing: AppSpacing.s,
      children: [
        for (final id in ids)
          AppChip(
            label: foreignChapter(id) == null
                ? catalog.nameOf(id)
                : l10n.graphSkillWithChapter(
                    catalog.nameOf(id),
                    foreignChapter(id)!,
                  ),
            onPressed: () => onSelect(id),
          ),
      ],
    );

    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(skill.name, style: context.textStyles.titleLarge),
                  const SizedBox(height: AppSpacing.s),
                  AiBadge(label: l10n.aiGeneratedLabel),
                ],
              ),
            ),
            AppIconButton(
              tooltip: l10n.graphPanelClose,
              icon: AppIcons.close,
              onPressed: onClose,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.l),
        Text(skill.definition, style: context.textStyles.bodyLarge),
        if (skill.requires.isNotEmpty)
          section(
            l10n.graphSkillSectionRequires,
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final id in skill.requires)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.s),
                    child: _RelatedRow(
                      name: catalog.nameOf(id),
                      chapter: foreignChapter(id),
                      onTap: () => onSelect(id),
                    ),
                  ),
              ],
            ),
          ),
        if (requiredBy.isNotEmpty)
          section(l10n.graphSkillSectionRequiredBy, chips(requiredBy)),
        if (skill.pitfalls.isNotEmpty)
          section(
            l10n.graphSkillSectionPitfalls,
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final text in skill.pitfalls)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                    child: Text(
                      '· $text',
                      style: context.textStyles.bodyMedium,
                    ),
                  ),
              ],
            ),
          ),
        if (skill.examples.isNotEmpty)
          section(
            l10n.graphSkillSectionExamples,
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final text in skill.examples)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                    child: Text(text, style: context.textStyles.bodyMedium),
                  ),
              ],
            ),
          ),
        if (confused.isNotEmpty)
          section(l10n.graphSkillSectionConfused, chips(confused)),
        const SizedBox(height: AppSpacing.xl),
        // 所在章：掌握度按章记，点一下回到章级详情
        AppCard(
          onTap: () => onSelect(skill.kpId),
          padding: AppInsets.callout,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  l10n.graphSkillChapter(kpName(skill.kpId)),
                  style: context.textStyles.bodyLarge,
                ),
              ),
              TagChip(
                label: l10n.graphChapterStatus(l10n.kpStatusLabel(status)),
                icon: AppIcons.filled(status.icon),
                tone: status.tone,
              ),
            ],
          ),
        ),
      ],
    );

    final actions = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 主按钮练这个细则（题库按细则打了标：先练标着它的题，不够用这一章的题补）；次按钮是整章
        AppButton.primary(
          label: l10n.graphSkillPractice,
          onPressed: () {
            ref.read(analyticsProvider).track('graph_skill_practice', {
              'skill_id': skill.id,
            });
            unawaited(startSkillPractice(context, ref, skill));
          },
        ),
        const SizedBox(height: AppSpacing.s),
        AppButton.outline(
          label: l10n.graphSkillPracticeChapter,
          onPressed: () => startKpPractice(context, ref, skill.kpId),
        ),
        const SizedBox(height: AppSpacing.xs),
        AppButton.text(
          label: l10n.graphPanelOpenChapter,
          onPressed: () => context.push(AppRoutes.practiceKp(skill.kpId)),
        ),
      ],
    );

    if (pinActions) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: SingleChildScrollView(child: details)),
          const SizedBox(height: AppSpacing.l),
          actions,
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        details,
        const SizedBox(height: AppSpacing.xl),
        actions,
      ],
    );
  }
}

class _RelatedRow extends StatelessWidget {
  const _RelatedRow({
    required this.name,
    required this.chapter,
    required this.onTap,
  });

  final String name;
  final String? chapter;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      padding: AppInsets.callout,
      child: Row(
        children: [
          Expanded(child: Text(name, style: context.textStyles.bodyLarge)),
          if (chapter != null)
            Text(
              chapter!,
              style: context.textStyles.bodySmall?.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }
}
