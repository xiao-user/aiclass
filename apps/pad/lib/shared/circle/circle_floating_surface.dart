import 'package:flutter/widgets.dart';

import '../../design_system/design_system.dart';

/// 同一张浮面由胶囊变成面板；隐藏内容仍挂载，网络会话不会随动画重建。
class CircleFloatingSurface extends StatefulWidget {
  const CircleFloatingSurface({
    super.key,
    required this.capsuleRect,
    required this.panelRect,
    required this.expanded,
    required this.capsule,
    required this.panel,
    required this.onExpanded,
  });
  final Rect capsuleRect, panelRect;
  final bool expanded;
  final Widget capsule;
  final Widget panel;
  final VoidCallback onExpanded;

  @override
  State<CircleFloatingSurface> createState() => _CircleFloatingSurfaceState();
}

class _CircleFloatingSurfaceState extends State<CircleFloatingSurface>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animation = AnimationController(vsync: this)
    ..addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && widget.expanded && _animation.value == 1) {
            widget.onExpanded();
          }
        });
      }
    });

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(CircleFloatingSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.expanded != widget.expanded) _sync();
  }

  void _sync() {
    final target = widget.expanded ? 1.0 : 0.0;
    final duration = context.motion(AppMotion.slow);
    if (duration == Duration.zero) {
      _animation.value = target;
    } else {
      _animation.animateTo(target, duration: duration);
    }
  }

  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _animation,
    builder: (context, _) {
      final t = _animation.value;
      // 回弹仅用于几何；交互、淡入与可见通知仍按完整的 400ms 时间线推进。
      final geometry = AppSprings.gentle.transform(t);
      return Positioned.fromRect(
        rect: Rect.lerp(widget.capsuleRect, widget.panelRect, geometry)!,
        child: AppFloatingPanel(
          key: const ValueKey('circle-floating-frame'),
          backgroundColor: context.colors.surface,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Offstage(
                offstage: t == 0,
                child: ExcludeSemantics(
                  excluding: t < 1,
                  child: IgnorePointer(
                    ignoring: t < 1,
                    child: Opacity(
                      opacity: ((t - .3) / .7).clamp(0, 1),
                      child: OverflowBox(
                        alignment: Alignment.topLeft,
                        minWidth: widget.panelRect.width,
                        maxWidth: widget.panelRect.width,
                        minHeight: widget.panelRect.height,
                        maxHeight: widget.panelRect.height,
                        child: widget.panel,
                      ),
                    ),
                  ),
                ),
              ),
              if (t < 1)
                Align(
                  alignment: Alignment.topLeft,
                  child: SizedBox.fromSize(
                    size: widget.capsuleRect.size,
                    child: Opacity(
                      opacity: (1 - t * 3).clamp(0, 1),
                      child: IgnorePointer(
                        ignoring: widget.expanded,
                        child: ExcludeSemantics(
                          excluding: widget.expanded,
                          child: widget.capsule,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}
