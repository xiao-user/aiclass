import '../../../l10n/l10n.dart';
import '../domain/session_encouragement.dart';
import '../domain/tutor_protocol.dart';

extension TutorLabels on AppLocalizations {
  String encouragementLabel(SessionEncouragement encouragement) =>
      switch (encouragement) {
        SessionEncouragement.noHints => tutorCompleteEncourageNoHints,
        SessionEncouragement.lightHints => tutorCompleteEncourageLightHints,
        SessionEncouragement.helped => tutorCompleteEncourageHelped,
        SessionEncouragement.unsolved => tutorCompleteEncourageUnsolved,
      };

  /// 一条运行活动在界面上的一句话：网关给了学生可见的一句教学安排（`summary`）就用它，
  /// 否则按技能和操作取固定的一句。讲题页的思考行和讲解前的全屏过程页共用。
  String activityLabel(TutorActivity item) {
    if (item.summary?.isNotEmpty ?? false) return item.summary!;
    if (item.operation == 'validation') return tutorActivityValidation;
    if (item.operation == 'tool') return tutorActivityTool;
    if (item.operation == 'prepare' && item.skill == 'tutor.local') {
      return tutorActivityLocal;
    }
    // 现行网关的技能名：problem.solve、tutor.hint、tutor.wrapup、explain.script（2026-11-05 补上）；
    // tutor.solve、tutor.review_question、tutor.respond、tutor.explain 是旧网关的，留着兼容
    return switch (item.skill) {
      'tutor.plan' => tutorActivityPrepare,
      'problem.solve' || 'tutor.solve' => tutorActivitySolve,
      'tutor.judge' => tutorActivityJudge,
      'tutor.decide' => tutorActivityDecide,
      'tutor.review_question' => tutorActivityReview,
      'tutor.hint' ||
      'tutor.wrapup' ||
      'explain.script' ||
      'tutor.respond' ||
      'tutor.explain' => tutorActivityRespond,
      'ask.turn' => askActivityThink,
      _ => tutorActivityGeneric,
    };
  }

  /// 过程页里的一行：失败的、转到后台继续的，在一句话后面补上状态。
  String activityLine(TutorActivity item) => switch (item.state) {
    'failed' => '${activityLabel(item)} · $tutorActivityFailed',
    'background' => '${activityLabel(item)} · $tutorActivityBackground',
    _ => activityLabel(item),
  };

  String phaseLabel(TutorPhase phase) => switch (phase) {
    TutorPhase.understand => tutorPhaseUnderstand,
    TutorPhase.strategy => tutorPhaseStrategy,
    TutorPhase.solve => tutorPhaseSolve,
    TutorPhase.answer => tutorPhaseAnswer,
    TutorPhase.summary => tutorPhaseSummary,
    TutorPhase.variant => tutorPhaseVariant,
    TutorPhase.completed => tutorPhaseCompleted,
  };
}
