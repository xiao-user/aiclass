import 'package:material_ui/material_ui.dart';

/// 动效：让学生看清"发生了什么"，不制造兴奋。
/// 时长与曲线的用途见 docs/product/03-design-system.md 第 2.6 节；
/// 页面里不写 `Curves.xxx`，也不为动画写 `Duration(milliseconds: …)`。
abstract final class AppMotion {
  // ---- 时长 ----

  /// 按压反馈（02 规定：任何触摸 100 ms 内要有视觉反馈）。
  static const Duration instant = Duration(milliseconds: 100);

  /// 开关、选中、小状态切换；退出动画。
  static const Duration fast = Duration(milliseconds: 150);

  /// 页面过渡、展开折叠、弹窗进入。
  static const Duration normal = Duration(milliseconds: 250);

  /// 枢纽页松手归位：轻微过冲后回弹收稳。
  static const Duration hubPageSettle = Duration(milliseconds: 800);

  /// 进度填充、圈选胶囊展开。
  static const Duration slow = Duration(milliseconds: 400);

  /// 图谱节点选中时循环边缘流光的一周期。
  static const Duration graphNodeSweep = Duration(milliseconds: 1600);
  static const Duration graphFlowRest = Duration(milliseconds: 450);

  /// 星空漂浮以 20 / 10 秒循环，明暗呼吸以 5 / 2.5 秒循环。
  static const Duration graphStars = Duration(seconds: 20);

  /// 里程碑徽章入场；全 App 只有这一处用。
  static const Duration celebrate = Duration(milliseconds: 600);

  /// 学习流程（一组练习）从底部升起。
  static const Duration rise = Duration(milliseconds: 380);

  /// 彩纸从爆开到落尽。只在真实的成就时刻出现。
  static const Duration confetti = Duration(milliseconds: 1400);

  /// 逐字显示：一个字从透明、模糊到清楚（`GraphemeRevealText`）。
  static const Duration reveal = Duration(milliseconds: 90);

  /// 逐字显示：相邻两个字错开的间隔。
  static const Duration revealStagger = Duration(milliseconds: 30);

  /// 逐字显示：一批新字最长显现多久。字多就把间隔压紧，不让学生干等。
  static const Duration revealSpan = Duration(milliseconds: 1200);

  /// 扫光（`Shimmer`）、星光（`AiSparkle`）一轮。
  static const Duration shimmer = Duration(milliseconds: 1900);

  // ---- 曲线 ----

  /// 屏幕内元素的位置、大小、颜色变化。
  static const Curve standard = Cubic(0.2, 0, 0, 1);

  /// 进入：弹窗、面板、提示条、页面。先快后慢，落得稳。
  static const Curve enter = Cubic(0.05, 0.7, 0.1, 1);

  /// 退出：先慢后快，离开得利落（时长比进入短）。
  static const Curve exit = Cubic(0.3, 0, 0.8, 0.15);

  /// 轻微回弹（超出不到 8%），只用于里程碑徽章。
  static const Curve bounce = Cubic(0.34, 1.4, 0.64, 1);

  /// 逐字显示里每个字的淡入、去模糊：先快后慢。
  static const Curve revealCurve = Cubic(0.215, 0.61, 0.355, 1);

  /// 扫光：光带从一头走到另一头，中间匀速、两头略慢（`Shimmer`）。
  /// 不用 [standard]：它几乎全在开头，光带一眨眼就过去了，剩下的时间是空等。
  static const Curve sweep = Cubic(0.37, 0, 0.63, 1);

  // ---- 各类浮层的动画样式 ----

  /// 弹窗、底部面板：进入用 [enter]，退出用 [exit]。
  static const AnimationStyle overlay = AnimationStyle(
    duration: normal,
    curve: enter,
    reverseDuration: fast,
    reverseCurve: exit,
  );

  /// 菜单：更轻，进入和退出都快。
  static const AnimationStyle menu = AnimationStyle(
    duration: fast,
    curve: enter,
    reverseDuration: fast,
    reverseCurve: exit,
  );
}

extension AppMotionContext on BuildContext {
  /// 尊重系统"减少动态效果"：开启时所有动画时长为 0。
  Duration motion(Duration duration) =>
      MediaQuery.disableAnimationsOf(this) ? Duration.zero : duration;

  /// 弹窗、面板、菜单用的动画样式，同样尊重"减少动态效果"。
  AnimationStyle motionStyle(AnimationStyle style) =>
      MediaQuery.disableAnimationsOf(this) ? AnimationStyle.noAnimation : style;
}

/// 统一的页面过渡：淡入 + 轻微上移，进入 [AppMotion.normal]、退出 [AppMotion.fast]。
/// iOS 不用它：保留系统的滑动返回手势。
class AppPageTransitionsBuilder extends PageTransitionsBuilder {
  const AppPageTransitionsBuilder();

  @override
  Duration get transitionDuration => AppMotion.normal;

  @override
  Duration get reverseTransitionDuration => AppMotion.fast;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return _AppPageTransition(animation: animation, child: child);
  }
}

class _AppPageTransition extends StatefulWidget {
  const _AppPageTransition({required this.animation, required this.child});

  final Animation<double> animation;
  final Widget child;

  @override
  State<_AppPageTransition> createState() => _AppPageTransitionState();
}

class _AppPageTransitionState extends State<_AppPageTransition> {
  static final _rise = Tween<Offset>(
    begin: const Offset(0, 0.02),
    end: Offset.zero,
  );

  late CurvedAnimation _curved;

  @override
  void initState() {
    super.initState();
    _curved = _curve(widget.animation);
  }

  @override
  void didUpdateWidget(_AppPageTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animation != widget.animation) {
      _curved.dispose();
      _curved = _curve(widget.animation);
    }
  }

  CurvedAnimation _curve(Animation<double> parent) => CurvedAnimation(
    parent: parent,
    curve: AppMotion.enter,
    reverseCurve: AppMotion.exit,
  );

  @override
  void dispose() {
    _curved.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _curved,
      child: SlideTransition(
        position: _rise.animate(_curved),
        child: widget.child,
      ),
    );
  }
}
