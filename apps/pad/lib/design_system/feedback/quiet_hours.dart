/// 安静时段：家里安静、旁边可能有人在睡。这段时间不放声音，只留触感。
/// 默认 21:30 到次日 7:00，可以跨午夜（docs/product/05-experience-design.md 第 7.3 节）。
class QuietHours {
  const QuietHours({
    this.startMinutes = 21 * 60 + 30,
    this.endMinutes = 7 * 60,
  });

  /// 从当天零点起的分钟数。
  final int startMinutes;
  final int endMinutes;

  bool contains(DateTime time) {
    final minutes = time.hour * 60 + time.minute;
    // 开始晚于结束：跨午夜（21:30 → 次日 07:00）
    return startMinutes > endMinutes
        ? minutes >= startMinutes || minutes < endMinutes
        : minutes >= startMinutes && minutes < endMinutes;
  }
}
