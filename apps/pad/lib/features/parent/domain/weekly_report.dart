import '../../../core/utils/clock.dart';
import '../../learning/learning.dart';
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
    this.independentCompleted = 0,
    this.consolidatedMistakes = 0,
    this.assistedPracticeAnswered = 0,
    this.practiceSets = 0,
    this.practiceAnswered = 0,
    this.practiceRate,
    this.masteredPoints = const [],
    this.stuckPoints = const [],
  });

  final int independentCompleted;
  final int consolidatedMistakes;
  final int assistedPracticeAnswered;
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

  /// 本周练了几组（这一周里出现过的练习组；中途退出没做完的也算一组）。
  final int practiceSets;

  /// 练习里做了几题（跳过的不算）。
  final int practiceAnswered;

  /// 练习答对率（独立答对和带提示答对都算对）；没做练习时为 null（界面显示"本周还没有做练习"）。
  final double? practiceRate;

  /// 本周新掌握（通过了 30 天复习）的知识点，最近的在前，最多 3 个。
  final List<String> masteredPoints;

  /// 现在仍在卡点的知识点，最多 3 个。
  final List<String> stuckPoints;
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

final class FocusOnStuckPoint extends ParentSuggestion {
  const FocusOnStuckPoint(this.knowledgePointId);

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
    List<PracticeRecord> practice = const [],
    LearningSnapshot? learning,
  }) {
    final weekStart = now.startOfWeek;
    bool thisWeek(DateTime? t) =>
        t != null && !t.isBefore(weekStart) && !t.isAfter(now);

    final weekUsage = usageByDay.entries.where(
      (e) =>
          e.key.compareTo(weekStart.dateKey) >= 0 &&
          e.key.compareTo(now.dateKey) <= 0,
    );
    final completed = sessions
        .where(
          (s) =>
              s.outcome != null &&
              s.outcome!.evidenceEligible &&
              thisWeek(s.completedAt),
        )
        .toList();
    final withVariant = completed
        .where(
          (s) =>
              s.outcome!.variantCorrect != null &&
              (s.outcome!.variantOutcome?.evidenceEligible ?? true),
        )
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

    // 练习：只数练习里的作答（讲题、复习的证据不在这里）
    const practiceSources = {
      PracticeSource.recommend,
      PracticeSource.challenge,
      PracticeSource.chapter,
      PracticeSource.diagnostic,
    };
    final weekPractice = practice
        .where((r) => practiceSources.contains(r.source) && thisWeek(r.at))
        .toList();
    final answered = weekPractice.where((r) => r.outcome.counts).toList();
    final practiceSets = {
      for (final r in weekPractice)
        if (r.setId != null) r.setId,
    }.length;
    final mastered = [
      for (final m in learning?.mastery.values ?? const <KpMastery>[])
        if (thisWeek(m.masteredAt)) m,
    ]..sort((a, b) => b.masteredAt!.compareTo(a.masteredAt!));
    final stuck = (learning?.stuck ?? const <String>[]).take(3).toList();

    final suggestions = <ParentSuggestion>[
      if (weakPoints.isNotEmpty)
        FocusOnWeakPoint(weakPoints.first.knowledgePointId),
      if (stuck.isNotEmpty) FocusOnStuckPoint(stuck.first),
      if (completed.length >= 3 &&
          independentRate != null &&
          independentRate >= 0.7)
        PraiseIndependence((independentRate * 100).round()),
      if (dueCount >= 10) ReviewBacklog(dueCount),
      if (completed.isEmpty && reviewsDone == 0 && practiceSets == 0)
        const StartUsing(),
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
      newlyMastered: mastered.length,
      consolidatedMistakes: mistakes
          .where((m) => thisWeek(m.masteredAt))
          .length,
      independentCompleted: completed
          .where((s) => s.outcome!.independent)
          .length,
      assistedPracticeAnswered: answered
          .where(
            (r) =>
                r.viaTutor ||
                r.hintLevel > 0 ||
                r.outcome == PracticeOutcome.helped ||
                r.outcome == PracticeOutcome.tutored,
          )
          .length,
      newMistakes: mistakes.where((m) => thisWeek(m.createdAt)).length,
      weakPoints: weakPoints.take(3).toList(growable: false),
      practiceSets: practiceSets,
      practiceAnswered: answered.length,
      practiceRate: answered.isEmpty
          ? null
          : answered.where((r) => r.outcome.isRight).length / answered.length,
      masteredPoints: [for (final m in mastered.take(3)) m.kpId],
      stuckPoints: stuck,
      suggestions: suggestions.isEmpty
          ? const [KeepGoing()]
          : suggestions.take(maxSuggestions).toList(growable: false),
    );
  }
}
