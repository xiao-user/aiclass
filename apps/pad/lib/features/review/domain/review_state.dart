import 'package:freezed_annotation/freezed_annotation.dart';

part 'review_state.freezed.dart';
part 'review_state.g.dart';

/// 一道题的间隔复习状态。
@freezed
abstract class ReviewState with _$ReviewState {
  const factory ReviewState({
    /// 当前所在的间隔级别，下标对应 [ReviewScheduler.intervals]。
    @Default(0) int level,
    required DateTime dueAt,
    @Default(<ReviewRecord>[]) List<ReviewRecord> history,
  }) = _ReviewState;

  factory ReviewState.fromJson(Map<String, dynamic> json) =>
      _$ReviewStateFromJson(json);
}

@freezed
abstract class ReviewRecord with _$ReviewRecord {
  const factory ReviewRecord({
    required DateTime at,
    required ReviewOutcome outcome,
    required int level,
  }) = _ReviewRecord;

  factory ReviewRecord.fromJson(Map<String, dynamic> json) =>
      _$ReviewRecordFromJson(json);
}

/// 学生自评：独立做对 / 看了答案或提示才会 / 做错了。
enum ReviewOutcome { independent, withHelp, wrong }
