import 'dart:math' as math;

import 'package:freezed_annotation/freezed_annotation.dart';

import '../../review/review.dart';

part 'kp_mastery.freezed.dart';
part 'kp_mastery.g.dart';

/// 学生在一个知识点上的学情（docs/product/04-learning-system.md 第 4 节）。
///
/// 只有**有作答证据**的知识点才会存下来；没有记录就是"还没练过"，掌握度按年级先验算。
@freezed
abstract class KpMastery with _$KpMastery {
  const KpMastery._();

  const factory KpMastery({
    required String kpId,

    /// 能力值 θ（对数几率）。掌握度 = σ(θ)。
    required double theta,

    /// 证据量：有效作答的次数（带权）。
    @Default(0) double n,
    DateTime? lastAt,

    /// 最近几次是否答对（最新的在后面，最多保留 5 个）：判断"卡点"用。
    @Default(<bool>[]) List<bool> recent,

    /// 达到"有把握"之后的知识点级间隔复习（规则同错题复习，[ReviewScheduler]）。
    ReviewState? review,

    /// 通过了间隔复习最后一级（30 天）的时间；有它才算"已掌握"。
    DateTime? masteredAt,
  }) = _KpMastery;

  factory KpMastery.fromJson(Map<String, dynamic> json) =>
      _$KpMasteryFromJson(json);

  /// 掌握度 0～1：解一道中等难度的题的把握。
  double get mastery => sigmoid(theta);

  bool get hasEvidence => n > 0;
}

double sigmoid(double x) => 1 / (1 + math.exp(-x));
