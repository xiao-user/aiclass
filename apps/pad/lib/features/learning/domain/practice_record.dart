import 'package:freezed_annotation/freezed_annotation.dart';

import '../../../shared/domain/enums.dart';
import 'mastery_model.dart';

part 'practice_record.freezed.dart';
part 'practice_record.g.dart';

enum PracticeSource {
  recommend,
  challenge,
  chapter,
  diagnostic,
  tutor,
  review,
  classroom,
}

enum EvidenceKind { objective, selfAssessment, activityOnly }

@freezed
abstract class PracticeRecord with _$PracticeRecord {
  const factory PracticeRecord({
    required String id,
    required String problemId,
    required List<String> kpIds,
    required PracticeOutcome outcome,
    required int difficulty,
    required ProblemType type,
    required PracticeSource source,
    required DateTime at,
    String? setId,
    @Default(EvidenceKind.objective) EvidenceKind evidenceKind,
    @Default(true) bool evidenceApplied,
    @Default(false) bool viaTutor,
    @Default(0) int durationMs,
    @Default(0) int hintLevel,

    @Default(<String>[]) List<String> skills,

    double? itemB,

    String? selectionId,

    @Default(false) bool fast,
  }) = _PracticeRecord;

  factory PracticeRecord.fromJson(Map<String, dynamic> json) =>
      _$PracticeRecordFromJson(json);
}
