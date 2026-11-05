import 'package:freezed_annotation/freezed_annotation.dart';

import '../../../shared/domain/enums.dart';
import '../../../shared/domain/problem.dart';
import '../../review/domain/review_state.dart';

part 'mistake_entry.freezed.dart';
part 'mistake_entry.g.dart';

enum MistakeSource { tutor, manual, grading, practice }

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

    /// 讲题时 AI 确认的具体误解（一句话，展示时带"AI 生成"标识）。
    /// 只作参考：错因以 [errorCause]（学生选的优先）为准，这句话不改它。
    String? diagnosis,

    /// 这条误解落在哪个细分知识点上（[SessionOutcome.focusSkill]）：讲题后 7 天内、还没掌握时，
    /// 「为你推荐」会多一组专门练它的题（docs/product/features/practice.md「针对上次的误解」）。
    String? focusSkill,

    /// 讲题结束后才有的最终答案与方法要点，复习时用来对照。
    String? finalAnswer,
    @Default(<String>[]) List<String> methodPoints,
    /// 学生自己的解析补充，不覆盖参考答案、原方法或 AI 诊断。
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

  /// 复习交错时的分组依据：第一个知识点。
  String get primaryKnowledgePoint =>
      knowledgePointIds.isEmpty ? '' : knowledgePointIds.first;

  bool isDue(DateTime now) =>
      canReview &&
      review.dueAt.isBefore(DateTime(now.year, now.month, now.day + 1));
}
