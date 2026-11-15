import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../design_system/design_system.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/domain/enums.dart';
import '../data/learning_providers.dart';

/// 科目下拉：练习页顶带和图谱的筛选栏用，两边改的是同一个当前科目（[practiceSubjectProvider]）。
/// 选项是学生年级和更低年级学过的科目（docs/product/features/subjects.md「有哪些科目」）。
class SubjectSelect extends ConsumerWidget {
  const SubjectSelect({super.key, this.graphFilter = false});

  /// 图谱筛选栏的外观（和旁边的年级下拉一样）；默认是枢纽页顶带的玻璃胶囊。
  final bool graphFilter;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final current = ref.watch(practiceSubjectProvider);
    final available = ref.watch(availableSubjectsProvider);
    // 当前科目不在列表里（年级改低了）：仍然列出来，免得下拉找不到当前值
    final subjects = [
      for (final s in Subject.ordered)
        if (s == current || available.contains(s)) s,
    ];
    return AppSelect<Subject>(
      key: const ValueKey('subject-select'),
      label: l10n.subjectSelect,
      value: current,
      items: [
        for (final s in subjects)
          AppSelectItem(value: s, label: l10n.subjectLabel(s)),
      ],
      onChanged: (s) => setPracticeSubject(ref, s),
      triggerBuilder: (context, text, onTap) => HubPill(
        appearance: graphFilter
            ? HubPillAppearance.graphFilter
            : HubPillAppearance.standard,
        glass: !graphFilter,
        label: text,
        // 窄窗口（compact）的顶带要给三个页签留宽：不带下拉箭头，点科目名照样打开
        trailingIcon: graphFilter || !context.windowSize.isCompact
            ? AppIcons.expandMore
            : null,
        onTap: onTap,
      ),
    );
  }
}
