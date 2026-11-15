import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';
import '../../../../shared/data/skill_catalog.dart';
import '../../../../shared/domain/skill.dart';
import '../../../learning/learning.dart';

/// 图谱详情里的"本章的知识点"：一个章级知识点下面的细分知识点，每个带一句话说明、常见易错、
/// 一个例子、先学和易混。只是信息，不显示掌握度（学情按章级知识点记）。内容是 AI 整理的，带"AI 生成"标识。
class SkillSection extends ConsumerWidget {
  const SkillSection({super.key, required this.kpId});

  final String kpId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalog = ref.watch(skillCatalogProvider).value;
    final skills = catalog?.ofKp(kpId) ?? const <Skill>[];
    if (catalog == null || skills.isEmpty) return const SizedBox.shrink();
    final l10n = context.l10n;
    final kpName = ref.watch(kpNameProvider);
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.graphSkillsTitle(skills.length),
                  style: context.textStyles.titleMedium,
                ),
              ),
              // 别的科目只有教材目录里的标题，没有 AI 写的说明
              if (skills.any((s) => s.definition.isNotEmpty))
                AiBadge(label: l10n.aiGeneratedLabel),
            ],
          ),
          const SizedBox(height: AppSpacing.s),
          for (final skill in skills)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.s),
              child: _SkillCard(skill: skill, catalog: catalog, kpName: kpName),
            ),
        ],
      ),
    );
  }
}

class _SkillCard extends StatelessWidget {
  const _SkillCard({
    required this.skill,
    required this.catalog,
    required this.kpName,
  });

  final Skill skill;
  final SkillCatalog catalog;
  final String Function(String) kpName;

  /// 同一章里的只写名字；别的章里的带上章名，例如"勾股定理的简单应用（勾股定理）"。
  String _label(String id) {
    final other = catalog.byId(id);
    if (other == null) return id;
    return other.kpId == skill.kpId
        ? other.name
        : '${other.name}（${kpName(other.kpId)}）';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final secondary = context.textStyles.bodySmall?.copyWith(
      color: context.colors.onSurfaceVariant,
    );
    // 已经写在"先学"里的，不再重复写成"易混"
    final confused = catalog
        .confusedWith(skill.id)
        .where((id) => !skill.requires.contains(id))
        .toList();
    final notes = <String>[
      if (skill.pitfalls.isNotEmpty)
        l10n.graphSkillPitfalls(skill.pitfalls.join('；')),
      if (skill.examples.isNotEmpty)
        l10n.graphSkillExample(skill.examples.first),
      if (skill.requires.isNotEmpty)
        l10n.graphSkillRequires(skill.requires.map(_label).join('、')),
      if (confused.isNotEmpty)
        l10n.graphSkillConfused(confused.map(_label).join('、')),
    ];
    return AppCard(
      padding: AppInsets.callout,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(skill.name, style: context.textStyles.titleSmall),
          if (skill.definition.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(skill.definition, style: context.textStyles.bodyMedium),
          ],
          for (final note in notes) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(note, style: secondary),
          ],
        ],
      ),
    );
  }
}
