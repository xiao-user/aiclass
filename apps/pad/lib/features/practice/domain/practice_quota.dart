/// 今天的练习额度：家长设的"每天最多练几组"，和今天已经做完的组数。
class PracticeQuota {
  const PracticeQuota({required this.limit, required this.done});

  /// 每天最多练几组；0 表示不限。
  final int limit;

  /// 今天做完了几组。
  final int done;

  bool get unlimited => limit <= 0;

  /// 今天约定的组数做满了：新的一组都不能开始（没做完的那一组可以接着做，错题复习不受限制）。
  bool get reached => !unlimited && done >= limit;
}
