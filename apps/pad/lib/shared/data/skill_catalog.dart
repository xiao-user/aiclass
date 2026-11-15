import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/skill.dart';
import 'knowledge_catalog.dart';

/// 内置的细分知识点目录：每个章级知识点下面更具体的知识点。数学是教研整理的（人教版），
/// 别的八科是教材目录里的课 / 节（docs/tech/multi-subject.md 第 6.1 节）。
///
/// 随包发布，只读。数学数据文件的说明和约束见 docs/product/features/knowledge-graph.md 的"数据"一节。
class SkillCatalog {
  SkillCatalog(Iterable<Skill> skills)
    : _all = List.unmodifiable(skills),
      _byId = {for (final s in skills) s.id: s},
      _byKp = _groupByKp(skills),
      _confused = _confusedBothWays(skills),
      _requiredBy = _reverse(skills);

  final List<Skill> _all;
  final Map<String, Skill> _byId;
  final Map<String, List<Skill>> _byKp;
  final Map<String, List<String>> _confused;
  final Map<String, List<String>> _requiredBy;

  static const assetPath = 'assets/data/skill_graph.json';

  static SkillCatalog parse(String raw) => SkillCatalog(parseSkills(raw));

  /// 一个目录文件里的细则（数学的 skill_graph.json 和各科文件都是 `skills` 数组）。
  static Iterable<Skill> parseSkills(String raw) {
    final json = jsonDecode(raw) as Map<String, dynamic>;
    return (json['skills'] as List<dynamic>).cast<Map<String, dynamic>>().map(
      Skill.fromJson,
    );
  }

  static Future<SkillCatalog> load(AssetBundle bundle) async => SkillCatalog([
    ...parseSkills(await bundle.loadString(assetPath)),
    for (final subject in KnowledgeCatalog.importedSubjects)
      ...parseSkills(
        await bundle.loadString(KnowledgeCatalog.subjectAssetPath(subject)),
      ),
  ]);

  List<Skill> get all => _all;

  Skill? byId(String id) => _byId[id];

  /// 一个章级知识点下的细分知识点，按教材顺序。
  List<Skill> ofKp(String kpId) => _byKp[kpId] ?? const <Skill>[];

  /// 找不到时显示 id 本身，避免界面出现空白。
  String nameOf(String id) => _byId[id]?.name ?? id;

  /// 容易和它混淆的细分知识点。数据里两个互相混淆的只写在一边，这里两个方向都查。
  List<String> confusedWith(String id) => _confused[id] ?? const <String>[];

  /// 学了它之后能学：把它当作先学的细分知识点。
  List<String> requiredBy(String id) => _requiredBy[id] ?? const <String>[];

  /// 学完这一章的细则之后能接着学的别的章：它们的细则里有把这一章的细则当先学的。
  /// 顺序是目录里第一次出现的先后（和教材顺序的对齐由调用方按章级目录排）。
  List<String> successorKps(String kpId) {
    final later = {for (final s in ofKp(kpId)) ...requiredBy(s.id)};
    final result = <String>[];
    for (final s in _all) {
      if (s.kpId != kpId && later.contains(s.id) && !result.contains(s.kpId)) {
        result.add(s.kpId);
      }
    }
    return result;
  }

  /// 它的全部先学（直接的和间接的），不含它自己。
  Set<String> ancestors(String id) =>
      _reach(id, (x) => _byId[x]?.requires ?? const <String>[]);

  /// 它的全部后学（直接的和间接的），不含它自己。
  Set<String> descendants(String id) =>
      _reach(id, (x) => _requiredBy[x] ?? const <String>[]);

  static Set<String> _reach(
    String start,
    Iterable<String> Function(String id) next,
  ) {
    final seen = <String>{};
    final todo = [...next(start)];
    while (todo.isNotEmpty) {
      final id = todo.removeLast();
      if (seen.add(id)) todo.addAll(next(id));
    }
    return seen..remove(start);
  }

  static Map<String, List<String>> _reverse(Iterable<Skill> skills) {
    final result = <String, List<String>>{};
    for (final s in skills) {
      for (final r in s.requires) {
        result.putIfAbsent(r, () => <String>[]).add(s.id);
      }
    }
    return result;
  }

  static Map<String, List<Skill>> _groupByKp(Iterable<Skill> skills) {
    final result = <String, List<Skill>>{};
    for (final s in skills) {
      result.putIfAbsent(s.kpId, () => <Skill>[]).add(s);
    }
    return result;
  }

  static Map<String, List<String>> _confusedBothWays(Iterable<Skill> skills) {
    final result = <String, List<String>>{};
    void add(String a, String b) {
      final list = result.putIfAbsent(a, () => <String>[]);
      if (!list.contains(b)) list.add(b);
    }

    for (final s in skills) {
      for (final other in s.confusedWith) {
        add(s.id, other);
        add(other, s.id);
      }
    }
    return result;
  }
}

final skillCatalogProvider = FutureProvider<SkillCatalog>(
  (ref) => SkillCatalog.load(rootBundle),
);
