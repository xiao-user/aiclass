import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 可替换的时间源。复习调度、护眼计时、周报统计都从这里取时间，测试时可以固定。
class Clock {
  const Clock();

  DateTime now() => DateTime.now();
}

final clockProvider = Provider<Clock>((ref) => const Clock());

extension DateTimeX on DateTime {
  DateTime get startOfDay => DateTime(year, month, day);

  DateTime addDays(int days) => DateTime(year, month, day + days);

  /// 本周一 00:00。
  DateTime get startOfWeek => startOfDay.addDays(-(weekday - DateTime.monday));

  /// 用作按天存储的 key，例如 2026-09-29。
  String get dateKey =>
      '${year.toString().padLeft(4, '0')}-'
      '${month.toString().padLeft(2, '0')}-'
      '${day.toString().padLeft(2, '0')}';

  bool isSameDay(DateTime other) =>
      year == other.year && month == other.month && day == other.day;
}
