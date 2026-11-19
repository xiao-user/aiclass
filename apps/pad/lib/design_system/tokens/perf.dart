abstract final class AppPerf {
  static const Duration jankFrame = Duration(milliseconds: 20);

  static const int windowFrames = 90;

  static const double downgradeShare = 0.2;

  static const int upgradeFrames = 1800;
  static const double upgradeShare = 0.02;

  static const Duration flapWindow = Duration(minutes: 2);

  static const int warmupFrames = 120;

  static const int ambientFpsFull = 25;
  static const int ambientFpsBalanced = 10;

  static const Duration ambientIdle = Duration(seconds: 30);

  static const int sweepCyclesFull = 3;
  static const int sweepCyclesBalanced = 2;

  static const int flowCyclesFull = 2;
  static const int flowCyclesBalanced = 1;
}
