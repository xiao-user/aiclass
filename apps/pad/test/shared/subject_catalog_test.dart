import 'dart:io';

import 'package:aiclass_pad/shared/data/knowledge_catalog.dart';
import 'package:aiclass_pad/shared/data/skill_catalog.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:flutter_test/flutter_test.dart';

/// 数学之外八科的目录文件（assets/data/subjects/<科目>.json，tools/catalog/import_textbooks.py 生成）
/// 和合在一起的目录（docs/tech/multi-subject.md 第 6.1、6.2 节）。
void main() {
  String read(String path) => File(path).readAsStringSync();

  final math = KnowledgeCatalog.parsePoints(read(KnowledgeCatalog.assetPath));
  final catalog = KnowledgeCatalog([
    ...math,
    for (final s in KnowledgeCatalog.importedSubjects)
      ...KnowledgeCatalog.parsePoints(
        read(KnowledgeCatalog.subjectAssetPath(s)),
        subject: s,
      ),
  ]);

  group('每科的目录文件', () {
    // 编号里的年级和册：cn7a-1 = 七年级上册第 1 个单元，ph9f-3 = 九年级全一册第 3 章
    final idPattern = RegExp(r'^([a-z]+)([789])([abf])-(\d+)$');
    const gradeOfDigit = {
      '7': Grade.grade7,
      '8': Grade.grade8,
      '9': Grade.grade9,
    };
    const termOfLetter = {'a': '上', 'b': '下', 'f': '全'};
    const gradeChar = {Grade.grade7: '七', Grade.grade8: '八', Grade.grade9: '九'};

    for (final subject in KnowledgeCatalog.importedSubjects) {
      test('${subject.name}：编号、年级、册对得上，细则都挂在本科的章下面', () {
        final raw = read(KnowledgeCatalog.subjectAssetPath(subject));
        final points = KnowledgeCatalog.parsePoints(
          raw,
          subject: subject,
        ).toList();
        expect(points, isNotEmpty);
        final prefixes = <String>{};
        final ids = <String>{};
        for (final p in points) {
          expect(ids.add(p.id), isTrue, reason: '重复的编号 ${p.id}');
          expect(p.subject, subject, reason: p.id);
          final match = idPattern.firstMatch(p.id);
          expect(match, isNotNull, reason: p.id);
          prefixes.add(match!.group(1)!);
          expect(p.grade, gradeOfDigit[match.group(2)], reason: p.id);
          // 章节名以「七上 」这样的册名开头（界面按它分学期、取章号）
          expect(
            p.chapter.startsWith(
              '${gradeChar[p.grade]}${termOfLetter[match.group(3)]} ',
            ),
            isTrue,
            reason: '${p.id} ${p.chapter}',
          );
          expect(p.prerequisiteIds, isEmpty, reason: '别的科目不写先后依赖：${p.id}');
          expect(p.name.trim(), isNotEmpty, reason: p.id);
        }
        expect(prefixes, hasLength(1), reason: '一科一个编号前缀');

        final skills = SkillCatalog.parseSkills(raw).toList();
        final skillIds = <String>{};
        for (final s in skills) {
          expect(skillIds.add(s.id), isTrue, reason: '重复的细则 ${s.id}');
          expect(ids.contains(s.kpId), isTrue, reason: s.id);
          expect(RegExp(r'^.+\.\d+$').hasMatch(s.id), isTrue, reason: s.id);
          expect(s.id.startsWith('${s.kpId}.'), isTrue, reason: s.id);
          expect(s.definition, isEmpty, reason: '教材目录只有标题：${s.id}');
        }
        // 每一章至少有一条能出题的（只显示的栏目整章不进目录）
        for (final p in points) {
          expect(
            skills.any((s) => s.kpId == p.id && s.practice),
            isTrue,
            reason: '${p.id} 没有能出题的细则',
          );
        }
      });
    }
  });

  group('合在一起的目录', () {
    test('九科的编号互不重复，按编号查得到科目', () {
      final ids = catalog.all.map((p) => p.id).toList();
      expect(ids.toSet(), hasLength(ids.length));
      expect(catalog.subjectOf('m7a-rational'), Subject.math);
      expect(catalog.subjectOf('cn7a-1'), Subject.chinese);
      expect(catalog.subjectOf('ph8a-1'), Subject.physics);
      expect(catalog.subjectOf('不存在'), Subject.math);
    });

    test('学生能选的科目：七年级没有物理、化学，九年级九科都有', () {
      expect(catalog.subjectsFor(Grade.grade7), [
        Subject.math,
        Subject.chinese,
        Subject.english,
        Subject.biology,
        Subject.history,
        Subject.geography,
        Subject.morality,
      ]);
      expect(
        catalog.subjectsFor(Grade.grade8),
        containsAllInOrder([Subject.math, Subject.physics]),
      );
      expect(
        catalog.subjectsFor(Grade.grade8),
        isNot(contains(Subject.chemistry)),
      );
      expect(catalog.subjectsFor(Grade.grade9), Subject.ordered);
    });

    test('一科有哪些年级；只含一科的目录是同一个对象、教材顺序', () {
      expect(catalog.gradesOf(Subject.math), Grade.values);
      expect(catalog.gradesOf(Subject.chemistry), [Grade.grade9]);
      expect(catalog.gradesOf(Subject.physics), [Grade.grade8, Grade.grade9]);
      expect(catalog.gradesOf(Subject.biology), [Grade.grade7, Grade.grade8]);

      final chinese = catalog.ofSubject(Subject.chinese);
      expect(identical(chinese, catalog.ofSubject(Subject.chinese)), isTrue);
      expect(chinese.all.every((p) => p.subject == Subject.chinese), isTrue);
      expect(chinese.all.first.id, 'cn7a-1');
      expect(
        catalog.ofSubject(Subject.math).all.map((p) => p.id),
        math.map((p) => p.id),
      );
    });
  });
}
