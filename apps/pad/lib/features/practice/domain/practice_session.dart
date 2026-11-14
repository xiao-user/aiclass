import 'package:freezed_annotation/freezed_annotation.dart';

import '../../learning/learning.dart';
import 'practice_models.dart';

part 'practice_session.freezed.dart';
part 'practice_session.g.dart';

/// 一组里一道题的作答结果。
@freezed
abstract class SessionAnswer with _$SessionAnswer {
  const factory SessionAnswer({
    required String problemId,
    required PracticeOutcome outcome,
    @Default(<String>[]) List<String> kpIds,
    @Default(2) int difficulty,
    @Default(0) int durationMs,

    /// 这一题作答前用了几级提示（0 没用，1 方向，2 关键一步）。
    @Default(0) int hintLevel,

    /// 判分后拿到的标准答案（结果页回看、错题本用）。
    String? answerLabel,

    /// 这次答错，新加入了错题本。
    @Default(false) bool addedToMistakes,
    @Default(false) bool viaTutor,
    @Default(false) bool remedialCompleted,
  }) = _SessionAnswer;

  factory SessionAnswer.fromJson(Map<String, dynamic> json) =>
      _$SessionAnswerFromJson(json);
}

/// 进行中的一组练习。每答完一题就保存，杀进程后能接着做。
///
/// [plan] 里只保留能取到题的那些（网关屏蔽或下线的题已经去掉），所以第 i 个作答对应第 i 道题。
@freezed
abstract class PracticeSession with _$PracticeSession {
  const PracticeSession._();

  const factory PracticeSession({
    required String id,
    required PracticeSetPlan plan,
    required DateTime startedAt,
    @Default(<SessionAnswer>[]) List<SessionAnswer> answers,

    /// 开始时的学情：结果页据此算"这一组让哪些知识点变了多少"。
    @Default(<KpMastery>[]) List<KpMastery> before,
    DateTime? finishedAt,

    /// 逐题模式的一组提前结束的原因（做满了是 [AdaptiveStopReason.size]）；别的组是 null。
    AdaptiveStopReason? stop,
  }) = _PracticeSession;

  factory PracticeSession.fromJson(Map<String, dynamic> json) =>
      _$PracticeSessionFromJson(json);

  int get size => plan.size;

  /// 这一组共几题。逐题模式的题是一道一道加进来的，按最多几题算（[PracticeSetPlan.limit]）。
  int get total => plan.adaptive ? plan.limit ?? size : size;

  /// 逐题模式的一组停了（[stop]）或做满了才算做完；别的组是题都答完了。
  bool get isComplete => plan.adaptive
      ? stop != null || answers.length >= total
      : answers.length >= size;

  int get correct => answers.where((a) => a.outcome.isRight).length;

  int get independent => answers
      .where((a) => !a.viaTutor && a.outcome == PracticeOutcome.independent)
      .length;

  int get wrong =>
      answers.where((a) => a.outcome == PracticeOutcome.wrong).length;

  Duration get duration =>
      Duration(milliseconds: answers.fold(0, (sum, a) => sum + a.durationMs));
}

/// 一组做完之后的小结（结果页）。
class PracticeResult {
  const PracticeResult({
    required this.session,
    required this.changes,
    this.weakKp,
    this.mistakesAdded = 0,
    this.setsToday = 1,
  });

  final PracticeSession session;

  /// 涉及的知识点的掌握度变化，变化大的在前。
  final List<MasteryChange> changes;

  /// 这一组暴露出的最薄弱的知识点（有答错、做完之后掌握度最低的那个）。
  final String? weakKp;

  /// 这一组里答错、新加入错题本的题数。
  final int mistakesAdded;

  /// 今天做完的第几组（连着做了好几组，结果页提醒休息）。
  final int setsToday;

  /// 连着做到这一组就该提醒休息了（护眼与作息）。
  static const restAfterSets = 3;

  bool get shouldRest => setsToday >= restAfterSets;

  PracticeSetPlan get plan => session.plan;

  /// 逐题模式的一组为什么结束；别的组是 null。
  AdaptiveStopReason? get stop => session.stop;

  /// 所有题都独立答对。
  bool get perfect => session.size > 0 && session.independent == session.size;

  /// 结果页单独高亮的：新晋"有把握"/"已掌握"的知识点。
  List<MasteryChange> get promoted => [
    for (final c in changes)
      if (c.statusChanged &&
          (c.statusAfter == KpStatus.solid ||
              c.statusAfter == KpStatus.mastered))
        c,
  ];
}

/// 这一组题的来源，写进作答记录。
PracticeSource sourceOfKind(PracticeSetKind kind) => switch (kind) {
  PracticeSetKind.mixed => PracticeSource.recommend,
  PracticeSetKind.challenge => PracticeSource.challenge,
  PracticeSetKind.chapter => PracticeSource.chapter,
  PracticeSetKind.diagnostic => PracticeSource.diagnostic,
};

/// 一道题涉及的知识点，主要的排第一：掌握度主要记在它头上。
List<String> orderedKps(Iterable<String> kpIds, String focusKp) {
  final all = kpIds.toSet();
  if (!all.contains(focusKp)) return all.toList();
  return [focusKp, ...all.where((k) => k != focusKp)];
}
