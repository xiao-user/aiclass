import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../../../core/utils/clock.dart';
import '../../../design_system/design_system.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/domain/enums.dart';
import '../data/mistake_providers.dart';
import '../domain/mistake_shelf.dart';
import 'mistake_book_controller.dart';

/// 全部错题的科目目录，计数随错题数据库实时更新。
/// 书上除了题数，有到期的还多一行「N 道待复习」；第一次显示停在上次打开的科目，
/// 没有就停在待复习最多的那一科（docs/design/mistake-bookshelf.md）。
class MistakeSubjectsPage extends ConsumerWidget {
  const MistakeSubjectsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(allMistakesProvider);
    final l10n = context.l10n;
    return AppScaffold(
      title: Text(l10n.mistakesHubAll),
      body: all.when(
        loading: () => const LoadingView(),
        error: (error, _) => ErrorView(message: l10n.errorMessage(error)),
        data: (entries) {
          final summaries = summarizeSubjects(
            entries,
            ref.watch(clockProvider).now(),
          );
          // 书列相对全页视觉居中，不因上方标题栏而整体偏下。
          return Padding(
            padding: const EdgeInsets.only(bottom: AppScaffold.headerHeight),
            child: AppBookShelf(
              books: [
                for (final (subject, color) in _subjects)
                  AppShelfBook(
                    id: subject.name,
                    title: l10n.subjectLabel(subject),
                    subtitle: l10n.parentWeakPointCount(
                      summaries[subject]!.total,
                    ),
                    note: summaries[subject]!.due > 0
                        ? l10n.mistakesShelfDue(summaries[subject]!.due)
                        : null,
                    color: color,
                  ),
              ],
              initialIndex: initialShelfIndex(
                order: [for (final (subject, _) in _subjects) subject],
                summaries: summaries,
                // 只在书列第一次显示时用到，不订阅（打开某科时它会变，不该让目录重建）
                lastOpened: ref.read(lastOpenedSubjectProvider),
              ),
              focusHint: l10n.mistakesShelfFocusHint,
              positionLabel: l10n.mistakesShelfPosition,
              onOpen: (index) async {
                final subject = _subjects[index].$1;
                ref.read(lastOpenedSubjectProvider.notifier).set(subject);
                ref.read(mistakeFilterProvider.notifier).reset();
                await context.push<void>(
                  AppRoutes.mistakesForSubject(subject.name),
                );
              },
            ),
          );
        },
      ),
    );
  }

  /// 初中九科（[Subject.ordered] 的顺序），书的颜色五种轮着用，相邻的两本不同色。
  static const _subjects = [
    (Subject.math, AppBookColor.green),
    (Subject.chinese, AppBookColor.orange),
    (Subject.english, AppBookColor.blue),
    (Subject.physics, AppBookColor.violet),
    (Subject.chemistry, AppBookColor.rose),
    (Subject.biology, AppBookColor.green),
    (Subject.history, AppBookColor.orange),
    (Subject.geography, AppBookColor.blue),
    (Subject.morality, AppBookColor.violet),
  ];
}
