import 'package:freezed_annotation/freezed_annotation.dart';

import '../../../shared/domain/enums.dart';
import 'mastery_model.dart';

part 'practice_record.freezed.dart';
part 'practice_record.g.dart';

/// 作答来自哪里。
enum PracticeSource { recommend, challenge, chapter, diagnostic, tutor, review, classroom }

/// 证据来源；原题自评不等同于客观判分。
enum EvidenceKind { objective, selfAssessment, activityOnly }

/// 一次作答的记录（本地）：用来不重复推题、算周报、以后校准难度。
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
  }) = _PracticeRecord;

  factory PracticeRecord.fromJson(Map<String, dynamic> json) =>
      _$PracticeRecordFromJson(json);
}
