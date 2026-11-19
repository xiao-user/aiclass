import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import '../feedback/app_feedback.dart';
import '../motion/spring.dart';
import '../tokens.dart';

class HubPagerController {
  HubPagerController(double initial)
    : position = ValueNotifier<double>(initial);

  final ValueNotifier<double> position;

  final Set<int> lockedPointers = <int>{};

  void dispose() => position.dispose();
}

class HubPagerScope extends InheritedWidget {
  const HubPagerScope({
    super.key,
    required this.controller,
    required super.child,
  });

  final HubPagerController controller;

  static HubPagerController? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<HubPagerScope>()?.controller;

  @override
  bool updateShouldNotify(HubPagerScope oldWidget) =>
      controller != oldWidget.controller;
}

class HubSwipeLock extends StatelessWidget {
  const HubSwipeLock({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final controller = HubPagerScope.maybeOf(context);
    if (controller == null) return child;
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

class HubPager extends StatefulWidget {
  const HubPager({
    super.key,
    required this.currentIndex,
    required this.onChanged,
    required this.children,
  });

  final int currentIndex;

  final ValueChanged<int> onChanged;

  final List<Widget> children;

  static const double flingVelocity = 700;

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

  int _base = 0;

  double _raw = 0;
  bool _dragging = false;

  int? _settlingTo;

  int? _jumpFrom;
  int? _jumpTo;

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
    if (_settlingTo == index || _dragging) return;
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

  (double, bool) _place(int i, double position) {
    final from = _jumpFrom;
    final to = _jumpTo;
    if (from != null && to != null) {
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
                  child: RepaintBoundary(child: widget.children[i]),
                  builder: (context, child) {
                    final (offset, visible) = _place(i, _controller.value);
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

class _PagerDragRecognizer extends HorizontalDragGestureRecognizer {
  _PagerDragRecognizer({required this.isLocked});

  final bool Function(int pointer) isLocked;

  @override
  bool isPointerAllowed(PointerEvent event) =>
      !isLocked(event.pointer) && super.isPointerAllowed(event);
}
