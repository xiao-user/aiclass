import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:aiclass_pad/app/router/app_router.dart';
import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/mistakes/data/mistake_attachment_picker.dart';
import 'package:aiclass_pad/features/mistakes/mistakes.dart';
import 'package:aiclass_pad/features/review/review.dart';
import 'package:aiclass_pad/features/tutor/tutor.dart';
import 'package:aiclass_pad/shared/data/problem_image_store.dart';
import 'package:aiclass_pad/shared/data/settings_providers.dart';
import 'package:aiclass_pad/shared/domain/app_preferences.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:aiclass_pad/shared/domain/problem.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/app_harness.dart';

MistakeEntry _entry(String id) => MistakeEntry(
  id: id,
  problem: Problem(
    id: id,
    type: ProblemType.choice,
    stem: '在一个边长为 10 厘米的正方形内，画一个最大的圆。这个圆的面积是多少平方厘米？',
    options: const [
      ProblemOption(key: 'a', text: '31.4'),
      ProblemOption(key: 'b', text: '62.8'),
      ProblemOption(key: 'c', text: '78.5'),
      ProblemOption(key: 'd', text: '314'),
    ],
    knowledgePointIds: const ['m7a-rational'],
  ),
  source: MistakeSource.tutor,
  knowledgePointIds: const ['m7a-rational'],
  createdAt: DateTime(2026, 11, 4),
  review: ReviewState(dueAt: DateTime(2026, 11, 5)),
  diagnosis: '求内切圆面积时，需要先用正方形边长确定圆的直径，再算出半径。',
  finalAnswer: '78.5 平方厘米',
  methodPoints: const [
    '在一个正方形内画最大的圆，这个圆是正方形的内切圆，圆的直径等于正方形的边长。',
    '已知正方形的边长是 10 厘米，因此：',
    '1. 圆的直径：10 厘米。',
    '2. 圆的半径：10 ÷ 2 = 5（厘米）。',
    r'3. 根据圆的面积公式 $S=\pi r^2$，取 $\pi=3.14$，计算圆的面积。',
  ],
);

/// 480×240 的灰蓝渐变 PNG（不到 1 KB）：选图的假实现返回它，截图里能看出图片和「移除图片」的位置。
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAeAAAADwCAIAAABXFyDtAAADR0lEQVR42u3UV2oCYQBGUfe/wPQedSxjC1PzlBUoDET4+D1wVnAf7uxu3gAQaCYBgEEDYNAABg2AQQMYNAAGDYBBAxg0AAYNUPKg7+cNAIEMGsCgATBoAIMGwKABDBqAjEEvGgACGTSAQQNg0AAlDPph0QAQyKABDBoAgwYwaAAMGsCgATBoAAwawKABMGiAogf9uGgACGTQALGDXjYABDJoAIMGwKABDBqAKw66BSCQQQMYNAAGDVDCoJ+WLQCBDBrAoAEwaACDBsCgAQwaAIMG4MKgqxaAQAYNYNAATBr0c9UCEMigAQwaAIMGMGgADBrAoAEwaAAMGsCgATBogKIH/VK1AAQyaACDBmDaoFctAIEMGsCgATBoAIMGwKABDBoAgwbg/KBfVy0AgQwawKABmDjoDoBABg1g0AAYNIBBA2DQADc36HUHQKDZ27oDIJBBAxg0AAYNYNAAGDSAQQNg0AAYNIBBA2DQAEUP+n3dARDIoAEMGgCDBjBoAK436E0HQCCDBjBoAAwawKABMGiAWxv0x6YDIJBBAxg0AAYNYNAAGDSAQQNg0AAYNIBBA2DQAEUP+nPbAxDIoAEMGgCDBjBoAAwawKABMGgADBrAoAEwaICiB/217QEIZNAABg2AQQMYNAAGDXBzg657AAIZNIBBA2DQAAYNwNUG/V33AAQyaACDBsCgAQwaAIMGMGgADBoAgwYwaAAMGqDoQc/rHoBAs/muByCQQQMYNAAGDWDQABg0wO0NegAgkEEDGDQAkwa92A0ABDJoAIMGwKABDBoAgwYwaAAMGoALg94PAAQyaACDBmDSoJf7AYBABg1g0AAYNIBBA2DQAAYNgEEDYNAABg2AQQMUPehqPwAQyKABDBqAaYM+DAAEMmgAgwbAoAEMGgCDBjBoAAwagPODXh0GAAIZNIBBA2DQAGUMegQgkEEDGDQABg1g0ABcb9DHEYBABg2QOuj1cQQgkEEDGDQABg1g0AAYNIBBA2DQABg0gEEDYNAARQ96cxwBCGTQAAYNgEEDFDHo0whAIIMGMGgADBrAoAEwaACDBiBi0NvTCEAggwYwaAAMGsCgATBoAIMGwKABMGgAgwbgfwZd//wCEOgPC9FxSfzuh8cAAAAASUVORK5CYII=',
);

Future<AppHarness> _open(
  WidgetTester tester, {
  Size size = const bool.fromEnvironment('MISTAKE_TALL_REFERENCE')
      ? const Size(1280, 1102)
      : const Size(1280, 800),
  Future<Uint8List?> Function()? picker,
}) async {
  await _fonts(tester);
  final h = AppHarness(tester);
  await h.start(
    size: size,
    demoData: false,
    overrides: [
      if (picker != null)
        mistakeAttachmentPickerProvider.overrideWithValue(picker),
    ],
  );
  await tester.runAsync(() async {
    final repository = h.container.read(mistakeRepositoryProvider);
    await repository.save(_entry('first'));
    await repository.save(_entry('second'));
  });
  h.container
      .read(appRouterProvider)
      .go(AppRoutes.mistake('first'), extra: ['first', 'second']);
  await h.settle(20);
  return h;
}

Future<void> _fonts(WidgetTester tester) async {
  if (!const bool.fromEnvironment('MISTAKE_VISUAL_PROOF')) return;
  await tester.runAsync(() async {
    final manifest =
        jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
    for (final item in manifest.cast<Map<String, dynamic>>()) {
      final loader = FontLoader(item['family'] as String);
      for (final font in (item['fonts'] as List).cast<Map<String, dynamic>>()) {
        loader.addFont(rootBundle.load(font['asset'] as String));
      }
      await loader.load();
    }
  });
}

Future<void> _proof(WidgetTester tester, String name) async {
  const path = String.fromEnvironment('MISTAKE_PROOF_DIR');
  if (!const bool.fromEnvironment('MISTAKE_VISUAL_PROOF') || path.isEmpty) {
    return;
  }
  await tester.runAsync(() async {
    final view = tester.binding.renderViews.first;
    final image = await (view.debugLayer! as OffsetLayer).toImage(
      view.paintBounds,
    );
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    await Directory(path).create(recursive: true);
    await File('$path/$name.png').writeAsBytes(data!.buffer.asUint8List());
    image.dispose();
    List<double> rectOf(Element element) {
      final box = element.findRenderObject()! as RenderBox;
      final rect = box.localToGlobal(Offset.zero) & box.size;
      return [rect.left, rect.top, rect.width, rect.height];
    }

    final geometry = {
      'viewport': [view.paintBounds.width, view.paintBounds.height],
      'panels': [
        for (final element in find.byType(AppMistakePanel).evaluate())
          rectOf(element),
      ],
      'assets': [
        for (final element in find.byType(Image).evaluate())
          if ((element.widget as Image).image case final AssetImage asset
              when asset.assetName.startsWith('assets/art/mistakes/detail-'))
            {'asset': asset.assetName, 'rect': rectOf(element)},
      ],
    };
    await File('$path/$name-geometry.json')
        .writeAsString(const JsonEncoder.withIndent('  ').convert(geometry));
  });
}

void main() {
  testWidgets('Figma 两态：信息不移动，答案主动揭示，关闭解析回到原题', (tester) async {
    final h = await _open(tester);
    final semantics = tester.ensureSemantics();
    final infoBefore = tester.getTopLeft(find.text('错题信息'));
    expect(find.text('1/2'), findsOneWidget);
    // 待复习的题：到期时间带着标签，不是孤零零一个「明天」
    expect(find.text('下次复习'), findsOneWidget);
    expect(find.text('78.5 平方厘米'), findsNothing);
    await _proof(tester, 'detail-1280');
    await tester.tap(find.text('查看解析'));
    await h.settle(15);
    expect(tester.getTopLeft(find.text('错题信息')), infoBefore);
    expect(find.text('查看答案'), findsOneWidget);
    expect(find.text('78.5 平方厘米'), findsNothing);
    expect(find.bySemanticsLabel('78.5 平方厘米'), findsNothing);
    await _proof(tester, 'analysis-1280');
    await tester.tap(find.text('查看答案'));
    await h.settle(10);
    expect(find.text('78.5 平方厘米'), findsOneWidget);
    expect(
      (await tester.runAsync(
        () => h.container.read(mistakeRepositoryProvider).getById('first'),
      ))!.masteredAt,
      isNull,
    );
    await tester.tap(find.text('关闭解析'));
    await h.settle(10);
    expect(find.text('查看解析'), findsOneWidget);
    expect(find.text('78.5 平方厘米'), findsNothing);
    expect(tester.takeException(), isNull);
    semantics.dispose();
    await h.finish();
  });

  testWidgets('真实题序切换时重置解析和答案，保留原列表队列', (tester) async {
    final h = await _open(tester);
    await tester.tap(find.text('查看解析'));
    await h.settle(10);
    await tester.tap(find.text('查看答案'));
    await h.settle(10);
    await tester.tap(
      find.byWidgetPredicate(
        (w) => w is AppMistakeIconButton && w.label == '下一题',
      ),
    );
    await h.settle(20);
    expect(h.location, AppRoutes.mistake('second'));
    expect(find.text('2/2'), findsOneWidget);
    expect(find.text('查看解析'), findsOneWidget);
    expect(find.text('78.5 平方厘米'), findsNothing);
    await tester.tap(
      find.byWidgetPredicate(
        (w) => w is AppMistakeIconButton && w.label == '上一题',
      ),
    );
    await h.settle(20);
    expect(h.location, AppRoutes.mistake('first'));
    expect(find.text('1/2'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await h.finish();
  });

  testWidgets('讲完时的点评：揭开答案以后才出现在错题信息里，带 AI 生成标识；切题后重新遮住', (tester) async {
    final h = await _open(tester);
    const recap = '你先想清楚了直径等于边长，再算出半径，最后选对了 C。';
    await tester.runAsync(() async {
      final repository = h.container.read(mistakeRepositoryProvider);
      await repository.save(_entry('first').copyWith(tutorRecap: recap));
      await repository.save(_entry('second').copyWith(tutorRecap: '第二题讲完时的点评'));
    });
    await h.settle(10);
    final badgesBefore = find.byType(AiBadge).evaluate().length;
    // 这段话里有答案：没揭开之前和误解卡不一样，不显示
    expect(find.text('讲完时的点评'), findsNothing);
    expect(find.text(recap), findsNothing);
    await tester.tap(find.text('查看解析'));
    await h.settle(10);
    expect(find.text('讲完时的点评'), findsNothing, reason: '答案还遮着');
    await tester.tap(find.text('查看答案'));
    await h.settle(10);
    final card = find
        .ancestor(of: find.text('讲完时的点评'), matching: find.byType(AppCard))
        .first;
    expect(
      find.descendant(of: card, matching: find.text(recap)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: card, matching: find.byType(AiBadge)),
      findsOneWidget,
    );
    expect(find.byType(AiBadge).evaluate().length, badgesBefore + 1);
    await _proof(tester, 'recap-revealed');
    await tester.tap(
      find.byWidgetPredicate(
        (w) => w is AppMistakeIconButton && w.label == '下一题',
      ),
    );
    await h.settle(20);
    expect(h.location, AppRoutes.mistake('second'));
    expect(find.text('讲完时的点评'), findsNothing);
    expect(find.text('第二题讲完时的点评'), findsNothing);
    expect(tester.takeException(), isNull);
    await h.finish();
  });

  testWidgets('编辑解析只保存个人补充，保留原答案和诊断', (tester) async {
    final h = await _open(tester);
    await tester.tap(find.text('查看解析'));
    await h.settle(10);
    await tester.tap(find.text('文字解析').first);
    await h.settle(10);
    await tester.ensureVisible(find.text('编辑').last);
    await tester.tap(find.text('编辑').last);
    await h.settle(10);
    await tester.enterText(find.byType(EditableText), '先确定直径，半径是边长的一半。');
    await tester.tap(find.text('保存'));
    await h.settle(15);
    final saved = (await tester.runAsync(
      () => h.container.read(mistakeRepositoryProvider).getById('first'),
    ))!;
    expect(saved.explanationNote, '先确定直径，半径是边长的一半。');
    expect(saved.finalAnswer, _entry('first').finalAnswer);
    expect(saved.methodPoints, _entry('first').methodPoints);
    expect(saved.diagnosis, _entry('first').diagnosis);
    expect(saved.review.history, isEmpty);
    expect(saved.masteredAt, isNull);
    await _proof(tester, 'edited-note');
    expect(tester.takeException(), isNull);
    await h.finish();
  });

  testWidgets('新增图片取消不写入；选图后持久化相对路径，不改变答案和掌握', (tester) async {
    Uint8List? picked;
    final h = await _open(tester, picker: () async => picked);
    await tester.tap(find.text('查看解析'));
    await h.settle(10);
    await tester.tap(find.text('文字解析').first);
    await h.settle(10);
    await tester.ensureVisible(find.text('新增图片'));
    await tester.tap(find.text('新增图片'));
    await h.settle(10);
    final repository = h.container.read(mistakeRepositoryProvider);
    expect(
      (await tester.runAsync(() => repository.getById('first')))!
          .explanationImagePaths,
      isEmpty,
    );
    picked = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jRZkAAAAASUVORK5CYII=',
    );
    await tester.tap(find.text('新增图片'));
    await h.settle(20);
    final saved = (await tester.runAsync(() => repository.getById('first')))!;
    expect(saved.explanationImagePaths.single, startsWith('problems/'));
    expect(saved.explanationImagePaths.single, isNot(startsWith('/')));
    expect(saved.finalAnswer, _entry('first').finalAnswer);
    expect(saved.review.history, isEmpty);
    expect(saved.masteredAt, isNull);
    expect(tester.takeException(), isNull);
    await h.finish();
  });

  testWidgets('没有答案时显示真实空态；举一反三沿用知识点练习', (tester) async {
    final h = await _open(tester);
    final repository = h.container.read(mistakeRepositoryProvider);
    await tester.runAsync(
      () => repository.save(
        _entry('first').copyWith(finalAnswer: null, methodPoints: const []),
      ),
    );
    await h.settle(15);
    await tester.tap(find.text('查看解析'));
    await h.settle(10);
    expect(find.text('查看答案'), findsNothing);
    expect(find.textContaining('还没有'), findsWidgets);
    await tester.tap(find.text('举一反三'));
    await h.settle(30);
    expect(h.location, AppRoutes.practiceSession);
    expect(
      (await tester.runAsync(() => repository.getById('first')))!.masteredAt,
      isNull,
    );
    expect(tester.takeException(), isNull);
    await h.finish();
  });

  testWidgets('没有答案时空态里直接重做：建关联原错题的讲题会话并进入讲题页，信息里不排复习', (tester) async {
    final h = await _open(tester);
    final repository = h.container.read(mistakeRepositoryProvider);
    await tester.runAsync(
      () => repository.save(
        _entry('first').copyWith(finalAnswer: null, methodPoints: const []),
      ),
    );
    await h.settle(15);
    // 没有答案进不了复习队列，显示复习时间会骗人
    expect(find.text('下次复习'), findsNothing);
    await tester.tap(find.text('查看解析'));
    await h.settle(10);
    await _proof(tester, 'analysis-no-answer');
    await tester.tap(find.text('重做一遍'));
    await h.settle(20);
    final sessions = (await tester.runAsync(
      () =>
          h.container.read(tutorSessionRepositoryProvider).watchRecent().first,
    ))!;
    expect(sessions.single.mistakeId, 'first');
    expect(h.location, AppRoutes.tutor(sessions.single.id));
    expect(tester.takeException(), isNull);
    await h.finish();
  });

  testWidgets('附图逐张移除要二次确认；删除整条错题时一并清掉附图文件', (tester) async {
    final h = await _open(tester, picker: () async => _png);
    final repository = h.container.read(mistakeRepositoryProvider);
    final images = h.container.read(problemImageStoreProvider);
    Future<bool> exists(String path) async => (await tester.runAsync(
      () async => (await images.resolve(path)).existsSync(),
    ))!;
    await tester.tap(find.text('查看解析'));
    await h.settle(10);
    await tester.tap(find.text('文字解析').first);
    await h.settle(10);
    for (var i = 0; i < 2; i++) {
      await tester.ensureVisible(find.text('新增图片'));
      await tester.tap(find.text('新增图片'));
      await h.settle(20);
    }
    Future<MistakeEntry> latest() async => (await tester
        .runAsync<MistakeEntry?>(() => repository.getById('first')))!;
    await tester.ensureVisible(find.text('移除图片').last);
    await h.settle(5);
    await _proof(tester, 'analysis-images');
    var saved = await latest();
    expect(saved.explanationImagePaths, hasLength(2));
    final removed = saved.explanationImagePaths.first;
    final kept = saved.explanationImagePaths.last;
    expect(await exists(removed), isTrue);
    expect(await exists(kept), isTrue);

    // 取消：什么都不变
    await tester.ensureVisible(find.text('移除图片').first);
    await tester.tap(find.text('移除图片').first);
    await h.settle(10);
    expect(find.text('移除这张图片？'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await h.settle(10);
    saved = await latest();
    expect(saved.explanationImagePaths, [removed, kept]);
    expect(await exists(removed), isTrue);

    // 确认：只少这一张，文件也没了；答案、掌握不受影响
    await tester.tap(find.text('移除图片').first);
    await h.settle(10);
    await tester.tap(find.text('移除图片').last);
    await h.settle(15);
    saved = await latest();
    expect(saved.explanationImagePaths, [kept]);
    expect(await exists(removed), isFalse);
    expect(await exists(kept), isTrue);
    expect(saved.finalAnswer, _entry('first').finalAnswer);
    expect(saved.masteredAt, isNull);

    // 删除整条错题：剩下的附图一起清掉
    await tester.tap(find.text('关闭解析'));
    await h.settle(10);
    await tester.tap(find.text('编辑'));
    await h.settle(8);
    await tester.tap(find.text('删除'));
    await h.settle(10);
    await tester.tap(find.text('删除').last);
    await h.settle(15);
    expect(await tester.runAsync(() => repository.getById('first')), isNull);
    expect(await exists(kept), isFalse);
    expect(tester.takeException(), isNull);
    await h.finish();
  });

  testWidgets('信息编辑保留掌握与撤销，删除仍需确认', (tester) async {
    final h = await _open(tester);
    final repository = h.container.read(mistakeRepositoryProvider);
    await tester.tap(find.text('编辑'));
    await h.settle(8);
    await tester.tap(find.text('标记为已掌握'));
    await h.settle(12);
    expect(
      (await tester.runAsync(() => repository.getById('first')))!.masteredAt,
      isNotNull,
    );
    // 已掌握的不再排复习：信息里没有「下次复习」
    expect(find.text('下次复习'), findsNothing);
    await tester.tap(find.text('撤销'));
    await h.settle(12);
    expect(
      (await tester.runAsync(() => repository.getById('first')))!.masteredAt,
      isNull,
    );
    expect(find.text('下次复习'), findsOneWidget);
    await tester.tap(find.text('编辑'));
    await h.settle(8);
    await tester.tap(find.text('删除'));
    await h.settle(10);
    expect(find.text('删除这道错题？'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await h.settle(10);
    expect(await tester.runAsync(() => repository.getById('first')), isNotNull);
    await tester.tap(find.text('编辑'));
    await h.settle(8);
    await tester.tap(find.text('删除'));
    await h.settle(10);
    await tester.tap(find.text('删除').last);
    await h.settle(15);
    expect(await tester.runAsync(() => repository.getById('first')), isNull);
    expect(tester.takeException(), isNull);
    await h.finish();
  });

  for (final size in [
    const Size(834, 1194),
    const Size(390, 844),
    const Size(1180, 820),
  ]) {
    testWidgets('横竖屏和窄窗 ${size.width.toInt()}：130% 字号、解析目录和信息可达', (
      tester,
    ) async {
      final h = await _open(tester, size: size);
      await tester.runAsync(
        () => h.container
            .read(preferencesProvider.notifier)
            .update((p) => p.copyWith(textScale: TextScaleOption.extraLarge)),
      );
      await h.settle(15);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('查看解析'));
      await h.settle(15);
      await _proof(tester, 'analysis-${size.width.toInt()}-large');
      await tester.ensureVisible(find.text('文字解析').first);
      await tester.tap(find.text('文字解析').first);
      await h.settle(12);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('关闭解析'));
      await h.settle(10);
      await tester.tap(find.text('错题信息'));
      await h.settle(10);
      expect(find.text('来源'), findsOneWidget);
      expect(find.text('一对一讲题'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await h.finish();
    });
  }
}
