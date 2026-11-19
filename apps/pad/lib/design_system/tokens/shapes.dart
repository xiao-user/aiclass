import 'package:flutter/widgets.dart';

import 'radii.dart';

abstract final class AppShapes {
  static const RoundedSuperellipseBorder book = RoundedSuperellipseBorder(
    borderRadius: AppRadii.book,
  );

  static Path bookPages(
    Rect rect, {
    required double inset,
    required double bindingWidth,
  }) => Path.combine(
    PathOperation.intersect,
    Path()
      ..addRSuperellipse(AppRadii.book.toRSuperellipse(rect).deflate(inset)),
    Path()..addRect(
      Rect.fromLTRB(
        rect.left + bindingWidth,
        rect.top,
        rect.right,
        rect.bottom,
      ),
    ),
  );

  static Path bookBinding(Rect rect, {required double width}) => book
      .copyWith(borderRadius: BorderRadius.all(AppRadii.book.bottomLeft))
      .getOuterPath(Rect.fromLTWH(rect.left, rect.top, width, rect.height));

  static const RoundedSuperellipseBorder image = RoundedSuperellipseBorder(
    borderRadius: AppRadii.image,
  );

  static const RoundedSuperellipseBorder button = RoundedSuperellipseBorder(
    borderRadius: AppRadii.button,
  );

  static const RoundedSuperellipseBorder control = RoundedSuperellipseBorder(
    borderRadius: AppRadii.control,
  );

  static const RoundedSuperellipseBorder card = RoundedSuperellipseBorder(
    borderRadius: AppRadii.card,
  );

  static const RoundedSuperellipseBorder panel = RoundedSuperellipseBorder(
    borderRadius: AppRadii.panel,
  );

  static const RoundedSuperellipseBorder hubBlock = RoundedSuperellipseBorder(
    borderRadius: AppRadii.hubBlock,
  );

  static const RoundedSuperellipseBorder sheet = RoundedSuperellipseBorder(
    borderRadius: AppRadii.sheet,
  );

  static const RoundedSuperellipseBorder tutorSheet = RoundedSuperellipseBorder(
    borderRadius: AppRadii.tutorSheet,
  );

  static const StadiumBorder pill = StadiumBorder();

  static RoundedSuperellipseBorder of(
    BorderRadiusGeometry radius, {
    BorderSide side = BorderSide.none,
  }) => RoundedSuperellipseBorder(borderRadius: radius, side: side);

  static BorderRadiusGeometry radiusOf(
    ShapeBorder shape, {
    BorderRadiusGeometry fallback = AppRadii.control,
  }) => shape is RoundedSuperellipseBorder ? shape.borderRadius : fallback;

  static ShapeBorder withSide(ShapeBorder shape, BorderSide side) =>
      shape is OutlinedBorder ? shape.copyWith(side: side) : shape;
}
