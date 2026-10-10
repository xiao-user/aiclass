import 'dart:convert';
import 'dart:io';

import 'package:aiclass_pad/shared/data/textbook_catalog.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:aiclass_pad/shared/domain/textbook.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// 教材目录的数据文件（assets/data/textbooks/）的完整性，和加载、解析。
/// 数据的来历和核对情况写在 docs/tech/textbook-catalog.md。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final kpJson = jsonDecode(
    File('assets/data/knowledge_points.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  final kpIds = {
    for (final p in kpJson['points'] as List<dynamic>)
      (p as Map<String, dynamic>)['id'] as String,
  };
  final raw = {
    for (final entry in TextbookCatalog.assetPaths.entries)
      entry.key: File(entry.value).readAsStringSync(),
  };
  final catalog = TextbookCatalog.parse(raw);

  TextbookBook book(TextbookVersion v) => catalog.book(v)!;

  int chapterCount(TextbookBook b) =>
      b.volumes.fold(0, (sum, v) => sum + v.chapters.length);
  int sectionCount(TextbookBook b) => b.volumes.fold(
    0,
    (sum, v) =>
        sum + v.chapters.fold(0, (inner, c) => inner + c.sections.length),
  );

  group('数据文件', () {
    test('两个系列，每个七～九年级六册；旧版 29 章 89 节，2024 新版 34 章 99 节', () {
      for (final version in TextbookVersion.values) {
        final b = book(version);
        expect(b.volumes.length, 6, reason: version.id);
        for (final grade in Grade.values) {
          for (final upper in const [true, false]) {
            expect(
              b.volume(grade, upper: upper),
              isNotNull,
              reason: '${version.id} ${grade.name} ${upper ? '上' : '下'}',
            );
          }
        }
      }
      expect(chapterCount(book(TextbookVersion.legacy)), 29);
      expect(sectionCount(book(TextbookVersion.legacy)), 89);
      expect(chapterCount(book(TextbookVersion.revised)), 34);
      expect(sectionCount(book(TextbookVersion.revised)), 99);
    });

    test('版本的 id 就是数据文件里的 edition（埋点用它）', () {
      for (final entry in raw.entries) {
        final edition =
            (jsonDecode(entry.value) as Map<String, dynamic>)['edition'];
        expect(entry.key.id, edition);
      }
    });

    test('章号从 1 起连续排下去（跨册），每章至少一节，节号以章号开头、不重复', () {
      for (final version in TextbookVersion.values) {
        var expected = 1;
        for (final volume in book(version).volumes) {
          for (final chapter in volume.chapters) {
            expect(chapter.no, expected++, reason: '${version.id} 章号');
            expect(chapter.name, isNotEmpty);
            expect(chapter.sections, isNotEmpty, reason: chapter.name);
            final nos = <String>{};
            for (final section in chapter.sections) {
              expect(section.name, isNotEmpty);
              expect(
                section.no.startsWith('${chapter.no}.'),
                isTrue,
                reason: '${chapter.no} 章的节号 ${section.no}',
              );
              expect(nos.add(section.no), isTrue, reason: '节号重复 ${section.no}');
            }
          }
        }
      }
    });

    test('每一节都有知识点，知识点都是存在的章级知识点；每章的知识点是各节的并集', () {
      for (final version in TextbookVersion.values) {
        for (final volume in book(version).volumes) {
          for (final chapter in volume.chapters) {
            final union = <String>{};
            for (final section in chapter.sections) {
              expect(
                section.kpIds,
                isNotEmpty,
                reason: '${version.id} ${section.no} ${section.name}',
              );
              for (final id in section.kpIds) {
                expect(kpIds.contains(id), isTrue, reason: '${section.no} $id');
              }
              union.addAll(section.kpIds);
            }
            expect(
              chapter.kpIds.toSet(),
              union,
              reason: '${version.id} 第 ${chapter.no} 章',
            );
            expect(
              chapter.kpIds.toSet().length,
              chapter.kpIds.length,
              reason: '章的知识点不重复',
            );
          }
        }
      }
    });

    test('核对标记照实写：映射没有教研批准；整个系列只有六册全核对才算核对', () {
      for (final version in TextbookVersion.values) {
        final b = book(version);
        expect(b.mappingVerified, isFalse, reason: version.id);
        expect(
          b.verified,
          b.volumes.every((v) => v.verified),
          reason: '${version.id}：根上的 verified 和各册对不上',
        );
      }
      // 现在核对过的只有旧版的八年级上册、九年级下册；2024 新版一册也没核对
      final legacy = book(TextbookVersion.legacy);
      expect(
        [
          for (final v in legacy.volumes)
            if (v.verified) v.code,
        ],
        ['grade8a', 'grade9b'],
      );
      expect(
        book(TextbookVersion.revised).volumes.any((v) => v.verified),
        isFalse,
      );
      expect(book(TextbookVersion.legacy).verified, isFalse);
      expect(book(TextbookVersion.revised).verified, isFalse);
    });

    test('取一册：旧版七上从「有理数」到「几何图形初步」，新版九下从「相似」起', () {
      final legacy7a = book(TextbookVersion.legacy)
          .volume(Grade.grade7, upper: true)!;
      expect(legacy7a.chapters.map((c) => c.name), [
        '有理数',
        '整式的加减',
        '一元一次方程',
        '几何图形初步',
      ]);
      final revised9b = book(TextbookVersion.revised)
          .volume(Grade.grade9, upper: false)!;
      expect(revised9b.chapters.first.no, 31);
      expect(revised9b.chapters.first.name, '相似');
      expect(revised9b.code, 'grade9b');
    });
  });

  group('加载', () {
    test('随包的资源（pubspec 里声明了 assets/data/textbooks/）能加载出两个系列', () async {
      final loaded = await TextbookCatalog.load(rootBundle);
      for (final version in TextbookVersion.values) {
        expect(loaded.book(version), isNotNull, reason: version.id);
        expect(
          chapterCount(loaded.book(version)!),
          chapterCount(book(version)),
        );
      }
    });

    test('没有某个系列的文件：book 返回 null，不影响另一个', () {
      final partial = TextbookCatalog.parse({
        TextbookVersion.revised: raw[TextbookVersion.revised]!,
      });
      expect(partial.book(TextbookVersion.legacy), isNull);
      expect(partial.book(TextbookVersion.revised), isNotNull);
    });
  });

  group('解析', () {
    TextbookBook parse(Map<String, dynamic> volume) => TextbookCatalog.parse({
      TextbookVersion.revised: jsonEncode({
        'edition': 'pep-2024',
        'volumes': [volume],
      }),
    }).book(TextbookVersion.revised)!;

    test('缺 verified / kp / sections：当作没核对、没有知识点、没有节；数字的节号也读成字符串', () {
      final b = parse({
        'grade': 'grade7',
        'term': 'a',
        'chapters': [
          {
            'no': 1,
            'name': '有理数',
            'sections': [
              {'no': 1.1, 'name': '正数和负数'},
            ],
          },
          {'no': 2, 'name': '没有节'},
        ],
      });
      expect(b.verified, isFalse);
      expect(b.mappingVerified, isFalse);
      final volume = b.volume(Grade.grade7, upper: true)!;
      expect(volume.verified, isFalse);
      expect(volume.chapters.length, 2);
      expect(volume.chapters.first.kpIds, isEmpty);
      expect(volume.chapters.first.sections.single.no, '1.1');
      expect(volume.chapters.first.sections.single.kpIds, isEmpty);
      expect(volume.chapters.last.sections, isEmpty);
    });

    test('不认识的年级这一册跳过，别的册照常；term 不是 b 的都当上册', () {
      final b = TextbookCatalog.parse({
        TextbookVersion.legacy: jsonEncode({
          'edition': 'pep-legacy',
          'volumes': [
            {'grade': 'grade10', 'term': 'a', 'chapters': const <Object?>[]},
            {'grade': 'grade8', 'term': 'b', 'chapters': const <Object?>[]},
            {'grade': 'grade9', 'chapters': const <Object?>[]},
          ],
        }),
      }).book(TextbookVersion.legacy)!;
      expect(b.volumes.length, 2);
      expect(b.volume(Grade.grade8, upper: false), isNotNull);
      expect(b.volume(Grade.grade8, upper: true), isNull);
      expect(b.volume(Grade.grade9, upper: true), isNotNull);
    });
  });
}
