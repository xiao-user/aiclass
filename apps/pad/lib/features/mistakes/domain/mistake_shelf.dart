import '../../../shared/domain/enums.dart';
import 'mistake_entry.dart';

class SubjectShelfSummary {
  const SubjectShelfSummary({this.total = 0, this.due = 0});

  final int total;

  final int due;
}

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
