class QuietHours {
  const QuietHours({
    this.startMinutes = 21 * 60 + 30,
    this.endMinutes = 7 * 60,
  });

  final int startMinutes;
  final int endMinutes;

  bool contains(DateTime time) {
    final minutes = time.hour * 60 + time.minute;
    return startMinutes > endMinutes
        ? minutes >= startMinutes || minutes < endMinutes
        : minutes >= startMinutes && minutes < endMinutes;
  }
}
