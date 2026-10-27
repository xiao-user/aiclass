import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import '../feedback/app_feedback.dart';
import '../motion/spring.dart';
import '../tokens.dart';

/// 五个枢纽页的翻页状态：当前的连续位置（0 = 第一页，1.4 = 第二页和第三页之间）和"别翻"的登记处。
///
/// 由外壳（`HubShell`）创建并放进 [HubPagerScope]：[HubPager] 写位置，`HubDock` 读位置，
/// [HubSwipeLock] 登记手指。
class HubPagerController {
  HubPagerController(double initial)
    : position = ValueNotifier<double>(initial);

  /// 连续位置：手指拖动或滑动动画时每一帧都变；落定时是整数。
  final ValueNotifier<double> position;

  /// 按下时落在 [HubSwipeLock] 里的手指：这几根手指不参与翻页。
  final Set<int> lockedPointers = <int>{};

  void dispose() => position.dispose();
}

/// 把 [HubPagerController] 递给下面的 [HubPager] 和 [HubSwipeLock]。
class HubPagerScope extends InheritedWidget {
  const HubPagerScope({
    super.key,
    required this.controller,
    required super.child,
  });

  final HubPagerController controller;

  /// 没有翻页容器时（单个页面的测试、功能区）返回 null。不建立依赖：控制器不会换。
  static HubPagerController? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<HubPagerScope>()?.controller;

  @override
  bool updateShouldNotify(HubPagerScope oldWidget) =>
      controller != oldWidget.controller;
}

/// 包住自己要**横向拖动**的区域（图谱画布、草稿纸一类）：手指在这块区域里按下，
/// 这一次触摸不参与翻页，横向拖动就是控件自己的平移 / 绘制。没有翻页容器时什么也不做。
///
/// 为什么需要它：翻页的横向拖动手势比缩放手势更早（拖动的阈值 18、缩放的平移阈值 36）认定自己赢了，
/// 不登记的话画布的横向平移会变成翻页。
class HubSwipeLock extends StatelessWidget {
  const HubSwipeLock({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final controller = HubPagerScope.maybeOf(context);
    if (controller == null) return child;
    // 里层的 Listener 比外层的翻页手势先收到按下事件：先登记，翻页的识别器再检查
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (event) => controller.lockedPointers.add(event.pointer),
      onPointerUp: (event) => controller.lockedPointers.remove(event.pointer),
      onPointerCancel: (event) =>
          controller.lockedPointers.remove(event.pointer),
      child: child,
    );
  }
}

/// 五个枢纽页的容器：`StatefulShellRoute` 的 `navigatorContainerBuilder` 里用它代替 `IndexedStack`。
///
/// 五个分支的导航器同时挂载（状态不丢），按连续位置左右平移，同一时刻最多露出相邻的两页；
/// 手指左右拖动时页面跟着走，松手后滑到位。规范见 docs/product/06-hub-style.md 第 6.1 节。
///
/// - **松手**：快划（> [flingVelocity] dp/s）或拖过一半，翻到相邻那一页，否则弹回；一次只翻一页；
///   两头再往外拖有阻尼（橡皮筋）。翻定时才切换路由（[onChanged]：地址、坞的选中项、读屏焦点这时才变），
///   拖到一半不改路由；翻页发 `FeedbackEvent.tab`（只一次）。松手后用 [AppMotion.hubPageSettle]
///   和 [AppSprings.snappy] 轻微过冲回弹，期间只显示本次拖动的两页。
/// - **点坞切换**（路由从外面变了）：位置滑到新的一页；隔着几页时只露出起点和终点两页，中间的页不闪过
/// - "减少动态效果"：手指仍然带着页面走（那是直接操作），松手和点坞后直接到位
class HubPager extends StatefulWidget {
  const HubPager({
    super.key,
    required this.currentIndex,
    required this.onChanged,
    required this.children,
  });

  /// 路由当前所在的分支。
  final int currentIndex;

  /// 手指把页面翻到了 [index]（松手时调用）：外面据此切换路由。
  final ValueChanged<int> onChanged;

  /// 每个分支的导航器，顺序同坞。
  final List<Widget> children;

  /// 快划的速度（dp/s）：超过它就翻页，不管拖了多远。
  static const double flingVelocity = 700;

  /// 两头往外拖时最多露出多少页的宽度（橡皮筋的上限）。
  static const double overscrollLimit = 0.25;

  @override
  State<HubPager> createState() => _HubPagerState();
}

class _HubPagerState extends State<HubPager>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController.unbounded(
    vsync: this,
  );
  HubPagerController? _scope;

  /// 这次拖动开始时最近的一页：只能翻到它的相邻页。
  int _base = 0;

  /// 手指实际走到的位置（没有阻尼的）；显示的位置由它换算。
  double _raw = 0;
  bool _dragging = false;

  /// 手指松开后正在滑向的页（已经通知外面切换路由，等路由回来时不再重复动画）。
  int? _settlingTo;

  /// 点坞隔着几页切换时的起点和终点：这段动画里只露出这两页。
  int? _jumpFrom;
  int? _jumpTo;

  /// 松手回弹时只显示原来的两页，过冲不带出第三页。
  Set<int>? _releasePages;

  int get _last => widget.children.length - 1;

  @override
  void initState() {
    super.initState();
    _controller.value = widget.currentIndex.toDouble();
    _controller.addListener(_publish);
    _controller.addStatusListener(_onStatus);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scope = HubPagerScope.maybeOf(context);
  }

  @override
  void didUpdateWidget(HubPager oldWidget) {
    super.didUpdateWidget(oldWidget);
    final index = widget.currentIndex;
    if (index == oldWidget.currentIndex) return;
    // 手指翻页松手时我们自己通知过外面：动画已经在走
    if (_settlingTo == index || _dragging) return;
    // 在构建期间不能通知坞重建：等这一帧画完再动
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.currentIndex == index && !_dragging) {
        _animateTo(index);
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _publish() => _scope?.position.value = _controller.value;

  void _onStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed &&
        status != AnimationStatus.dismissed) {
      return;
    }
    _settlingTo = null;
    if ((_jumpFrom != null || _releasePages != null) && mounted) {
      setState(() {
        _jumpFrom = _jumpTo = null;
        _releasePages = null;
      });
    }
  }

  /// 滑到 [index]（路由从外面变了，或者手指松开）。
  void _animateTo(int index, {bool released = false}) {
    final from = _controller.value;
    final duration = context.motion(
      released ? AppMotion.hubPageSettle : AppMotion.normal,
    );
    final far = (index - from).abs() > 1.001;
    final jump = !released && far && duration != Duration.zero;
    if (released || jump || _jumpFrom != null || _releasePages != null) {
      setState(() {
        _jumpFrom = jump ? from.round() : null;
        _jumpTo = jump ? index : null;
        _releasePages = released && duration != Duration.zero
            ? {
                (from < index ? from.floor() : from.ceil()).clamp(0, _last),
                index,
              }
            : null;
      });
    }
    if (duration == Duration.zero) {
      _controller.value = index.toDouble();
      _settlingTo = null;
      return;
    }
    _controller.animateTo(
      index.toDouble(),
      duration: duration,
      curve: released ? AppSprings.snappy.curve : AppMotion.enter,
    );
  }

  // ---- 手势 ----

  void _onDragStart(DragStartDetails details) {
    _dragging = true;
    _settlingTo = null;
    if (_jumpFrom != null || _releasePages != null) {
      setState(() {
        _jumpFrom = _jumpTo = null;
        _releasePages = null;
      });
    }
    _controller.stop();
    _base = _controller.value.round().clamp(0, _last);
    _raw = _controller.value;
  }

  void _onDragUpdate(DragUpdateDetails details) {
    _raw -= (details.primaryDelta ?? 0) / (context.size?.width ?? 1);
    _controller.value = _shape(_raw);
  }

  /// 手指走到 [raw] 时页面显示在哪：只能翻到相邻的页；第一页再往右、最后一页再往左是橡皮筋。
  double _shape(double raw) {
    const limit = HubPager.overscrollLimit;
    final low = math.max(0, _base - 1).toDouble();
    final high = math.min(_last, _base + 1).toDouble();
    if (raw < low) {
      return low > 0 ? low : -limit * (1 - math.exp(raw / limit));
    }
    if (raw > high) {
      return high < _last
          ? high
          : _last + limit * (1 - math.exp(-(raw - _last) / limit));
    }
    return raw;
  }

  void _onDragEnd(DragEndDetails details) {
    _dragging = false;
    final velocity = details.primaryVelocity ?? 0;
    final position = _controller.value;
    var target = position.round();
    if (velocity.abs() > HubPager.flingVelocity) {
      // 手指往左划（速度为负）是去后一页；已经拖过去的不会被反方向的快划拉回两页
      target = velocity < 0
          ? math.max(position.ceil(), _base)
          : math.min(position.floor(), _base);
    }
    final low = math.max(0, _base - 1);
    final high = math.min(_last, _base + 1);
    _settle(target.clamp(low, high));
  }

  void _settle(int target) {
    if (target != widget.currentIndex) {
      _settlingTo = target;
      context.feedback.fire(FeedbackEvent.tab);
      widget.onChanged(target);
    } else {
      _settlingTo = null;
    }
    _animateTo(target, released: true);
  }

  Map<Type, GestureRecognizerFactory> get _gestures => {
    _PagerDragRecognizer:
        GestureRecognizerFactoryWithHandlers<_PagerDragRecognizer>(
          () => _PagerDragRecognizer(
            isLocked: (pointer) =>
                _scope?.lockedPointers.contains(pointer) ?? false,
          ),
          (recognizer) {
            recognizer
              ..onStart = _onDragStart
              ..onUpdate = _onDragUpdate
              ..onEnd = _onDragEnd;
          },
        ),
  };

  // ---- 摆放 ----

  /// 第 [i] 页现在在哪：相对本页容器的横向偏移（以页宽为单位，0 = 正好盖住）和是否露出来。
  (double, bool) _place(int i, double position) {
    final from = _jumpFrom;
    final to = _jumpTo;
    if (from != null && to != null) {
      // 点坞隔着几页：只有起点和终点两页在动，进度 0（起点）→ 1（终点）
      final t = ((position - from) / (to - from)).clamp(0.0, 1.0);
      final sign = (to - from).sign.toDouble();
      if (i == from) return (-sign * t, true);
      if (i == to) return (sign * (1 - t), true);
      return (0, false);
    }
    final offset = i - position;
    return (
      offset,
      offset.abs() < 1 && (_releasePages == null || _releasePages!.contains(i)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return RawGestureDetector(
      behavior: HitTestBehavior.translucent,
      gestures: _gestures,
      child: ClipRect(
        child: Stack(
          fit: StackFit.expand,
          children: [
            for (var i = 0; i < widget.children.length; i++)
              KeyedSubtree(
                key: ValueKey<int>(i),
                child: AnimatedBuilder(
                  animation: _controller,
                  // 页面本身不重建：每一帧只改平移
                  child: RepaintBoundary(child: widget.children[i]),
                  builder: (context, child) {
                    final (offset, visible) = _place(i, _controller.value);
                    // 不管露不露出来，结构都一样：换结构会丢掉页面的状态
                    return Offstage(
                      offstage: !visible,
                      child: TickerMode(
                        enabled: visible,
                        child: FractionalTranslation(
                          translation: Offset(offset, 0),
                          child: child,
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// 翻页用的横向拖动识别器：按下时落在 [HubSwipeLock] 里的手指不参与。
class _PagerDragRecognizer extends HorizontalDragGestureRecognizer {
  _PagerDragRecognizer({required this.isLocked});

  final bool Function(int pointer) isLocked;

  @override
  bool isPointerAllowed(PointerEvent event) =>
      !isLocked(event.pointer) && super.isPointerAllowed(event);
}
