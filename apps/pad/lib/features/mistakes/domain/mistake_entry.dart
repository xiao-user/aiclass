import 'package:freezed_annotation/freezed_annotation.dart';

import '../../../shared/domain/enums.dart';
import '../../../shared/domain/problem.dart';
import '../../review/domain/review_state.dart';

part 'mistake_entry.freezed.dart';
part 'mistake_entry.g.dart';

enum MistakeSource { tutor, manual, grading, practice, classroom }

enum MistakeStatus { fresh, reviewing, mastered }

@freezed
abstract class MistakeEntry with _$MistakeEntry {
  const factory MistakeEntry({
    required String id,
    required Problem problem,
    required MistakeSource source,
    String? sessionId,
    @Default(<String>[]) List<String> knowledgePointIds,
    ErrorCause? errorCause,

    String? diagnosis,

    String? focusSkill,

    String? tutorRecap,

    String? finalAnswer,
    @Default(<String>[]) List<String> methodPoints,

    String? explanationNote,
    @Default(<String>[]) List<String> explanationImagePaths,
    required DateTime createdAt,
    DateTime? masteredAt,
    required ReviewState review,
  }) = _MistakeEntry;

  const MistakeEntry._();

  factory MistakeEntry.fromJson(Map<String, dynamic> json) =>
      _$MistakeEntryFromJson(json);

  MistakeStatus get status {
    if (masteredAt != null) return MistakeStatus.mastered;
    return review.history.isEmpty
        ? MistakeStatus.fresh
        : MistakeStatus.reviewing;
  }

  bool get isActive => masteredAt == null;

  bool get needsEnrichment => finalAnswer?.trim().isNotEmpty != true;

  bool get canReview => isActive && !needsEnrichment;

  String get primaryKnowledgePoint =>
      knowledgePointIds.isEmpty ? '' : knowledgePointIds.first;

  bool isDue(DateTime now) =>
      canReview &&
      review.dueAt.isBefore(DateTime(now.year, now.month, now.day + 1));
}
