// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'kp_mastery.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_KpMastery _$KpMasteryFromJson(Map<String, dynamic> json) => _KpMastery(
  kpId: json['kpId'] as String,
  theta: (json['theta'] as num).toDouble(),
  n: (json['n'] as num?)?.toDouble() ?? 0,
  lastAt: json['lastAt'] == null
      ? null
      : DateTime.parse(json['lastAt'] as String),
  recent:
      (json['recent'] as List<dynamic>?)?.map((e) => e as bool).toList() ??
      const <bool>[],
  review: json['review'] == null
      ? null
      : ReviewState.fromJson(json['review'] as Map<String, dynamic>),
  masteredAt: json['masteredAt'] == null
      ? null
      : DateTime.parse(json['masteredAt'] as String),
);

Map<String, dynamic> _$KpMasteryToJson(_KpMastery instance) =>
    <String, dynamic>{
      'kpId': instance.kpId,
      'theta': instance.theta,
      'n': instance.n,
      'lastAt': ?instance.lastAt?.toIso8601String(),
      'recent': instance.recent,
      'review': ?instance.review?.toJson(),
      'masteredAt': ?instance.masteredAt?.toIso8601String(),
    };
