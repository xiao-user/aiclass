import 'package:flutter/physics.dart';
import 'package:flutter/widgets.dart';

/// 一条弹簧：既能当 [Curve] 用（给隐式动画），也知道自己多久能稳下来。
///
/// 弹簧让东西"有重量"——按下去陷、松手弹回、进度条略冲过头再落回。
/// 参数见 docs/product/05-experience-design.md 第 9 节；页面里用 [AppSprings] 里的三条，
/// 不自己写刚度和阻尼。
class AppSpring {
  AppSpring(this.description)
    : _simulation = SpringSimulation(description, 0, 1, 0),
      duration = _settle(description);

  final SpringDescription description;
  final SpringSimulation _simulation;

  /// 从开始到基本稳定（离终点不到 0.2%）的时间。
  final Duration duration;

  late final Curve curve = _SpringCurve(this);

  /// 归一化的进度：[t] 是 0～1，返回值从 0 出发，可能冲过 1，最后落在 1。
  double transform(double t) {
    if (t <= 0) return 0;
    if (t >= 1) return 1;
    return _simulation.x(t * duration.inMicroseconds / 1e6);
  }

  /// 过冲幅度：曲线上超过 1 的最大值减 1（0 表示不回弹）。
  double get overshoot {
    var peak = 0.0;
    for (var i = 1; i <= 200; i++) {
      peak = peak < transform(i / 200) ? transform(i / 200) : peak;
    }
    return peak > 1 ? peak - 1 : 0;
  }

  static Duration _settle(SpringDescription description) {
    final simulation = SpringSimulation(
      description,
      0,
      1,
      0,
      tolerance: const Tolerance(distance: 0.002, velocity: 0.02),
    );
    for (var ms = 1; ms < 3000; ms++) {
      if (simulation.isDone(ms / 1000)) return Duration(milliseconds: ms);
    }
    return const Duration(seconds: 3);
  }
}

class _SpringCurve extends Curve {
  const _SpringCurve(this.spring);

  final AppSpring spring;

  @override
  double transformInternal(double t) => spring.transform(t);
}

/// 三条弹簧。质量都是 1。
abstract final class AppSprings {
  /// 按压回弹、反馈条升起、面板滑入：利落，略有回弹（约 6%）。
  static final snappy = AppSpring(
    const SpringDescription(mass: 1, stiffness: 520, damping: 30),
  );

  /// 进度条、掌握度环、徽章弹出：明显回弹（约 15%）。
  static final bouncy = AppSpring(
    const SpringDescription(mass: 1, stiffness: 380, damping: 20),
  );

  /// 大面积元素、镜头移动：几乎不回弹。
  static final gentle = AppSpring(
    const SpringDescription(mass: 1, stiffness: 200, damping: 24),
  );
}

extension AppSpringContext on BuildContext {
  /// 弹簧的时长，尊重系统"减少动态效果"（开启时为 0，动画直接到位）。
  Duration springDuration(AppSpring spring) =>
      MediaQuery.disableAnimationsOf(this) ? Duration.zero : spring.duration;

  /// 是否应该跳过装饰性动画（彩纸、抖动、脉冲）。
  bool get reduceMotion => MediaQuery.disableAnimationsOf(this);
}
