import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/enums.dart';
import '../domain/knowledge_point.dart';

/// 内置的知识点目录：初中数学（按人教版章节组织，教研整理）+ 别的八科（教材目录导入，
/// docs/tech/multi-subject.md 第 6.1 节）。
///
/// 按编号查（名字、记学情）不分科；按科目显示的地方用 [ofSubject]。随包发布，只读。
class KnowledgeCatalog {
  KnowledgeCatalog(Iterable<KnowledgePoint> points)
    : _byId = {for (final p in points) p.id: p};

  final Map<String, KnowledgePoint> _byId;
  final Map<Subject, KnowledgeCatalog> _bySubject = {};

  static const assetPath = 'assets/data/knowledge_points.json';

  /// 数学之外每科一个文件（导入脚本 tools/catalog/import_textbooks.py 生成）。
  static String subjectAssetPath(Subject subject) =>
      'assets/data/subjects/${subject.name}.json';

  /// 有目录文件的科目（数学之外）。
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

  /// 一个目录文件里的知识点。科目文件里每个点都写了 `subject`；[subject] 只是兜底。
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

  /// 找不到时显示 id 本身，避免界面出现空白。
  String nameOf(String id) => _byId[id]?.name ?? id;

  /// 一个知识点属于哪一科；不认识的编号按数学算。
  Subject subjectOf(String id) => _byId[id]?.subject ?? Subject.math;

  /// 只含一科的目录（教材顺序）。同一科每次拿到的是同一个对象，页面可以按对象缓存布局。
  KnowledgeCatalog ofSubject(Subject subject) => _bySubject.putIfAbsent(
    subject,
    () => KnowledgeCatalog(_byId.values.where((p) => p.subject == subject)),
  );

  /// 这一科在哪些年级有章（从低到高）。
  List<Grade> gradesOf(Subject subject) => [
    for (final g in Grade.values)
      if (_byId.values.any((p) => p.subject == subject && p.grade == g)) g,
  ];

  /// 学生能选的科目：这个年级和更低年级学过的（七年级没有物理、化学），按 [Subject.ordered] 排。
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
