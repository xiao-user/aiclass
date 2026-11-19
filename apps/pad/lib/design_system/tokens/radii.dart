import 'package:flutter/widgets.dart';

abstract final class AppRadii {
  static const double xs = 4;

  static const double s = 8;

  static const double m = 12;

  static const double l = 16;

  static const double xl = 24;

  static const double hub = 28;

  static const BorderRadius button = BorderRadius.all(Radius.circular(l));

  static const BorderRadius book = BorderRadius.only(
    topLeft: Radius.circular(2),
    bottomLeft: Radius.circular(2),
    topRight: Radius.circular(m),
    bottomRight: Radius.circular(m),
  );

  static const BorderRadius image = BorderRadius.all(Radius.circular(s));
  static const BorderRadius control = BorderRadius.all(Radius.circular(m));
  static const BorderRadius card = BorderRadius.all(Radius.circular(l));
  static const BorderRadius panel = BorderRadius.all(Radius.circular(xl));
  static const BorderRadius hubBlock = BorderRadius.all(Radius.circular(hub));

  static const BorderRadius pill = BorderRadius.all(Radius.circular(999));

  static const BorderRadius sheet = BorderRadius.vertical(
    top: Radius.circular(xl),
  );

  static const BorderRadius tutorSheet = BorderRadius.vertical(
    top: Radius.circular(32),
  );

  static const BorderRadius studentBubble = BorderRadius.only(
    topLeft: Radius.circular(l),
    topRight: Radius.circular(l),
    bottomLeft: Radius.circular(l),
    bottomRight: Radius.circular(xs),
  );
}
