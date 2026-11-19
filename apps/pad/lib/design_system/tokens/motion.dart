import 'package:material_ui/material_ui.dart';

abstract final class AppMotion {
  static const Duration instant = Duration(milliseconds: 100);

  static const Duration fast = Duration(milliseconds: 150);

  static const Duration normal = Duration(milliseconds: 250);

  static const Duration hubPageSettle = Duration(milliseconds: 800);

  static const Duration slow = Duration(milliseconds: 400);

  static const Duration graphNodeSweep = Duration(milliseconds: 1600);
  static const Duration graphFlowRest = Duration(milliseconds: 450);

  static const Duration graphStars = Duration(seconds: 20);

  static const Duration celebrate = Duration(milliseconds: 600);

  static const Duration rise = Duration(milliseconds: 380);

  static const Duration confetti = Duration(milliseconds: 1400);

  static const Duration reveal = Duration(milliseconds: 90);

  static const Duration revealStagger = Duration(milliseconds: 30);

  static const Duration revealSpan = Duration(milliseconds: 1200);

  static const Duration shimmer = Duration(milliseconds: 1900);

  static const Curve standard = Cubic(0.2, 0, 0, 1);

  static const Curve enter = Cubic(0.05, 0.7, 0.1, 1);

  static const Curve exit = Cubic(0.3, 0, 0.8, 0.15);

  static const Curve bounce = Cubic(0.34, 1.4, 0.64, 1);

  static const Curve revealCurve = Cubic(0.215, 0.61, 0.355, 1);

  static const Curve sweep = Cubic(0.37, 0, 0.63, 1);

  static const AnimationStyle overlay = AnimationStyle(
    duration: normal,
    curve: enter,
    reverseDuration: fast,
    reverseCurve: exit,
  );

  static const AnimationStyle menu = AnimationStyle(
    duration: fast,
    curve: enter,
    reverseDuration: fast,
    reverseCurve: exit,
  );
}

extension AppMotionContext on BuildContext {
  Duration motion(Duration duration) =>
      MediaQuery.disableAnimationsOf(this) ? Duration.zero : duration;

  AnimationStyle motionStyle(AnimationStyle style) =>
      MediaQuery.disableAnimationsOf(this) ? AnimationStyle.noAnimation : style;
}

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
