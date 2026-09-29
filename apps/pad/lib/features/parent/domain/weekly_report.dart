import '../../../core/utils/clock.dart';
import '../../mistakes/mistakes.dart';
import '../../tutor/tutor.dart';

/// 家长周报（docs/product/features/parent.md）。全部基于本地数据计算，断网也能看。
class WeeklyReport {
  const WeeklyReport({
    required this.weekStart,
    required this.studyDays,
    required this.totalMinutes,
    required this.sessionsCompleted,
    required this.independentRate,
    required this.variantCorrectRate,
    required this.reviewsDone,
    required this.newlyMastered,
    required this.newMistakes,
    required this.weakPoints,
    required this.suggestions,
  });

  final DateTime weekStart;
  final int studyDays;
  final int totalMinutes;
  final int sessionsCompleted;

  /// 没有完成的讲题时为 null（界面显示"—"，而不是 0%）。
  final double? independentRate;
  final double? variantCorrectRate;
  final int reviewsDone;
  final int newlyMastered;
  final int newMistakes;
  final List<WeakPoint> weakPoints;
  final List<ParentSuggestion> suggestions;
}

class WeakPoint {
  const WeakPoint(this.knowledgePointId, this.count);

  final String knowledgePointId;
  final int count;
}

/// 给家长的建议。只描述"建议什么"，具体文案在界面层按知识点名称拼出。
sealed class ParentSuggestion {
  const ParentSuggestion();
}

final class FocusOnWeakPoint extends ParentSuggestion {
  const FocusOnWeakPoint(this.knowledgePointId);

  final String knowledgePointId;
}

final class PraiseIndependence extends ParentSuggestion {
  const PraiseIndependence(this.percent);

  final int percent;
}

final class ReviewBacklog extends ParentSuggestion {
  const ReviewBacklog(this.dueCount);

  final int dueCount;
}

final class StartUsing extends ParentSuggestion {
  const StartUsing();
}

final class KeepGoing extends ParentSuggestion {
  const KeepGoing();
}

class WeeklyReportBuilder {
  const WeeklyReportBuilder();

  static const maxSuggestions = 2;

  WeeklyReport build({
    required DateTime now,
    required List<TutorSession> sessions,
    required List<MistakeEntry> mistakes,
    required Map<String, int> usageByDay,
  }) {
    final weekStart = now.startOfWeek;
    bool thisWeek(DateTime? t) => t != null && !t.isBefore(weekStart);

    final weekUsage = usageByDay.entries.where(
      (e) => e.key.compareTo(weekStart.dateKey) >= 0,
    );
    final completed = sessions
        .where((s) => s.outcome != null && thisWeek(s.completedAt))
        .toList();
    final withVariant = completed
        .where((s) => s.outcome!.variantCorrect != null)
        .toList();

    final weakCounts = <String, int>{};
    for (final m in mistakes.where(
      (m) => thisWeek(m.createdAt) && m.isActive,
    )) {
      for (final id in m.knowledgePointIds) {
        weakCounts[id] = (weakCounts[id] ?? 0) + 1;
      }
    }
    final weakPoints = [
      for (final e in weakCounts.entries) WeakPoint(e.key, e.value),
    ]..sort((a, b) => b.count.compareTo(a.count));

    final independentRate = completed.isEmpty
        ? null
        : completed.where((s) => s.outcome!.independent).length /
              completed.length;
    final reviewsDone = mistakes
        .expand((m) => m.review.history)
        .where((r) => thisWeek(r.at))
        .length;
    final dueCount = mistakes.where((m) => m.isDue(now)).length;

    final suggestions = <ParentSuggestion>[
      if (weakPoints.isNotEmpty)
        FocusOnWeakPoint(weakPoints.first.knowledgePointId),
      if (independentRate != null && independentRate >= 0.7)
        PraiseIndependence((independentRate * 100).round()),
      if (dueCount >= 10) ReviewBacklog(dueCount),
      if (completed.isEmpty && reviewsDone == 0) const StartUsing(),
    ];

    return WeeklyReport(
      weekStart: weekStart,
      studyDays: weekUsage.where((e) => e.value >= 60).length,
      totalMinutes: weekUsage.fold<int>(0, (sum, e) => sum + e.value) ~/ 60,
      sessionsCompleted: completed.length,
      independentRate: independentRate,
      variantCorrectRate: withVariant.isEmpty
          ? null
          : withVariant.where((s) => s.outcome!.variantCorrect!).length /
                withVariant.length,
      reviewsDone: reviewsDone,
      newlyMastered: mistakes.where((m) => thisWeek(m.masteredAt)).length,
      newMistakes: mistakes.where((m) => thisWeek(m.createdAt)).length,
      weakPoints: weakPoints.take(3).toList(growable: false),
      suggestions: suggestions.isEmpty
          ? const [KeepGoing()]
          : suggestions.take(maxSuggestions).toList(growable: false),
    );
  }
}
