import 'package:flutter/widgets.dart';

import '../../../design_system/design_system.dart';
import '../domain/tutor_block.dart';
import '../domain/tutor_session.dart';
import 'tutor_controller.dart';

/// 讲题里的回应：提示出现一声"叮"，学生作答得到反馈时对 / 错各有一声，讲完了一声"完成"。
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
  // 只在刚出现的反馈块上响（流式输出时同一块会不断更新，不能每次都响）
  final feedbackBefore = count<FeedbackBlock>(before);
  if (count<FeedbackBlock>(after) > feedbackBefore) {
    final latest = after.turns
        .expand((turn) => turn.blocks)
        .whereType<FeedbackBlock>()
        .last;
    switch (latest.tone) {
      case FeedbackTone.positive:
        feedback.fire(FeedbackEvent.correct);
      case FeedbackTone.corrective:
        feedback.fire(FeedbackEvent.wrong);
      case FeedbackTone.neutral:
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
