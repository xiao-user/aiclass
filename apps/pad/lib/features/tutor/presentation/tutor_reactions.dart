import 'package:flutter/widgets.dart';

import '../../../design_system/design_system.dart';
import '../domain/tutor_block.dart';
import '../domain/tutor_session.dart';
import 'tutor_controller.dart';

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
