import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../design_system/design_system.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/domain/enums.dart';
import '../data/learning_providers.dart';

class SubjectSelect extends ConsumerWidget {
  const SubjectSelect({super.key, this.graphFilter = false});

  final bool graphFilter;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final current = ref.watch(practiceSubjectProvider);
    final available = ref.watch(availableSubjectsProvider);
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
        trailingIcon: graphFilter || !context.windowSize.isCompact
            ? AppIcons.expandMore
            : null,
        onTap: onTap,
      ),
    );
  }
}
