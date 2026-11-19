import 'package:freezed_annotation/freezed_annotation.dart';

part 'review_state.freezed.dart';
part 'review_state.g.dart';

@freezed
abstract class ReviewState with _$ReviewState {
  const factory ReviewState({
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

enum ReviewOutcome { independent, withHelp, wrong }
