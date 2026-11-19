import '../tokens/perf.dart';

enum PerfTier {
  full,

  balanced,

  lite;

  int get ambientFps => switch (this) {
    full => AppPerf.ambientFpsFull,
    balanced => AppPerf.ambientFpsBalanced,
    lite => 0,
  };

  int get sweepCycles => switch (this) {
    full => AppPerf.sweepCyclesFull,
    balanced => AppPerf.sweepCyclesBalanced,
    lite => 0,
  };

  int get flowCycles => switch (this) {
    full => AppPerf.flowCyclesFull,
    balanced => AppPerf.flowCyclesBalanced,
    lite => 0,
  };

  bool get panelShadow => this != lite;

  PerfTier get lower => switch (this) {
    full => balanced,
    balanced => lite,
    lite => lite,
  };

  PerfTier get higher => switch (this) {
    full => full,
    balanced => full,
    lite => balanced,
  };
}
