import 'package:material_ui/material_ui.dart';

import '../tokens.dart';

class SuperellipseInputBorder extends InputBorder {
  const SuperellipseInputBorder({
    super.borderSide = const BorderSide(),
    this.borderRadius = AppRadii.control,
  });

  final BorderRadius borderRadius;

  @override
  bool get isOutline => true;

  @override
  SuperellipseInputBorder copyWith({
    BorderSide? borderSide,
    BorderRadius? borderRadius,
  }) => SuperellipseInputBorder(
    borderSide: borderSide ?? this.borderSide,
    borderRadius: borderRadius ?? this.borderRadius,
  );

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(borderSide.strokeInset);

  @override
  SuperellipseInputBorder scale(double t) => SuperellipseInputBorder(
    borderSide: borderSide.scale(t),
    borderRadius: borderRadius * t,
  );

  @override
  ShapeBorder? lerpFrom(ShapeBorder? a, double t) {
    if (a is SuperellipseInputBorder) {
      return SuperellipseInputBorder(
        borderSide: BorderSide.lerp(a.borderSide, borderSide, t),
        borderRadius: BorderRadius.lerp(a.borderRadius, borderRadius, t)!,
      );
    }
    return super.lerpFrom(a, t);
  }

  @override
  ShapeBorder? lerpTo(ShapeBorder? b, double t) {
    if (b is SuperellipseInputBorder) {
      return SuperellipseInputBorder(
        borderSide: BorderSide.lerp(borderSide, b.borderSide, t),
        borderRadius: BorderRadius.lerp(borderRadius, b.borderRadius, t)!,
      );
    }
    return super.lerpTo(b, t);
  }

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      Path()..addRSuperellipse(
        borderRadius
            .resolve(textDirection)
            .toRSuperellipse(rect)
            .deflate(borderSide.strokeInset),
      );

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => Path()
    ..addRSuperellipse(
      borderRadius.resolve(textDirection).toRSuperellipse(rect),
    );

  @override
  void paintInterior(
    Canvas canvas,
    Rect rect,
    Paint paint, {
    TextDirection? textDirection,
  }) => canvas.drawRSuperellipse(
    borderRadius.resolve(textDirection).toRSuperellipse(rect),
    paint,
  );

  @override
  bool get preferPaintInterior => true;

  @override
  void paint(
    Canvas canvas,
    Rect rect, {
    double? gapStart,
    double gapExtent = 0.0,
    double gapPercentage = 0.0,
    TextDirection? textDirection,
  }) {
    if (borderSide.style == BorderStyle.none) return;
    canvas.drawRSuperellipse(
      borderRadius
          .resolve(textDirection)
          .toRSuperellipse(rect)
          .inflate(borderSide.strokeOffset / 2),
      borderSide.toPaint(),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other.runtimeType != runtimeType) return false;
    return other is SuperellipseInputBorder &&
        other.borderSide == borderSide &&
        other.borderRadius == borderRadius;
  }

  @override
  int get hashCode => Object.hash(borderSide, borderRadius);
}
