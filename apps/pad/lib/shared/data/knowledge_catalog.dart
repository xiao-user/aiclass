import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/knowledge_point.dart';

/// 内置的知识点目录（初中数学，按人教版章节组织）。
///
/// M1 随包发布；接入网关后改为按教材版本从服务端下发并缓存。
class KnowledgeCatalog {
  KnowledgeCatalog(Iterable<KnowledgePoint> points)
    : _byId = {for (final p in points) p.id: p};

  final Map<String, KnowledgePoint> _byId;

  static const assetPath = 'assets/data/knowledge_points.json';

  static Future<KnowledgeCatalog> load(AssetBundle bundle) async {
    final raw = await bundle.loadString(assetPath);
    final json = jsonDecode(raw) as Map<String, dynamic>;
    final points = (json['points'] as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .map(KnowledgePoint.fromJson);
    return KnowledgeCatalog(points);
  }

  List<KnowledgePoint> get all => _byId.values.toList(growable: false);

  KnowledgePoint? byId(String id) => _byId[id];

  /// 找不到时显示 id 本身，避免界面出现空白。
  String nameOf(String id) => _byId[id]?.name ?? id;
}

final knowledgeCatalogProvider = FutureProvider<KnowledgeCatalog>(
  (ref) => KnowledgeCatalog.load(rootBundle),
);
