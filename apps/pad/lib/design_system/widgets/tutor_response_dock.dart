import 'package:flutter/widgets.dart';

import '../app_colors.dart';
import '../tokens.dart';
import 'tutor_composer.dart';

/// Content-sized bottom sheet; only its accessible handle resizes it.
class AppTutorResponseDock extends StatefulWidget {
  const AppTutorResponseDock({
    super.key,
    required this.child,
    required this.resizeLabel,
    required this.expandHint,
    required this.collapseHint,
  });
  final Widget child;
  final String resizeLabel;
  final String expandHint;
  final String collapseHint;
  @override
  State<AppTutorResponseDock> createState() => _AppTutorResponseDockState();
}

class _AppTutorResponseDockState extends State<AppTutorResponseDock> {
  final _surface = GlobalKey();
  double? _height;
  void _resize(double delta, double min, double max) {
    final current =
        _height ??
        (_surface.currentContext?.findRenderObject() as RenderBox?)
            ?.size
            .height ??
        min;
    setState(() => _height = (current + delta).clamp(min, max));
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final max = bounds.maxHeight;
      final min =
          (AppSizes.minTouchTarget + MediaQuery.paddingOf(context).bottom)
              .clamp(0.0, max);
      final collapsed = _height != null && _height! <= min;
      void toggle() => setState(() => _height = collapsed ? null : min);
      final handle = Semantics(
        label: widget.resizeLabel,
        button: true,
        hint: collapsed ? widget.expandHint : widget.collapseHint,
        onTap: toggle,
        onIncrease: () => _resize(AppSizes.buttonLarge, min, max),
        onDecrease: () => _resize(-AppSizes.buttonLarge, min, max),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: toggle,
          onVerticalDragUpdate: (event) => _resize(-event.delta.dy, min, max),
          child: SizedBox(
            height: AppSizes.minTouchTarget,
            width: double.infinity,
            child: Center(
              child: DecoratedBox(
                decoration: ShapeDecoration(
                  color: context.colors.onSurface.withValues(alpha: 0.2),
                  shape: AppShapes.pill,
                ),
                child: const SizedBox(
                  width: AppSizes.tutorDockHandleWidth,
                  height: AppSizes.tutorDockHandleHeight,
                ),
              ),
            ),
          ),
        ),
      );
      final contents = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          handle,
          Flexible(
            child: ExcludeSemantics(
              excluding: collapsed,
              child: IgnorePointer(
                ignoring: collapsed,
                child: SingleChildScrollView(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.xl,
                      0,
                      AppSpacing.xl,
                      AppSpacing.xl,
                    ),
                    child: SizedBox(
                      width: double.infinity,
                      child: widget.child,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
      return ConstrainedBox(
        key: _surface,
        constraints: BoxConstraints(maxHeight: max),
        child: AppTutorResponsePanel(
          scrollable: false,
          floating: true,
          padding: EdgeInsets.zero,
          child: SizedBox(
            height: _height?.clamp(min, max),
            width: double.infinity,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: _height == null
                    ? max *
                          AppSizes.tutorDockDefaultShare /
                          AppSizes.tutorDockMaxShare
                    : max,
              ),
              child: SafeArea(top: false, child: contents),
            ),
          ),
        ),
      );
    },
  );
}
