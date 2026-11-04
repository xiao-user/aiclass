import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:aiclass_pad/app/router/app_router.dart';
import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/core/error/app_exception.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/capture/data/image_pipeline.dart';
import 'package:aiclass_pad/features/capture/data/recognition_repositories.dart';
import 'package:aiclass_pad/features/capture/domain/capture_models.dart';
import 'package:aiclass_pad/features/capture/domain/recognition_repository.dart';
import 'package:aiclass_pad/features/capture/presentation/capture_flow_controller.dart';
import 'package:aiclass_pad/features/capture/presentation/widgets/page_regions_view.dart';
import 'package:aiclass_pad/features/capture/presentation/widgets/recognition_card.dart';
import 'package:aiclass_pad/features/mistakes/mistakes.dart';
import 'package:aiclass_pad/features/tutor/data/tutor_providers.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_block.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_protocol.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_repositories.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_session.dart';
import 'package:aiclass_pad/features/tutor/presentation/widgets/tutor_dialogue.dart';
import 'package:aiclass_pad/features/tutor/presentation/widgets/tutor_input_bar.dart';
import 'package:aiclass_pad/shared/data/problem_image_store.dart';
import 'package:aiclass_pad/shared/data/settings_providers.dart';
import 'package:aiclass_pad/shared/domain/app_preferences.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:aiclass_pad/shared/domain/problem.dart';
import 'package:aiclass_pad/shared/ink/ink_controller.dart';
import 'package:aiclass_pad/shared/ink/ink_models.dart';
import 'package:aiclass_pad/shared/ink/ink_reading.dart';
import 'package:aiclass_pad/shared/ink/scratchpad_layer.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import '../../helpers.dart';
import '../../support/app_harness.dart';
import '../../support/fake_ink_reader.dart';
import '../../support/pad_actions.dart';

/// 拍题讲题页（capture.md「拍题讲题页」）：拍完直接进来的一个页面——上面是题号条，左边是矫正后的整页和
/// 题框，右边是识别结果和讲题。识别、讲题都用假的（识别马上有结果、AI 只说测试推送的话），
/// 这里看的是页面自己的逻辑：选中 = 开讲、每道题各自保留、改题干 / 存错题本 / 结束 / 重讲、各种状态。
void main() {
  const wide = Size(1180, 820);
  const medium = Size(800, 1100);
  const compact = Size(420, 900);

  final demo = loadDemoContent();
  final photo = File('test/fixtures/photo_page_small.jpg').readAsBytesSync();
  // 照片里没有纸、一片灰：整张图当一页，清晰度检查不通过
  final blank = img.encodeJpg(
    img.Image(width: 400, height: 300)..clear(img.ColorRgb8(120, 120, 120)),
  );

  late Directory documents;
  late _ScriptedTutor tutor;

  setUp(() {
    documents = Directory.systemTemp.createTempSync('capture_solve_test');
    tutor = _ScriptedTutor();
  });

  tearDown(() => documents.deleteSync(recursive: true));

  RecognitionRepository mock() =>
      MockRecognitionRepository(() async => demo, latency: Duration.zero);

  /// 等一件事发生：每一步让界面走 50 毫秒，真的 isolate、文件读写有时间干活。
  Future<void> until(AppHarness h, bool Function() done) async {
    for (var i = 0; i < 120; i++) {
      if (done()) return;
      await h.tester.pump(const Duration(milliseconds: 50));
      await h.tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
    }
    fail('等了很久仍没到');
  }

  /// 拍了一张照片，打开拍题讲题页。[started]：等第 1 题开讲。
  Future<AppHarness> open(
    WidgetTester tester, {
    Size size = wide,
    Uint8List? image,
    CaptureSource source = CaptureSource.camera,
    RecognitionRepository? recognition,
    bool begin = true,
    bool started = true,
    List<Override> overrides = const [],
  }) async {
    final h = AppHarness(tester);
    await h.start(
      size: size,
      overrides: <Override>[
        documentsDirectoryProvider.overrideWith((ref) async => documents),
        recognitionRepositoryProvider.overrideWithValue(recognition ?? mock()),
        tutorRepositoryProvider.overrideWithValue(tutor),
        ...overrides,
      ],
    );
    if (begin) {
      // 和真实的流程一样：先在相机页（它一打开就重置拍题流程），拍了照，再 push 拍题讲题页，
      // 这样「重拍」「返回」回到相机页
      h.go(AppRoutes.capture);
      await h.settle(6);
      final ok = await tester.runAsync(
        () => h.container
            .read(captureFlowProvider.notifier)
            .begin(image ?? photo, source),
      );
      expect(ok, isTrue);
      unawaited(h.container.read(appRouterProvider).push(AppRoutes.solve));
    } else {
      h.go(AppRoutes.solve);
    }
    await h.settle(6);
    if (begin && started) await until(h, () => tutor.starts.isNotEmpty);
    return h;
  }

  final tabs = find.byType(AppQuestionTabs);
  Finder tab(String label) =>
      find.descendant(of: tabs, matching: find.text(label));
  Finder frame(String label) => find.descendant(
    of: find.byType(PageRegionsView),
    matching: find.text(label),
  );

  CaptureFlowState flow(AppHarness h) => h.container.read(captureFlowProvider);

  group('横屏：上面题号条，左边整页，右边识别结果和讲题', () {
    testWidgets('题目卡在一题未答时可打开板书，沿用当前题而不另开一对一', (tester) async {
      final h = await open(tester);
      final session = tutor.starts.single;
      tutor.reply(session.sessionId, '先看这道题的条件。');
      await h.settle(12);
      await tester.ensureVisible(find.text('看板书讲解'));
      await tester.tap(find.text('看板书讲解'));
      await until(h, () => tutor.inputs.isNotEmpty);
      expect(tutor.inputs.single.sessionId, session.sessionId);
      expect(
        tutor.inputs.single.input,
        const StudentInput.command(command: TutorCommand.showExplanation),
      );
      expect(h.location, AppRoutes.explain(session.sessionId));
      expect(tutor.starts, hasLength(1));
      tutor._streams[session.sessionId]!.add(
        const TutorEvent.blockCompleted(
          turnId: 'board',
          block: TutorBlock.beat(
            id: 'board-1',
            say: '先列式。',
            acts: [
              BoardAct(
                act: BoardActKind.write,
                line: 'l1',
                content: '根据题目条件列式。',
              ),
            ],
          ),
        ),
      );
      await h.settle(8);
      expect(find.text('思路分析'), findsOneWidget);
      h.container.read(appRouterProvider).pop();
      await h.settle(8);
      expect(h.location, AppRoutes.solve);
      expect(flow(h).recognized.first.problem.id, session.problem.id);
      expect(tester.takeException(), isNull);
      await h.finish();
    });

    testWidgets('识别前使用设备端滤镜图，网关换了方向后图片和题框一起换到新图', (tester) async {
      final gate = Completer<void>();
      final page = RecognizedPage(
        bytes: img.encodeJpg(
          img.Image(width: 360, height: 640)
            ..clear(img.ColorRgb8(225, 220, 200)),
        ),
        width: 360,
        height: 640,
      );
      final h = await open(
        tester,
        recognition: _Gated(_WithPage(mock(), page), gate.future),
        started: false,
      );
      final before = tester.widget<PageRegionsView>(
        find.byType(PageRegionsView),
      );
      expect(before.bytes, same(flow(h).processed!.displayBytes));
      expect(before.problems, isEmpty);
      gate.complete();
      await until(h, () => tutor.starts.isNotEmpty);
      final after = tester.widget<PageRegionsView>(
        find.byType(PageRegionsView),
      );
      expect(after.size, const Size(360, 640));
      expect(after.bytes, same(flow(h).page!.displayBytes));
      expect(after.bytes, isNot(same(page.bytes)));
      final shown = img.decodeJpg(after.bytes)!;
      expect(shown.width, 360);
      expect(shown.height, 640);
      expect(shown.getPixel(30, 30).r, greaterThanOrEqualTo(245));
      expect(after.problems[1].region, const Rect.fromLTWH(0.1, 0.4, 0.8, 0.2));
      await tester.tap(frame('2'));
      await until(h, () => tutor.starts.length == 2);
      expect(tutor.starts[1].problem.id, demo.problems[1].problem.id);
      await h.finish();
    });

    testWidgets('识别出来：题号条出现，第 1 题自动选中、马上开讲；左边整页每道题一个框', (tester) async {
      final h = await open(tester);

      expect(find.byType(AppStudyLayout), findsOneWidget);
      final workspace = tester.getRect(find.byType(ScratchpadLayer));
      expect(workspace.left, AppSpacing.l);
      expect(workspace.right, wide.width - AppSpacing.l);
      // 输入区固定在右栏底部，左侧照片继续使用完整工作区高度。
      final input = tester.getRect(find.byType(TutorInputBar));
      final photo = tester.getRect(find.byType(PageRegionsView));
      expect(input.left, greaterThan(photo.right));
      expect(input.left, photo.right + AppSpacing.l);
      expect(
        tester.getRect(find.byType(TutorFooter)).bottom,
        workspace.bottom - AppSpacing.l,
      );
      final attribution = tester.getRect(find.byType(AppTutorAttribution));
      expect(attribution.top, greaterThan(input.bottom));
      expect(attribution.center.dx, input.center.dx);
      expect(find.text('内容由AI生成'), findsOneWidget);
      expect(find.byIcon(AppIcons.pause), findsOneWidget);
      expect(find.byIcon(AppIcons.stop), findsNothing);
      expect(photo.bottom, greaterThan(input.top));
      expect(
        tester.widget<TutorInputBar>(find.byType(TutorInputBar)).compact,
        isTrue,
      );
      expect(input.right, wide.width - AppSpacing.l * 2);
      // 题号条：识别出几道题就几个胶囊，选中的展开成"第 N 题"
      for (final label in ['重拍', '按单题重新框']) {
        final action = find.widgetWithText(AppButton, label);
        expect(action, findsOneWidget);
        final rect = tester.getRect(action);
        expect(rect.top, lessThan(AppScaffold.headerHeight));
        expect(
          rect.center.dx,
          greaterThan(wide.width / 2),
          reason: '操作集中在顶部右侧',
        );
      }
      expect(tab('第 1 题'), findsOneWidget);
      expect(tab('2'), findsOneWidget);
      expect(tab('3'), findsOneWidget);
      // 左边：整页 + 每道题一个框（角上是题号），不是单个题目
      expect(find.byType(PageRegionsView), findsOneWidget);
      final view = tester.widget<PageRegionsView>(find.byType(PageRegionsView));
      expect(view.bytes, same(flow(h).processed!.displayBytes));
      expect(view.bytes, isNot(same(flow(h).pageBytes)));
      final shown = img.decodeJpg(view.bytes)!;
      expect(shown.width.toDouble(), view.size.width);
      expect(shown.height.toDouble(), view.size.height);
      for (final label in ['1', '2', '3']) {
        expect(frame(label), findsOneWidget);
      }
      // 右边：第一条是识别结果卡，不用再确认
      expect(find.byType(RecognitionCard), findsOneWidget);
      expect(find.text('识别结果'), findsOneWidget);
      expect(find.text('改一下'), findsOneWidget);
      expect(find.text('存入错题本'), findsOneWidget);
      // 选中就开讲：只开了这一道
      expect(tutor.starts.map((s) => s.problem.id), [
        demo.problems[0].problem.id,
      ]);
      await h.finish();
    });

    testWidgets('点题号条 = 选中这道题，直接开讲；切回来不重新开讲', (tester) async {
      final h = await open(tester);

      await tester.tap(tab('3'));
      await until(h, () => tutor.starts.length == 2);
      expect(tutor.starts[1].problem.id, demo.problems[2].problem.id);
      expect(tab('第 3 题'), findsOneWidget);
      expect(tab('第 1 题'), findsNothing);

      await tester.tap(tab('1'));
      await h.settle(6);
      expect(tab('第 1 题'), findsOneWidget);
      expect(tutor.starts, hasLength(2), reason: '第 1 题讲过了，不重新开讲');
      expect(h.location, AppRoutes.solve);
      await h.finish();
    });

    testWidgets('点页面上的框 = 选中这道题，不用再"进入"', (tester) async {
      final h = await open(tester);

      await tester.tap(frame('2'));
      await until(h, () => tutor.starts.length == 2);
      expect(tutor.starts[1].problem.id, demo.problems[1].problem.id);
      expect(tab('第 2 题'), findsOneWidget);
      expect(h.location, AppRoutes.solve, reason: '还在这一页，没有再进另一页');
      await h.finish();
    });

    testWidgets('每道题各自保留：切走再切回来对话还在；切走的题里 AI 的回复照常收完', (tester) async {
      final h = await open(tester);
      final first = tutor.starts[0].sessionId;

      tutor.reply(first, '第一题的讲解');
      await until(h, () => find.textContaining('第一题的讲解').evaluate().isNotEmpty);
      // 第一条 AI 内容到了：悄悄让网关给下一题备课，只备一次
      expect(tutor.prepared, [demo.problems[1].problem.id]);

      await tester.tap(tab('3'));
      await until(h, () => tutor.starts.length == 2);
      expect(
        find.textContaining('第一题的讲解'),
        findsNothing,
        reason: '第 3 题的右边是它自己的对话',
      );
      // 第 1 题已经切走，AI 还在回复：接着收完
      tutor.reply(first, '第一题的补充', turn: 't2');
      await h.settle(8);

      await tester.tap(tab('1'));
      await h.settle(8);
      expect(find.textContaining('第一题的讲解'), findsOneWidget);
      expect(find.textContaining('第一题的补充'), findsOneWidget);
      expect(tutor.starts, hasLength(2));
      expect(tutor.prepared, hasLength(1), reason: '补充不是第一条内容，不再备课');
      await h.finish();
    });

    testWidgets('讲完一道：题号条上打勾，主按钮是「下一题」，点了去还没讲的那道', (tester) async {
      final h = await open(tester);

      tutor.finish(tutor.starts[0].sessionId, 't1');
      await until(h, () => find.text('下一题').evaluate().isNotEmpty);
      await h.settle(6); // 等复制的结束浮层完成滑入后再点按钮。
      expect(
        find.descendant(of: tabs, matching: find.byIcon(AppIcons.check)),
        findsOneWidget,
      );
      expect(find.text('再拍一道'), findsNothing);

      await tester.tap(find.text('下一题'));
      await until(h, () => tutor.starts.length == 2);
      expect(tutor.starts[1].problem.id, demo.problems[1].problem.id);
      expect(tab('第 2 题'), findsOneWidget);
      await h.finish();
    });

    testWidgets('全部讲完：主按钮是「再拍一道」，回相机页', (tester) async {
      final h = await open(tester);

      // 第 1 题讲完，下一题、再下一题
      tutor.finish(tutor.starts[0].sessionId, 't1');
      await until(h, () => find.text('下一题').evaluate().isNotEmpty);
      await h.settle(6); // 等复制的结束浮层完成滑入后再点按钮。
      await tester.tap(find.text('下一题'));
      await until(h, () => tutor.starts.length == 2);
      tutor.finish(tutor.starts[1].sessionId, 't1');
      await until(h, () => find.text('下一题').evaluate().isNotEmpty);
      await h.settle(6); // 等复制的结束浮层完成滑入后再点按钮。
      await tester.tap(find.text('下一题'));
      await until(h, () => tutor.starts.length == 3);

      // 最后一道讲完：没有没讲的了
      tutor.finish(tutor.starts[2].sessionId, 't1');
      await until(h, () => find.text('再拍一道').evaluate().isNotEmpty);
      await h.settle(6); // 等复制的结束浮层完成滑入后再点按钮。
      expect(find.text('下一题'), findsNothing);
      expect(
        find.descendant(of: tabs, matching: find.byIcon(AppIcons.check)),
        findsNWidgets(3),
      );

      await tester.tap(find.text('再拍一道'));
      await h.settle(8);
      expect(h.location, AppRoutes.capture);
      await h.finish();
    });
  });

  group('识别结果卡', () {
    testWidgets('改一下：原来那次标为已结束，用改好的题目重新开讲', (tester) async {
      final h = await open(tester);
      final first = tutor.starts[0].sessionId;

      await tester.tap(find.text('改一下'));
      await h.settle(6);
      expect(find.text('修改题目文字'), findsOneWidget);
      await tester.enterText(
        find.descendant(
          of: find.byType(AppDialog),
          matching: find.byType(EditableText),
        ),
        '改好的题目：计算 1+1',
      );
      await tester.tap(find.text('保存'));
      await until(h, () => tutor.starts.length == 2);

      expect(tutor.starts[1].problem.stem, '改好的题目：计算 1+1');
      expect(tutor.starts[1].problem.id, tutor.starts[0].problem.id);
      expect(flow(h).recognized[0].problem.stem, '改好的题目：计算 1+1');
      final old = await tester.runAsync(
        () => h.container.read(tutorSessionRepositoryProvider).get(first),
      );
      expect(old!.abandoned, isTrue, reason: '改之前的那次讲题不再出现在"继续上次"里');
      await h.finish();
    });

    testWidgets('存入错题本：存一次，记下是哪次讲题存的；按钮变成已存入', (tester) async {
      final h = await open(tester);
      final first = tutor.starts[0].sessionId;

      await tester.tap(find.text('存入错题本'));
      await h.settle(8);

      final saved = await tester.runAsync(
        () => h.container.read(mistakeRepositoryProvider).getAll(),
      );
      final mine = saved!.where((m) => m.sessionId == first).toList();
      expect(mine, hasLength(1));
      expect(mine.single.source, MistakeSource.manual);
      expect(mine.single.problem.id, demo.problems[0].problem.id);

      final button = find.widgetWithText(AppButton, '已存入错题本');
      expect(button, findsOneWidget);
      expect(tester.widget<AppButton>(button).onPressed, isNull);
      expect(find.text('存入错题本'), findsNothing);
      await h.finish();
    });
  });

  group('结束讲题', () {
    testWidgets('只结束选中的这道：留在页面上，输入区换成"已结束 + 重新讲"，重新讲用新的会话', (tester) async {
      final h = await open(tester);
      final first = tutor.starts[0].sessionId;

      await tester.tap(find.text('结束讲题'));
      await h.settle(6);
      expect(find.text('现在结束讲题？'), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(AppDialog),
          matching: find.text('结束讲题'),
        ),
      );
      await h.settle(8);

      expect(find.text('这道题的讲题已结束'), findsOneWidget);
      expect(find.text('结束讲题'), findsNothing, reason: '结束了就没有"结束讲题"了');
      expect(tab('第 1 题'), findsOneWidget, reason: '还在这一页，可以切到别的题');
      expect(find.byType(RecognitionCard), findsOneWidget);

      await tester.tap(find.text('重新讲这道题'));
      await until(h, () => tutor.starts.length == 2);
      expect(tutor.starts[1].sessionId, isNot(first));
      expect(find.text('这道题的讲题已结束'), findsNothing);
      expect(find.text('结束讲题'), findsOneWidget);
      await h.finish();
    });

    testWidgets('「继续讲」：不结束', (tester) async {
      final h = await open(tester);
      await tester.tap(find.text('结束讲题'));
      await h.settle(6);
      await tester.tap(find.text('继续讲'));
      await h.settle(8);
      expect(find.text('这道题的讲题已结束'), findsNothing);
      expect(find.text('结束讲题'), findsOneWidget);
      await h.finish();
    });
  });

  group('草稿纸', () {
    testWidgets('识别出来之前没有草稿纸；有了以后每道题自己一张，切题时收起、切回来还是那一张', (tester) async {
      final gate = Completer<void>();
      final h = await open(
        tester,
        recognition: _Gated(mock(), gate.future),
        started: false,
      );
      expect(find.byType(AppFab), findsNothing);
      expect(find.text('正在识别整页，会把每道题分开…'), findsOneWidget);
      // 整页先显示（矫正好就有），识别结果出来以后才有题号条和框
      expect(find.byType(PageRegionsView), findsOneWidget);
      expect(tabs, findsNothing);

      gate.complete();
      await until(h, () => tutor.starts.isNotEmpty);
      expect(find.byType(AppFab), findsOneWidget);
      InkController? ink() => tester
          .widget<ScratchpadLayer>(find.byType(ScratchpadLayer))
          .controller;
      final one = ink();
      expect(one, isNotNull);

      await tester.tap(find.byType(AppFab));
      await h.settle(8);
      expect(find.byType(AppFloatingPanel), findsOneWidget);

      await tester.tap(find.text('收起'));
      await h.settle(8);
      await tester.tap(find.byType(AppFab));
      await h.settle(8);
      expect(find.byType(AppFloatingPanel), findsOneWidget);
      // 切题：弹层收起，换一张纸
      await tester.tap(tab('2'));
      await until(h, () => tutor.starts.length == 2);
      await h.settle(8);
      expect(find.byType(AppFloatingPanel), findsNothing);
      final two = ink();
      expect(two, isNotNull);
      expect(two, isNot(same(one)));

      await tester.tap(tab('1'));
      await h.settle(8);
      expect(ink(), same(one));
      await h.finish();
    });

    group('识别（草稿纸识别，tutor.md「草稿纸识别」）', () {
      late FakeInkReader reader;

      setUp(() => reader = FakeInkReader(text: '\$2x=4\$\n\$x=2\$'));

      Future<AppHarness> openWithReader(WidgetTester tester) => open(
        tester,
        overrides: [inkReaderProvider.overrideWithValue(reader)],
      );

      InkController pad(WidgetTester tester) => tester
          .widget<ScratchpadLayer>(find.byType(ScratchpadLayer))
          .controller!;

      Future<void> openAndWrite(AppHarness h) async {
        await h.tester.tap(find.byType(AppFab));
        await h.settle(8);
        pad(h.tester).commitStroke('s1', [
          const InkPoint(100, 100, 0.5),
          const InkPoint(260, 100, 0.5),
        ]);
        await h.tester.pump();
      }

      String inputText(WidgetTester tester) => tester
          .widget<EditableText>(find.byType(EditableText).last)
          .controller
          .text;

      testWidgets('文字放进这道题自己的输入框；切到别的题不串，切回来还在', (tester) async {
        final h = await openWithReader(tester);
        await openAndWrite(h);
        await tester.tap(padAction('识别'));
        await h.settle(10);

        expect(reader.requests, hasLength(1));
        expect(find.byType(AppFloatingPanel), findsNothing);
        expect(inputText(tester), '2x=4；x=2');
        expect(find.text('已写进输入框，核对后再发送'), findsOneWidget);

        // 切到第 2 题：它的输入框是空的，笔迹是另一张纸
        await tester.tap(tab('2'));
        await until(h, () => tutor.starts.length == 2);
        await h.settle(8);
        expect(inputText(tester), isEmpty);
        expect(pad(tester).strokes, isEmpty);

        // 第 2 题也可以识别，写进第 2 题的输入框
        reader.answer = InkReading('\$-5\$');
        await openAndWrite(h);
        await tester.tap(padAction('识别'));
        await h.settle(10);
        expect(inputText(tester), '-5');

        await tester.tap(tab('1'));
        await h.settle(8);
        expect(inputText(tester), '2x=4；x=2', reason: '第 1 题的输入没有被第 2 题的识别改掉');
        await h.finish();
      });

      testWidgets('识别途中切到别的题：这次识别取消，字不会写到别的题里', (tester) async {
        reader.hold = true;
        final h = await openWithReader(tester);
        await openAndWrite(h);
        await tester.tap(padAction('识别'));
        await h.settle(4);

        await tester.tap(tab('2'));
        await until(h, () => tutor.starts.length == 2);
        await h.settle(8);
        expect(reader.requests.single.isCancelled, isTrue);
        reader.release();
        await h.settle(8);
        expect(inputText(tester), isEmpty);
        await tester.tap(tab('1'));
        await h.settle(8);
        expect(inputText(tester), isEmpty);
        await h.finish();
      });

      testWidgets('这道题的讲题结束了：输入区换成「已结束」，草稿纸里没有「识别」', (tester) async {
        final h = await openWithReader(tester);
        await tester.tap(find.text('结束讲题'));
        await h.settle(6);
        await tester.tap(
          find.descendant(
            of: find.byType(AppDialog),
            matching: find.text('结束讲题'),
          ),
        );
        await h.settle(8);
        expect(find.text('这道题的讲题已结束'), findsOneWidget);

        await tester.tap(find.byType(AppFab));
        await h.settle(8);
        expect(find.byType(AppFloatingPanel), findsOneWidget);
        expect(padAction('识别'), findsNothing);
        await h.finish();
      });
    });
  });

  group('识别中、失败、没有数据', () {
    testWidgets('识别中：整页先显示，右边是进度；超过 3 秒换一句话', (tester) async {
      final gate = Completer<void>();
      final h = await open(
        tester,
        recognition: _Gated(mock(), gate.future),
        started: false,
      );
      expect(find.text('正在识别整页，会把每道题分开…'), findsOneWidget);
      expect(find.byType(PageRegionsView), findsOneWidget);
      expect(find.byType(RecognitionCard), findsNothing);
      expect(find.byType(ThinkingBackground), findsOneWidget);
      final background = tester.element(find.byType(ThinkingBackground));

      await tester.pump(const Duration(seconds: 3));
      // 旧的一句先淡出，新的一句再淡入：不会新旧两句叠在一起
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('题目有点长，马上就好…'), findsOneWidget);

      gate.complete();
      await until(h, () => tutor.starts.isNotEmpty);
      expect(find.text('题目有点长，马上就好…'), findsNothing);
      expect(find.byType(RecognitionCard), findsOneWidget);
      expect(find.byType(ThinkingBackground), findsOneWidget);
      expect(
        tester.element(find.byType(ThinkingBackground)),
        same(background),
        reason: '识别结束只替换右侧内容，保留同一个背景',
      );
      await h.finish();
    });

    testWidgets('网络出错：失败说明 + 「重试」「重拍」，重试不用重新拍', (tester) async {
      final repository = _Failing(mock(), failures: 1);
      final h = await open(tester, recognition: repository, started: false);
      await until(h, () => find.text('重试').evaluate().isNotEmpty);
      expect(find.byType(EmptyView), findsOneWidget);
      expect(find.byType(ThinkingBackground), findsOneWidget);
      expect(find.text('重拍'), findsNWidgets(2), reason: '失败页一个，顶栏一个');
      expect(tabs, findsNothing);

      await tester.tap(find.text('重试'));
      await until(h, () => tutor.starts.isNotEmpty);
      expect(repository.calls, 2);
      expect(tab('第 1 题'), findsOneWidget);
      expect(find.byType(EmptyView), findsNothing);
      await h.finish();
    });

    testWidgets('认不出题目：只有「重拍」，重试也一样', (tester) async {
      final repository = _Failing(
        mock(),
        failures: 5,
        error: const RecognitionFailedException('no problem in image'),
      );
      final h = await open(tester, recognition: repository, started: false);
      await until(h, () => find.byType(EmptyView).evaluate().isNotEmpty);
      expect(find.text('重试'), findsNothing);
      expect(find.text('重拍'), findsNWidgets(2));
      await h.finish();
    });

    testWidgets('没有流程数据（直接打开地址）：没有识别到题目 + 「重拍」，点了回上一页', (tester) async {
      final h = await open(tester, begin: false);
      expect(find.text('这张图里好像没有找到题目，换个角度重拍试试'), findsOneWidget);
      expect(find.byType(PageRegionsView), findsNothing);

      await tester.tap(find.text('重拍'));
      await h.settle(8);
      // 直接打开地址时下面是首页（正常流程里下面是相机页，见其他测试）
      expect(h.location, AppRoutes.home);
      await h.finish();
    });
  });

  group('照片和单题', () {
    testWidgets('照片有点糊：右边上面一条提示，带「重拍」；识别和讲题照常进行', (tester) async {
      final h = await open(tester, image: blank);
      final prepared = flow(h).prepared!;
      expect(find.text('照片有点糊，重拍会更准'), findsOneWidget);
      expect(tab('第 1 题'), findsOneWidget);

      await tester.tap(
        find.descendant(of: find.byType(AppCallout), matching: find.text('重拍')),
      );
      await h.settle(8);
      expect(h.location, AppRoutes.capture);
      expect(flow(h).prepared, isNull);
      await tester.runAsync(() async {
        await expectLater(
          const ImagePipeline().process(prepared, Quad.inset()),
          throwsA(isA<CancelledException>()),
        );
      });
      await h.finish();
    });

    testWidgets('手写的题：不查照片质量，没有「重拍」「按单题重新框」', (tester) async {
      final h = await open(
        tester,
        image: blank,
        source: CaptureSource.handwriting,
      );
      expect(find.text('照片有点糊，重拍会更准'), findsNothing);
      expect(find.text('重拍'), findsNothing);
      expect(find.text('按单题重新框'), findsNothing);
      // 单题：一个胶囊，没有题号就叫"第 1 道"
      expect(tab('第 1 道'), findsOneWidget);
      expect(find.byType(RecognitionCard), findsOneWidget);
      await h.finish();
    });

    testWidgets('按单题重新框：去框题页；确认以后又回到拍题讲题页，这次是一道题', (tester) async {
      final h = await open(tester);
      expect(find.text('按单题重新框'), findsOneWidget);
      final source = flow(h).prepared!.source;

      await tester.tap(find.text('按单题重新框'));
      await h.settle(8);
      expect(h.location, AppRoutes.crop);
      expect(flow(h).mode, CaptureMode.single);
      expect(flow(h).prepared!.source, same(source));

      await tester.tap(find.widgetWithText(AppButton, '确认'));
      await until(
        h,
        () => h.location == AppRoutes.solve && tutor.starts.length == 2,
      );
      expect(flow(h).recognized, hasLength(1));
      expect(flow(h).prepared!.source, same(source));
      expect(tab('第 1 道'), findsOneWidget);
      expect(find.text('按单题重新框'), findsNothing, reason: '已经是单题了');
      await h.finish();
    });
  });

  group('窗口大小', () {
    testWidgets('竖屏：整页图在上面，可以收起 / 展开；收起以后讲题的地方更大', (tester) async {
      final h = await open(tester, size: medium);
      expect(find.byType(PageRegionsView), findsOneWidget);
      // 窗口高，整页图最多占 38%
      expect(
        tester.getSize(find.byType(PageRegionsView)).height,
        lessThanOrEqualTo(medium.height * 0.38),
      );
      final talk = tester.getRect(find.byType(RecognitionCard)).top;

      await tester.tap(find.text('收起整页'));
      await h.settle(8);
      expect(find.byType(PageRegionsView), findsNothing);
      expect(find.text('展开整页'), findsOneWidget);
      expect(tester.getRect(find.byType(RecognitionCard)).top, lessThan(talk));

      await tester.tap(find.text('展开整页'));
      await h.settle(8);
      expect(find.byType(PageRegionsView), findsOneWidget);
      expect(find.text('收起整页'), findsOneWidget);
      await h.finish();
    });

    testWidgets('窄窗：整页图默认收起，用题号条切题；展开后点框也能切', (tester) async {
      final h = await open(tester, size: compact);
      expect(find.byType(PageRegionsView), findsNothing);
      expect(find.text('展开整页'), findsOneWidget);

      await tester.tap(find.text('展开整页'));
      await h.settle(8);
      // 输入区占了不少地方：整页图让着对话区，不到 38%，但也不会小到看不清
      final pageHeight = tester.getSize(find.byType(PageRegionsView)).height;
      expect(pageHeight, lessThan(compact.height * 0.38));
      expect(pageHeight, greaterThanOrEqualTo(120));
      await tester.tap(frame('2'));
      await until(h, () => tutor.starts.length == 2);
      expect(tab('第 2 题'), findsOneWidget);
      await h.finish();
    });

    for (final (name, size) in [
      ('横屏', wide),
      ('竖屏', medium),
      ('窄窗', compact),
    ]) {
      testWidgets('$name × 特大字号：识别出来、讲完了，都不溢出', (tester) async {
        final h = await open(tester, size: size);
        await tester.runAsync(
          () => h.container
              .read(preferencesProvider.notifier)
              .update((p) => p.copyWith(textScale: TextScaleOption.extraLarge)),
        );
        await h.settle(8);
        expect(tester.takeException(), isNull);

        tutor.finish(tutor.starts[0].sessionId, 't1');
        await until(h, () => find.text('下一题').evaluate().isNotEmpty);
        await h.settle(6); // 等复制的结束浮层完成滑入后再点按钮。
        await h.settle(8);
        expect(tester.takeException(), isNull);
        await h.finish();
      });
    }
  });
}

/// 由测试手动推送事件的讲题服务：AI 只说测试让它说的话。每次开讲都记下是哪个会话、哪道题。
class _ScriptedTutor implements TutorRepository {
  @override
  Stream<TutorEvent> explainProblem({
    required String sessionId,
    required Problem problem,
    required TutorContext context,
  }) => sendInput(
    sessionId: sessionId,
    input: const StudentInput.command(command: TutorCommand.showExplanation),
  );

  final starts = <({String sessionId, Problem problem})>[];
  final inputs = <({String sessionId, StudentInput input})>[];
  final prepared = <String>[];
  final _streams = <String, StreamController<TutorEvent>>{};

  Stream<TutorEvent> _stream(String sessionId) =>
      (_streams[sessionId] = StreamController<TutorEvent>()).stream;

  @override
  Stream<TutorEvent> startSession({
    required String sessionId,
    required Problem problem,
    required TutorContext context,
  }) {
    starts.add((sessionId: sessionId, problem: problem));
    return _stream(sessionId);
  }

  @override
  Stream<TutorEvent> sendInput({
    required String sessionId,
    required StudentInput input,
    String? eventId,
  }) {
    inputs.add((sessionId: sessionId, input: input));
    return _stream(sessionId);
  }

  @override
  Future<void> restore({
    required String sessionId,
    required Problem problem,
    required TutorContext context,
    required List<StudentInput> history,
    List<TutorConversationMessage> conversation = const [],
  }) async {}

  @override
  Future<void> cancel(String sessionId) async {}

  @override
  Future<void> prepare({
    required Problem problem,
    required Grade grade,
    TutorContext? context,
  }) async {
    prepared.add(problem.id);
  }

  /// AI 说一段话（一个完整的回合）。
  void reply(String sessionId, String text, {String turn = 't1'}) {
    _streams[sessionId]!
      ..add(TutorEvent.turnStarted(turnId: turn))
      ..add(
        TutorEvent.blockCompleted(
          turnId: turn,
          block: TutorBlock.text(id: 'b-$turn', markdown: text),
        ),
      )
      ..add(
        TutorEvent.turnCompleted(
          turnId: turn,
          phase: TutorPhase.solve,
          awaiting: const AwaitingInput(kind: AwaitingKind.text),
          hint: const HintState(),
        ),
      );
  }

  /// 这道题讲完了：独立做出来，一个提示都没用。
  void finish(String sessionId, String turn) {
    _streams[sessionId]!
      ..add(TutorEvent.turnStarted(turnId: turn))
      ..add(
        TutorEvent.turnCompleted(
          turnId: turn,
          phase: TutorPhase.completed,
          awaiting: const AwaitingInput(),
          hint: const HintState(),
          outcome: const SessionOutcome(
            solved: true,
            hintsUsed: 0,
            maxHintLevel: 0,
            wrongAttempts: 0,
          ),
        ),
      );
  }
}

/// 识别要等 [gate] 放行才有结果。
class _Gated with RecognitionEventsFromResult implements RecognitionRepository {
  _Gated(this._inner, this._gate);

  final RecognitionRepository _inner;
  final Future<void> _gate;

  @override
  Future<RecognitionResult> recognize(
    ProcessedImage image, {
    CaptureMode mode = CaptureMode.single,
    Grade? grade,
    TextbookEdition? textbook,
    String? sampleProblemId,
  }) async {
    await _gate;
    return _inner.recognize(
      image,
      mode: mode,
      grade: grade,
      sampleProblemId: sampleProblemId,
    );
  }
}

class _WithPage
    with RecognitionEventsFromResult
    implements RecognitionRepository {
  _WithPage(this.inner, this.page);
  final RecognitionRepository inner;
  final RecognizedPage page;

  @override
  Future<RecognitionResult> recognize(
    ProcessedImage image, {
    CaptureMode mode = CaptureMode.single,
    Grade? grade,
    TextbookEdition? textbook,
    String? sampleProblemId,
  }) async {
    final result = await inner.recognize(
      image,
      mode: mode,
      grade: grade,
      sampleProblemId: sampleProblemId,
    );
    return RecognitionResult(
      problems: [
        for (var i = 0; i < result.problems.length; i++)
          RecognizedProblem(
            result.problems[i].problem,
            label: '${i + 1}',
            region: Rect.fromLTWH(0.1, 0.1 + i * 0.3, 0.8, 0.2),
          ),
      ],
      page: page,
    );
  }
}

/// 前 [failures] 次识别出错，之后正常。
class _Failing
    with RecognitionEventsFromResult
    implements RecognitionRepository {
  _Failing(
    this._inner, {
    required this.failures,
    this.error = const NetworkException('offline'),
  });

  final RecognitionRepository _inner;
  final AppException error;
  int failures;
  int calls = 0;

  @override
  Future<RecognitionResult> recognize(
    ProcessedImage image, {
    CaptureMode mode = CaptureMode.single,
    Grade? grade,
    TextbookEdition? textbook,
    String? sampleProblemId,
  }) {
    calls++;
    if (failures > 0) {
      failures--;
      throw error;
    }
    return _inner.recognize(
      image,
      mode: mode,
      grade: grade,
      sampleProblemId: sampleProblemId,
    );
  }
}
