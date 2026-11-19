import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/skill.dart';
import 'knowledge_catalog.dart';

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

  List<Skill> ofKp(String kpId) => _byKp[kpId] ?? const <Skill>[];

  String nameOf(String id) => _byId[id]?.name ?? id;

  List<String> confusedWith(String id) => _confused[id] ?? const <String>[];

  List<String> requiredBy(String id) => _requiredBy[id] ?? const <String>[];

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

  Set<String> ancestors(String id) =>
      _reach(id, (x) => _byId[x]?.requires ?? const <String>[]);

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
