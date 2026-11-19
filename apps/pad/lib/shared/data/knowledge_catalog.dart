import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/enums.dart';
import '../domain/knowledge_point.dart';

class KnowledgeCatalog {
  KnowledgeCatalog(Iterable<KnowledgePoint> points)
    : _byId = {for (final p in points) p.id: p};

  final Map<String, KnowledgePoint> _byId;
  final Map<Subject, KnowledgeCatalog> _bySubject = {};

  static const assetPath = 'assets/data/knowledge_points.json';

  static String subjectAssetPath(Subject subject) =>
      'assets/data/subjects/${subject.name}.json';

  static const importedSubjects = [
    Subject.chinese,
    Subject.english,
    Subject.physics,
    Subject.chemistry,
    Subject.biology,
    Subject.history,
    Subject.geography,
    Subject.morality,
  ];

  static Future<KnowledgeCatalog> load(AssetBundle bundle) async {
    final points = <KnowledgePoint>[
      ...parsePoints(await bundle.loadString(assetPath)),
    ];
    for (final subject in importedSubjects) {
      points.addAll(
        parsePoints(
          await bundle.loadString(subjectAssetPath(subject)),
          subject: subject,
        ),
      );
    }
    return KnowledgeCatalog(points);
  }

  static Iterable<KnowledgePoint> parsePoints(String raw, {Subject? subject}) {
    final json = jsonDecode(raw) as Map<String, dynamic>;
    return (json['points'] as List<dynamic>).cast<Map<String, dynamic>>().map(
      (p) => KnowledgePoint.fromJson({
        if (subject != null) 'subject': subject.name,
        ...p,
      }),
    );
  }

  List<KnowledgePoint> get all => _byId.values.toList(growable: false);

  KnowledgePoint? byId(String id) => _byId[id];

  String nameOf(String id) => _byId[id]?.name ?? id;

  Subject subjectOf(String id) => _byId[id]?.subject ?? Subject.math;

  KnowledgeCatalog ofSubject(Subject subject) => _bySubject.putIfAbsent(
    subject,
    () => KnowledgeCatalog(_byId.values.where((p) => p.subject == subject)),
  );

  List<Grade> gradesOf(Subject subject) => [
    for (final g in Grade.values)
      if (_byId.values.any((p) => p.subject == subject && p.grade == g)) g,
  ];

  List<Subject> subjectsFor(Grade grade) => [
    for (final s in Subject.ordered)
      if (_byId.values.any(
        (p) => p.subject == s && p.grade.index <= grade.index,
      ))
        s,
  ];
}

final knowledgeCatalogProvider = FutureProvider<KnowledgeCatalog>(
  (ref) => KnowledgeCatalog.load(rootBundle),
);
