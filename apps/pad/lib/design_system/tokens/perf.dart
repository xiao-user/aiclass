/// 性能令牌：卡顿的判定、升降档的阈值、环境动画的帧率与圈数。
/// 规则与检查办法见 docs/tech/performance.md。
abstract final class AppPerf {
  // ---- 帧耗时监视（FrameBudgetMonitor） ----

  /// 一帧的 build 或 raster 超过它算一次卡顿帧（60 Hz 一帧 16.6 ms，留一点余量）。
  static const Duration jankFrame = Duration(milliseconds: 20);

  /// 看最近多少帧。
  static const int windowFrames = 90;

  /// 最近 [windowFrames] 帧里卡顿帧占这么多就降一档。
  static const double downgradeShare = 0.2;

  /// 升一档要在当前档位上攒够的帧数，以及这段时间里卡顿帧占比的上限。
  static const int upgradeFrames = 1800;
  static const double upgradeShare = 0.02;

  /// 升上去之后这么久内又降下来，本次运行不再升（防止来回抖）。
  static const Duration flapWindow = Duration(minutes: 2);

  /// 启动后前多少帧不计（首屏、着色器预热都在这里面）。
  static const int warmupFrames = 120;

  // ---- 环境动画（AmbientClock） ----

  /// 每秒几帧。取能整除星空 20 秒周期的值，相位才会正好回到起点。
  static const int ambientFpsFull = 25;
  static const int ambientFpsBalanced = 10;

  /// 没有触摸多久以后环境动画停下，下一次触摸立刻恢复。
  static const Duration ambientIdle = Duration(seconds: 30);

  // ---- 选中反馈（演几圈就停） ----

  /// 选中球的边缘流光圈数。
  static const int sweepCyclesFull = 3;
  static const int sweepCyclesBalanced = 2;

  /// 连线上的光带圈数。
  static const int flowCyclesFull = 2;
  static const int flowCyclesBalanced = 1;
}
