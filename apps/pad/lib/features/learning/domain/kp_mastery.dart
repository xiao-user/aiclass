import 'dart:math' as math;

import 'package:freezed_annotation/freezed_annotation.dart';

import '../../review/review.dart';

part 'kp_mastery.freezed.dart';
part 'kp_mastery.g.dart';

@freezed
abstract class KpMastery with _$KpMastery {
  const KpMastery._();

  const factory KpMastery({
    required String kpId,

    required double theta,

    @Default(0) double n,
    DateTime? lastAt,

    @Default(<bool>[]) List<bool> recent,

    ReviewState? review,

    DateTime? masteredAt,
  }) = _KpMastery;

  factory KpMastery.fromJson(Map<String, dynamic> json) =>
      _$KpMasteryFromJson(json);

  double get mastery => sigmoid(theta);

  bool get hasEvidence => n > 0;
}

double sigmoid(double x) => 1 / (1 + math.exp(-x));
