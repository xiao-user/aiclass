import 'package:flutter/widgets.dart';

abstract final class AppSpacing {
  static const double xs = 4;

  static const double s = 8;

  static const double m = 12;

  static const double l = 16;

  static const double xl = 24;

  static const double xxl = 32;

  static const double xxxl = 48;
}

abstract final class AppInsets {
  static const EdgeInsets card = EdgeInsets.all(AppSpacing.l);

  static const EdgeInsets cardRoomy = EdgeInsets.all(AppSpacing.xl);

  static const EdgeInsets dialog = EdgeInsets.all(AppSpacing.xl);

  static const EdgeInsets tag = EdgeInsets.symmetric(
    horizontal: AppSpacing.m,
    vertical: AppSpacing.xs,
  );

  static const EdgeInsets actionBar = EdgeInsets.fromLTRB(
    AppSpacing.xl,
    AppSpacing.s,
    AppSpacing.xl,
    AppSpacing.l,
  );

  static const EdgeInsets bottomPanel = EdgeInsets.symmetric(
    horizontal: AppSpacing.l,
    vertical: AppSpacing.m,
  );

  static const EdgeInsets callout = EdgeInsets.all(AppSpacing.m);

  static const EdgeInsets banner = EdgeInsets.symmetric(
    horizontal: AppSpacing.l,
    vertical: AppSpacing.s,
  );
}
