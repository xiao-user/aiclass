import '../tokens/perf.dart';

/// 性能档位。只改**装饰**（环境动画的帧率、选中反馈的圈数、面板投影），不改信息：
/// 节点、连线、状态色、选中态在三档里一样。规则见 docs/tech/performance.md 第 3 节。
enum PerfTier {
  /// 默认。
  full,

  /// 帧耗时偏高：环境动画降帧，选中反馈少演几圈。
  balanced,

  /// 撑不住：环境动画静止，选中反馈不演，面板去掉投影。
  lite;

  /// 环境动画（星空）每秒几帧；0 表示静止。
  int get ambientFps => switch (this) {
    full => AppPerf.ambientFpsFull,
    balanced => AppPerf.ambientFpsBalanced,
    lite => 0,
  };

  /// 选中球的边缘流光演几圈。
  int get sweepCycles => switch (this) {
    full => AppPerf.sweepCyclesFull,
    balanced => AppPerf.sweepCyclesBalanced,
    lite => 0,
  };

  /// 连线上的光带演几圈。
  int get flowCycles => switch (this) {
    full => AppPerf.flowCyclesFull,
    balanced => AppPerf.flowCyclesBalanced,
    lite => 0,
  };

  /// 前层面板有没有柔和的投影。
  bool get panelShadow => this != lite;

  /// 低一档；已经是最低档就还是自己。
  PerfTier get lower => switch (this) {
    full => balanced,
    balanced => lite,
    lite => lite,
  };

  /// 高一档；已经是最高档就还是自己。
  PerfTier get higher => switch (this) {
    full => full,
    balanced => full,
    lite => balanced,
  };
}
