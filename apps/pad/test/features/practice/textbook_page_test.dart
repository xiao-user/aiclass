import 'dart:io';

import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/core/analytics/analytics.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/practice/presentation/practice_home_page.dart';
import 'package:aiclass_pad/shared/data/textbook_catalog.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:aiclass_pad/shared/domain/textbook.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/app_harness.dart';

class _RecordingAnalytics implements Analytics {
  final events = <({String name, Map<String, Object?> props})>[];

  @override
  void track(String event, [Map<String, Object?> properties = const {}]) =>
      events.add((name: event, props: properties));

  List<Map<String, Object?>> of(String name) => [
    for (final e in events)
      if (e.name == name) e.props,
  ];
}

/// 按教材目录看：从练习的「按章节」页签进入，版本 → 册 → 章 → 节 → 知识点。
/// 数据文件本身的完整性在 test/shared/textbook_catalog_test.dart。
void main() {
  late _RecordingAnalytics analytics;
  late TextbookCatalog data;

  setUp(() {
    analytics = _RecordingAnalytics();
    data = TextbookCatalog.parse({
      for (final entry in TextbookCatalog.assetPaths.entries)
        entry.key: File(entry.value).readAsStringSync(),
    });
  });

  Future<AppHarness> openPage(
    WidgetTester tester, {
    Size size = const Size(1180, 820),
    Grade grade = Grade.grade7,
    TextbookEdition textbook = TextbookEdition.pep,
  }) async {
    final h = AppHarness(tester);
    await h.start(
      size: size,
      grade: grade,
      textbook: textbook,
      overrides: [analyticsProvider.overrideWithValue(analytics)],
    );
    h.go(AppRoutes.practiceTextbook);
    await h.settle(24);
    return h;
  }

  /// 点一个胶囊或页签（按它的文字），等页面稳定。
  Future<void> tapText(AppHarness h, String text) async {
    await h.tester.ensureVisible(find.text(text).first);
    await h.tester.tap(find.text(text).first);
    await h.settle(10);
  }

  /// 页面上列出了这一册的每一章、每一节（和它们的编号、标题），而且章数、节数一样多。
  void expectShows(WidgetTester tester, TextbookVolume volume) {
    for (final chapter in volume.chapters) {
      expect(
        find.text('第 ${chapter.no} 章  ${chapter.name}'),
        findsOneWidget,
        reason: '${volume.code} 第 ${chapter.no} 章',
      );
      for (final section in chapter.sections) {
        expect(
          find.text('${section.no}  ${section.name}'),
          findsOneWidget,
          reason: '${volume.code} ${section.no}',
        );
      }
    }
    expect(
      find.textContaining(RegExp(r'^第 \d+ 章  ')),
      findsNWidgets(volume.chapters.length),
    );
    expect(
      find.textContaining(RegExp(r'^\d+\.\d+  ')),
      findsNWidgets(
        volume.chapters.fold<int>(0, (sum, c) => sum + c.sections.length),
      ),
    );
  }

  group('入口：练习「按章节」页签里的「按教材目录」', () {
    testWidgets('横屏：在顶带里年级胶囊旁边；点它进功能区，返回回到练习页', (tester) async {
      final h = AppHarness(tester);
      await h.start(grade: Grade.grade7);
      h.go('${AppRoutes.practice}?tab=chapters');
      await h.settle(24);

      expect(find.text('按教材目录'), findsOneWidget);
      expect(
        tester.getRect(find.text('按教材目录')).bottom,
        lessThan(AppSizes.hubTopBarHeight),
        reason: '横屏顶带放得下，不占舞台的竖向空间',
      );
      expect(
        tester.getRect(find.text('按教材目录')).left,
        greaterThan(tester.getRect(find.text('九年级')).right),
        reason: '在年级胶囊的右边',
      );

      await tester.tap(find.text('按教材目录'));
      await h.settle(24);
      expect(h.location, AppRoutes.practiceTextbook);
      expect(find.byType(HubDock), findsNothing, reason: '功能区盖住坞');
      expect(find.text('按教材目录看'), findsOneWidget);

      await tester.tap(find.byIcon(AppIcons.arrowBack));
      await h.settle(24);
      expect(h.location, AppRoutes.practice);
      expect(find.byType(HubDock), findsOneWidget);
      expect(find.text('按教材目录'), findsOneWidget, reason: '回到的还是「按章节」页签');
      await h.finish();
    });

    testWidgets('只在「按章节」页签里：推荐和错题复习页签没有这个入口', (tester) async {
      final h = AppHarness(tester);
      await h.start(grade: Grade.grade7);
      h.go(AppRoutes.practice);
      await h.settle(24);
      expect(find.text('按教材目录'), findsNothing);
      await tester.tap(find.text('按章节'));
      await h.settle(20);
      expect(find.text('按教材目录'), findsOneWidget);
      await tester.tap(find.textContaining('错题复习'));
      await h.settle(20);
      expect(find.text('按教材目录'), findsNothing);
      await h.finish();
    });

    // 竖屏的平板（iPad 820、华为 706）顶带放不下：三个页签 + 年级胶囊 + 这个入口会把页签挤得要横着滚，
    // 所以 expanded（宽 840）以下它们都在舞台上面一行。平板竖屏 12 章一屏装得下；手机宽度的窗口（420）
    // 本来就是单列兜底滚动，不看这条
    for (final (size, fits) in [
      (const Size(820, 1180), true),
      (const Size(706, 1176), true),
      (const Size(420, 860), false),
    ]) {
      testWidgets(
        '${size.width.round()} × ${size.height.round()}：和年级胶囊同一行；顶带里三个页签完整${fits ? '，七年级 12 章不滚动' : ''}',
        (tester) async {
          final h = AppHarness(tester);
          await h.start(size: size, grade: Grade.grade7);
          h.go('${AppRoutes.practice}?tab=chapters');
          await h.settle(24);

          final pill = tester.getRect(find.text('按教材目录'));
          final grade = tester.getRect(find.text('七年级'));
          expect(pill.top, greaterThan(AppSizes.hubTopBarHeight));
          expect(
            (pill.center.dy - grade.center.dy).abs(),
            lessThan(2),
            reason: '同一行',
          );
          expect(
            pill.left,
            greaterThan(tester.getRect(find.text('九年级')).right),
          );

          // 顶带里的页签放得下，没有被挤得要横着滚
          final tabs = find.descendant(
            of: find.byType(HubTabs<PracticeTab>),
            matching: find.byType(Scrollable),
          );
          expect(
            tester.state<ScrollableState>(tabs).position.maxScrollExtent,
            0,
            reason: '三个页签完整显示',
          );
          if (fits) {
            expect(find.byType(HubBlock), findsNWidgets(12));
            expect(
              find.descendant(
                of: find.byType(HubGrid),
                matching: find.byType(SingleChildScrollView),
              ),
              findsNothing,
              reason: '多一行之后 12 章也一屏装得下',
            );
            expect(find.byType(HubMasteryRing), findsWidgets);
          }
          expect(tester.takeException(), isNull);

          await tester.tap(find.text('按教材目录'));
          await h.settle(24);
          expect(h.location, AppRoutes.practiceTextbook);
          await h.finish();
        },
      );
    }
  });

  group('页面', () {
    testWidgets('默认：2024 新版 + 学生所在年级的上册；说明条常驻；这一册没有核对过', (tester) async {
      final h = await openPage(tester);
      final volume = data
          .book(TextbookVersion.revised)!
          .volume(Grade.grade7, upper: true)!;

      expect(find.text('按教材目录看'), findsOneWidget);
      expect(find.text('目录是整理的草稿，章节对应的知识点没有经过教研审核'), findsOneWidget);
      expect(find.text('来自第三方目录，未核对'), findsOneWidget);
      expect(find.text('已对照出版社目录'), findsNothing);
      expect(find.text('目前只有人教版的目录，先按人教版显示'), findsNothing);
      expectShows(tester, volume);
      expect(volume.chapters.length, 6, reason: '新版七上 6 章（旧版是 4 章）');
      expect(tester.takeException(), isNull);
      await h.finish();
    });

    testWidgets('学生是八年级：默认是八年级上册', (tester) async {
      final h = await openPage(tester, grade: Grade.grade8);
      expectShows(
        tester,
        data.book(TextbookVersion.revised)!.volume(Grade.grade8, upper: true)!,
      );
      expect(find.text('第 13 章  三角形'), findsOneWidget);
      expect(find.text('第 1 章  有理数'), findsNothing);
      await h.finish();
    });

    testWidgets('切版本、切册：每一册的章和节都和数据文件对得上（旧版、新版各六册）', (tester) async {
      final h = await openPage(tester);
      for (final version in TextbookVersion.values) {
        await tapText(h, version == TextbookVersion.legacy ? '旧版' : '2024 新版');
        for (final grade in Grade.values) {
          for (final upper in const [true, false]) {
            final label =
                '${switch (grade) {
                  Grade.grade7 => '七',
                  Grade.grade8 => '八',
                  Grade.grade9 => '九',
                }}年级${upper ? '上' : '下'}册';
            await tapText(h, label);
            final volume = data.book(version)!.volume(grade, upper: upper)!;
            expectShows(tester, volume);
            expect(
              find.text(volume.verified ? '已对照出版社目录' : '来自第三方目录，未核对'),
              findsOneWidget,
              reason: '${version.id} ${volume.code}',
            );
            expect(
              find.text('目录是整理的草稿，章节对应的知识点没有经过教研审核'),
              findsOneWidget,
              reason: '说明条一直在',
            );
          }
        }
      }
      expect(tester.takeException(), isNull);
      await h.finish();
    });

    testWidgets('旧版里核对过的两册（八上、九下）写「已对照出版社目录」，别的册和新版写「未核对」', (tester) async {
      final h = await openPage(tester, grade: Grade.grade8);
      expect(find.text('来自第三方目录，未核对'), findsOneWidget, reason: '新版八上没核对');

      await tapText(h, '旧版');
      expect(find.text('已对照出版社目录'), findsOneWidget, reason: '旧版八上核对过');
      expect(find.text('第 11 章  三角形'), findsOneWidget);

      await tapText(h, '八年级下册');
      expect(find.text('来自第三方目录，未核对'), findsOneWidget);
      expect(find.text('第 16 章  二次根式'), findsOneWidget);

      await tapText(h, '九年级下册');
      expect(find.text('已对照出版社目录'), findsOneWidget, reason: '旧版九下核对过');
      expect(find.text('第 26 章  反比例函数'), findsOneWidget);
      await h.finish();
    });

    testWidgets('每一章列出整章涉及的知识点，每一节旁边是这一节的知识点（名字，不是 id）', (tester) async {
      final h = await openPage(tester);
      // 新版七上第 5 章：5.1 / 5.2 是「一元一次方程」，5.3 是「一元一次方程的应用」，整章两个都涉及
      expect(find.text('第 5 章  一元一次方程'), findsOneWidget);
      expect(find.text('5.1  方程'), findsOneWidget);
      expect(find.text('5.3  实际问题与一元一次方程'), findsOneWidget);
      expect(find.text('整章涉及的知识点'), findsNWidgets(6), reason: '每章一行');
      // 「一元一次方程」：章卡片 1 个 + 5.1、5.2 各 1 个
      expect(find.text('一元一次方程'), findsNWidgets(3));
      // 「一元一次方程的应用」：章卡片 1 个 + 5.3 1 个
      expect(find.text('一元一次方程的应用'), findsNWidgets(2));
      expect(find.textContaining('m7a-'), findsNothing);
      await h.finish();
    });

    testWidgets('点一个知识点：进这个知识点的页面，埋点记下来', (tester) async {
      final h = await openPage(tester);
      // 5.3 那一节的知识点（树里最后一个「一元一次方程的应用」）
      await tester.ensureVisible(find.text('一元一次方程的应用').last);
      await tester.tap(find.text('一元一次方程的应用').last);
      await h.settle(24);

      expect(h.location, AppRoutes.practiceKp('m7a-linear-eq-app'));
      expect(analytics.of('textbook_kp_tap'), [
        {'kp_id': 'm7a-linear-eq-app'},
      ]);
      expect(find.text('练这一章'), findsOneWidget);

      // 返回后还是这个页面，停在刚才选的册
      await tester.tap(find.byIcon(AppIcons.arrowBack));
      await h.settle(24);
      expect(h.location, AppRoutes.practiceTextbook);
      expect(find.text('第 5 章  一元一次方程'), findsOneWidget);
      await h.finish();
    });

    testWidgets('点章卡片上的知识点（整章涉及的）也进知识点页', (tester) async {
      final h = await openPage(tester);
      // 第 1 章的知识点只有「有理数」；它的章卡片上那个在树里排最前
      await tester.ensureVisible(find.text('有理数').first);
      await tester.tap(find.text('有理数').first);
      await h.settle(24);
      expect(h.location, AppRoutes.practiceKp('m7a-rational'));
      await h.finish();
    });

    testWidgets('埋点：打开记一次（版本、册），切版本、切册各记一次，点已经选中的不重复记', (tester) async {
      final h = await openPage(tester, grade: Grade.grade8);
      expect(analytics.of('textbook_view'), [
        {'edition': 'pep-2024', 'volume': 'grade8a'},
      ]);

      await tapText(h, '2024 新版'); // 已经是新版
      await tapText(h, '八年级上册'); // 已经是这一册
      expect(analytics.of('textbook_view').length, 1);

      await tapText(h, '旧版');
      await tapText(h, '九年级下册');
      expect(analytics.of('textbook_view'), [
        {'edition': 'pep-2024', 'volume': 'grade8a'},
        {'edition': 'pep-legacy', 'volume': 'grade8a'},
        {'edition': 'pep-legacy', 'volume': 'grade9b'},
      ]);
      expect(analytics.of('textbook_kp_tap'), isEmpty);
      await h.finish();
    });

    testWidgets('档案里选的是别的教材版本：提示目前只有人教版，仍然显示人教版的目录', (tester) async {
      final h = await openPage(tester, textbook: TextbookEdition.bnu);
      expect(find.text('目前只有人教版的目录，先按人教版显示'), findsOneWidget);
      expect(find.text('目录是整理的草稿，章节对应的知识点没有经过教研审核'), findsOneWidget);
      expect(find.text('第 1 章  有理数'), findsOneWidget);
      await h.finish();
    });

    testWidgets('宽窗口：每一节的标题在左、知识点在右', (tester) async {
      final h = await openPage(tester);
      final title = tester.getRect(find.text('5.1  方程'));
      final chip = tester.getRect(find.text('一元一次方程').at(1)); // 5.1 的知识点
      expect(chip.left, greaterThan(title.right));
      await h.finish();
    });

    testWidgets('窄窗口：每一节的知识点在标题下面', (tester) async {
      final h = await openPage(tester, size: const Size(420, 860));
      final title = tester.getRect(find.text('5.1  方程'));
      final chip = tester.getRect(find.text('一元一次方程').at(1));
      expect(chip.top, greaterThanOrEqualTo(title.bottom));
      await h.finish();
    });
  });

  group('窄窗口 + 大字号', () {
    for (final size in [const Size(420, 860), const Size(360, 740)]) {
      testWidgets('${size.width.round()} 宽、字号 130%：每一册都不溢出，能一路滚到最后一章', (
        tester,
      ) async {
        tester.platformDispatcher.textScaleFactorTestValue = 1.3;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final h = await openPage(tester, size: size, grade: Grade.grade9);

        for (final version in TextbookVersion.values) {
          await tapText(
            h,
            version == TextbookVersion.legacy ? '旧版' : '2024 新版',
          );
          for (final label in ['九年级下册', '七年级上册', '八年级下册']) {
            await tapText(h, label);
            expect(
              tester.takeException(),
              isNull,
              reason: '${version.id} $label',
            );
          }
        }
        // 滚到底：最后一章的最后一节看得见
        await tapText(h, '九年级下册');
        final last = data
            .book(TextbookVersion.revised)!
            .volume(Grade.grade9, upper: false)!
            .chapters
            .last;
        await tester.ensureVisible(
          find.text('${last.sections.last.no}  ${last.sections.last.name}'),
        );
        await h.settle(4);
        expect(tester.takeException(), isNull);
        await h.finish();
      });
    }
  });
}
