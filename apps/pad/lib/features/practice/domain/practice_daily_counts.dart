import 'package:freezed_annotation/freezed_annotation.dart';

part 'practice_daily_counts.freezed.dart';
part 'practice_daily_counts.g.dart';

/// 练习的当天计数：「换一组」换了几次、今天做完了几组（做完第 3 组提醒休息）。
///
/// 存在本地，重新打开 App 不会重数；记的是哪一天就只在哪一天有效，日期一变都当作 0。
@freezed
abstract class PracticeDailyCounts with _$PracticeDailyCounts {
  const PracticeDailyCounts._();

  const factory PracticeDailyCounts({
    /// 这些数是哪一天的（`yyyy-MM-dd`）。
    @Default('') String day,

    /// 今天换了几次「换一组」。
    @Default(0) int rerolls,

    /// 今天做完了几组。
    @Default(0) int sets,
  }) = _PracticeDailyCounts;

  factory PracticeDailyCounts.fromJson(Map<String, dynamic> json) =>
      _$PracticeDailyCountsFromJson(json);

  /// 只认 [today] 的数：记的是别的日子（昨天、或者没记过）就从 0 开始。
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
