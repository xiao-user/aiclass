import '../../../shared/domain/enums.dart';
import 'mistake_entry.dart';

/// 书列上一本书（一个科目）要显示的数字。
class SubjectShelfSummary {
  const SubjectShelfSummary({this.total = 0, this.due = 0});

  /// 这个科目的错题总数（含已掌握的）。
  final int total;

  /// 其中到了复习时间的。
  final int due;
}

/// 各科目的题数和待复习数，一遍扫完。没有错题的科目也有一项（全 0）。
Map<Subject, SubjectShelfSummary> summarizeSubjects(
  Iterable<MistakeEntry> entries,
  DateTime now,
) {
  final total = <Subject, int>{};
  final due = <Subject, int>{};
  for (final entry in entries) {
    final subject = entry.problem.subject;
    total[subject] = (total[subject] ?? 0) + 1;
    if (entry.isDue(now)) due[subject] = (due[subject] ?? 0) + 1;
  }
  return {
    for (final subject in Subject.values)
      subject: SubjectShelfSummary(
        total: total[subject] ?? 0,
        due: due[subject] ?? 0,
      ),
  };
}

/// 书列第一次显示时放在中央的科目（在 [order] 里的位置）：
/// 这次启动以来上次打开的 > 待复习最多的（一样多取靠前的） > 有错题的第一科 > 第一科。
int initialShelfIndex({
  required List<Subject> order,
  required Map<Subject, SubjectShelfSummary> summaries,
  Subject? lastOpened,
}) {
  final last = lastOpened == null ? -1 : order.indexOf(lastOpened);
  if (last >= 0) return last;
  var best = -1;
  var bestDue = 0;
  var firstWithMistakes = -1;
  for (var i = 0; i < order.length; i++) {
    final summary = summaries[order[i]];
    if (summary == null) continue;
    if (summary.due > bestDue) {
      best = i;
      bestDue = summary.due;
    }
    if (firstWithMistakes < 0 && summary.total > 0) firstWithMistakes = i;
  }
  if (best >= 0) return best;
  return firstWithMistakes >= 0 ? firstWithMistakes : 0;
}
