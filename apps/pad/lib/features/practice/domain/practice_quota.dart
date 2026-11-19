class PracticeQuota {
  const PracticeQuota({required this.limit, required this.done});

  final int limit;

  final int done;

  bool get unlimited => limit <= 0;

  bool get reached => !unlimited && done >= limit;
}
