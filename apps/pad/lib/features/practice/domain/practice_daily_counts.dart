import 'package:freezed_annotation/freezed_annotation.dart';

part 'practice_daily_counts.freezed.dart';
part 'practice_daily_counts.g.dart';

@freezed
abstract class PracticeDailyCounts with _$PracticeDailyCounts {
  const PracticeDailyCounts._();

  const factory PracticeDailyCounts({
    @Default('') String day,

    @Default(0) int rerolls,

    @Default(0) int sets,
  }) = _PracticeDailyCounts;

  factory PracticeDailyCounts.fromJson(Map<String, dynamic> json) =>
      _$PracticeDailyCountsFromJson(json);

  PracticeDailyCounts forDay(String today) =>
      day == today ? this : PracticeDailyCounts(day: today);

  PracticeDailyCounts countReroll(String today) {
    final counts = forDay(today);
    return counts.copyWith(rerolls: counts.rerolls + 1);
  }

  PracticeDailyCounts countSet(String today) {
    final counts = forDay(today);
    return counts.copyWith(sets: counts.sets + 1);
  }
}
