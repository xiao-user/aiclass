import 'package:flutter_riverpod/flutter_riverpod.dart';

class Clock {
  const Clock();

  DateTime now() => DateTime.now();
}

final clockProvider = Provider<Clock>((ref) => const Clock());

extension DateTimeX on DateTime {
  DateTime get startOfDay => DateTime(year, month, day);

  DateTime addDays(int days) => DateTime(year, month, day + days);

  DateTime get startOfWeek => startOfDay.addDays(-(weekday - DateTime.monday));

  String get dateKey =>
      '${year.toString().padLeft(4, '0')}-'
      '${month.toString().padLeft(2, '0')}-'
      '${day.toString().padLeft(2, '0')}';

  bool isSameDay(DateTime other) =>
      year == other.year && month == other.month && day == other.day;
}
