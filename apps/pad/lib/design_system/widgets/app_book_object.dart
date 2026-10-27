import 'package:flutter/widgets.dart';

import '../motion/book_geometry.dart';
import '../motion/spring.dart';
import '../tokens/book.dart';
import '../tokens/palette.dart';
import '../tokens/shapes.dart';

/// 实体书绘制：相机/厚度由纯几何提供，封面保留独立静态缓存。
///
/// 按压是这一本自己的弹簧（和按钮的 PressDepth 同一条 [AppSprings.snappy]）：
/// 按下去陷、松手弹回；父级只告诉"现在是不是按着"，不必每帧重建整排书。
class AppBookObject extends StatefulWidget {
  const AppBookObject({
    super.key,
    required this.width,
    required this.height,
    required this.color,
    required this.distance,
    required this.child,
    this.pressed = false,
    this.onOpen,
    this.cameraOffset,
  });

  final double width, height, distance;
  final double? cameraOffset;
  final AppBookColor color;
  final bool pressed;
  final Widget child;
  final VoidCallback? onOpen;

  @override
  State<AppBookObject> createState() => _AppBookObjectState();
}

class _AppBookObjectState extends State<AppBookObject>
    with SingleTickerProviderStateMixin {
  /// 0 = 没按，1 = 按到底；弹簧回弹时会略过头。
  late final AnimationController _press = AnimationController.unbounded(
    vsync: this,
    value: widget.pressed ? 1 : 0,
  );

  @override
  void didUpdateWidget(AppBookObject old) {
    super.didUpdateWidget(old);
    if (widget.pressed == old.pressed) return;
    final target = widget.pressed ? 1.0 : 0.0;
    if (context.reduceMotion) {
      _press.value = target;
    } else {
      _press.animateTo(
        target,
        duration: AppSprings.snappy.duration,
        curve: AppSprings.snappy.curve,
      );
    }
  }

  @override
  void dispose() {
    _press.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = context.reduceMotion;
    return AnimatedBuilder(
      animation: _press,
      child: widget.child,
      builder: (context, child) {
        final geometry = AppBookGeometry(
          size: Size(widget.width, widget.height),
          distance: widget.distance,
          cameraOffset: widget.cameraOffset,
          pressAmount: _press.value,
          reduceMotion: reduceMotion,
        );
        return SizedBox(
          width: widget.width,
          height: widget.height,
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            excludeFromSemantics: true,
            // 正面的手势仍由内部系统控件处理，这里补齐实体侧面的命中。
            onTapUp: widget.onOpen == null
                ? null
                : (details) {
                    if (geometry.contains(details.localPosition)) {
                      widget.onOpen!();
                    }
                  },
            child: CustomPaint(
              painter: _BookObjectPainter(widget.color, geometry),
              child: Transform(
                transform: geometry.transform,
                // ClipRSuperellipse 只检查外接矩形；路径裁剪同时约束真实命中。
                child: ClipPath(clipper: const _BookClipper(), child: child),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _BookClipper extends CustomClipper<Path> {
  const _BookClipper();
  @override
  Path getClip(Size size) => AppShapes.book.getOuterPath(Offset.zero & size);
  @override
  bool shouldReclip(_BookClipper oldClipper) => false;
}

class _BookObjectPainter extends CustomPainter {
  const _BookObjectPainter(this.color, this.geometry);
  final AppBookColor color;
  final AppBookGeometry geometry;

  Path _path(List<Offset> points) => Path()..addPolygon(points, true);

  @override
  void paint(Canvas canvas, Size size) {
    final selected = geometry.selection;
    final ground = _path(geometry.shadowOutline);
    // 单层投影：几何按选中程度缩小轮廓，再向右下偏移。
    final offset = Offset(
      AppBookMetrics.restingShadowOffsetX +
          (AppBookMetrics.selectedShadowOffsetX -
                  AppBookMetrics.restingShadowOffsetX) *
              selected,
      AppBookMetrics.restingShadowOffsetY +
          (AppBookMetrics.selectedShadowOffsetY -
                  AppBookMetrics.restingShadowOffsetY) *
              selected,
    );
    final blur =
        AppBookMetrics.restingShadowBlur +
        (AppBookMetrics.selectedShadowBlur - AppBookMetrics.restingShadowBlur) *
            selected;
    canvas.drawPath(
      ground.shift(offset),
      Paint()
        ..color =
            Color.lerp(
              AppBookMetrics.shadow,
              AppBookMetrics.selectedShadow,
              selected,
            )!.withValues(
              alpha:
                  AppBookMetrics.restingShadowAlpha +
                  (AppBookMetrics.liftedShadowAlpha -
                          AppBookMetrics.restingShadowAlpha) *
                      selected,
            )
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur),
    );

    final materialBounds = Rect.fromPoints(
      geometry.project(0, 0, 0),
      geometry.project(size.width, size.height, 0),
    );
    final coverPaint = Paint()
      ..shader = color.gradient.createShader(materialBounds);
    final paperPaint = Paint()
      ..color = Color.lerp(AppPalette.paperWhite, AppBookMetrics.shadow, .04)!;
    for (final surface in geometry.surfaces) {
      canvas.drawPath(
        _path(surface.points),
        surface.kind == AppBookSurfaceKind.paper ? paperPaint : coverPaint,
      );
    }
  }

  @override
  bool shouldRepaint(_BookObjectPainter old) =>
      old.color != color || old.geometry.transform != geometry.transform;
}
