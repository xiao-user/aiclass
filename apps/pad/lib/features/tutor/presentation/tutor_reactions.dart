import 'package:flutter/widgets.dart';

import '../../../design_system/design_system.dart';
import '../domain/tutor_block.dart';
import '../domain/tutor_session.dart';
import 'tutor_controller.dart';

/// 讲题里的回应：提示出现一声"叮"，学生作答被判出对错（对错标记出现）时对 / 错各有一声，讲完了一声"完成"。
/// 讲题的对话、读题、草稿纸时是安静的，只有这几个时刻有声音。
///
/// 讲题页和拍题讲题页共用：`ref.listen(provider, (p, n) => reactToTutorChange(context, p, n))`。
void reactToTutorChange(
  BuildContext context,
  TutorViewState? previous,
  TutorViewState next,
) {
  final feedback = context.feedback;
  final before = previous?.session;
  final after = next.session;
  if (after == null) return;

  int count<T>(TutorSession? session) => session == null
      ? 0
      : session.turns.fold(
          0,
          (sum, turn) => sum + turn.blocks.whereType<T>().length,
        );

  if (count<HintBlock>(after) > count<HintBlock>(before)) {
    feedback.fire(FeedbackEvent.hint);
  }
  // 对 / 错的声音只跟着刚出现的对错标记响（verdict 块：程序判出、能断言才有）。
  // 讲题 2026-11-05 起不再发反馈卡片；没核验的判定没有标记，也就不响
  if (count<VerdictBlock>(after) > count<VerdictBlock>(before)) {
    final latest = after.turns
        .expand((turn) => turn.blocks)
        .whereType<VerdictBlock>()
        .last;
    switch (latest.verdict) {
      case AnswerVerdict.correct:
        feedback.fire(FeedbackEvent.correct);
      case AnswerVerdict.incorrect:
        feedback.fire(FeedbackEvent.wrong);
      case AnswerVerdict.unknown:
        break;
    }
  }
  final finished = before?.outcome == null && after.outcome != null;
  if (finished &&
      (after.outcome?.solved ?? false) &&
      (after.outcome?.evidenceEligible ?? false)) {
    feedback.fire(FeedbackEvent.complete);
  }
}
