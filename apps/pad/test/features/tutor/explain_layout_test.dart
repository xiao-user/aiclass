import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/design_system/widgets/board_writing.dart';
import 'package:aiclass_pad/features/ask/data/ask_providers.dart';
import 'package:aiclass_pad/features/ask/data/mock/mock_ask_repository.dart';
import 'package:aiclass_pad/features/ask/domain/ask_models.dart';
import 'package:aiclass_pad/features/tutor/data/tutor_providers.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_block.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_protocol.dart';
import 'package:aiclass_pad/features/tutor/presentation/explain_controller.dart';
import 'package:aiclass_pad/shared/data/settings_providers.dart';
import 'package:aiclass_pad/shared/domain/app_preferences.dart';
import 'package:aiclass_pad/shared/domain/problem.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/app_harness.dart';
import '../../support/fake_tutor.dart';
import 'explain_page_test.dart' as playback;

class _Help extends MockAskRepository {
  AskContext? received;
  int calls = 0;
  bool cancelled = false;
  late final events = StreamController<TutorEvent>(
    onCancel: () => cancelled = true,
  );

  @override
  Stream<TutorEvent> startSession({
    required String sessionId,
    required String question,
    required AskContext context,
  }) {
    calls++;
    received = context;
    return events.stream;
  }
}

const _problem = Problem(
  id: 'board-design-discount',
  stem: '进价 80 元，按标价的八折出售，仍可获利 20%。求标价。',
);
const _beats = [
  TutorBlock.beat(
    id: 'b1',
    say: '先算实际售价。',
    acts: [
      BoardAct(
        act: BoardActKind.card,
        card: 'sale',
        kind: 'step',
        title: '先算实际售价',
      ),
      BoardAct(
        act: BoardActKind.write,
        line: 'price',
        kind: 'formula',
        content: r'80\times(1+20\%)=96\text{（元）}',
      ),
    ],
  ),
  TutorBlock.beat(
    id: 'b2',
    say: '同一个售价，两种表达。八折后的售价是标价的 0.8 倍，它与刚才算出的 96 元相等。',
    acts: [
      BoardAct(
        act: BoardActKind.card,
        card: 'equation',
        kind: 'step',
        title: '用标价表示售价',
      ),
      BoardAct(
        act: BoardActKind.write,
        line: 'variable',
        content: r'设标价为 $x$ 元。',
      ),
      BoardAct(
        act: BoardActKind.write,
        line: 'current',
        kind: 'formula',
        content: '0.8x=96',
      ),
      BoardAct(act: BoardActKind.highlight, line: 'current'),
    ],
  ),
];

Future<(AppHarness, FakeTutor, String)> _open(
  WidgetTester tester, {
  Size size = const Size(1180, 820),
  _Help? help,
  Problem problem = _problem,
  List<TutorBlock> beats = _beats,
  bool pause = true,
  TextScaleOption scale = TextScaleOption.standard,
}) async {
  final h = AppHarness(tester);
  final fake = FakeTutor();
  await h.start(
    size: size,
    demoData: false,
    overrides: [
      tutorRepositoryProvider.overrideWithValue(fake),
      initialPreferencesProvider.overrideWithValue(
        AppPreferences(textScale: scale),
      ),
      if (help != null) askRepositoryProvider.overrideWithValue(help),
    ],
  );
  if (const bool.fromEnvironment('BOARD_NATIVE_PROOF')) {
    // 图像比较只捕获应用内容；宿主 iPad 的物理安全区不能套进 DPR=1 的合成窗口。
    tester.view
      ..padding = const FakeViewPadding()
      ..viewPadding = const FakeViewPadding();
  }
  final session = (await tester.runAsync(
    () => h.container.read(tutorSessionRepositoryProvider).create(problem),
  ))!;
  h.container.read(explainControllerProvider(session.id).notifier).resumeBeat =
      1;
  h.go(AppRoutes.explain(session.id));
  await h.settle(4);
  for (final beat in beats) {
    fake.last.add(TutorEvent.blockCompleted(turnId: 't', block: beat));
  }
  await tester.pump();
  await tester.pump();
  if (pause) {
    await tester.tap(playback.tooltip('暂停'));
    await tester.pump();
  }
  // 暂停操作会展开控制区并重算板书视口；等待重排后的跟随滚动完成再验证。
  await tester.pump(const Duration(milliseconds: 400));
  if (pause) await tester.pumpAndSettle();
  return (h, fake, session.id);
}

Future<void> _fonts(WidgetTester tester) async {
  if (!const bool.fromEnvironment('BOARD_VISUAL_PROOF') ||
      const bool.fromEnvironment('BOARD_NATIVE_PROOF')) {
    return;
  }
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
    const fontPath = String.fromEnvironment('BOARD_READING_FONT');
    if (fontPath.isNotEmpty) {
      await (FontLoader(AppTypography.readingFontFamily)..addFont(
            Future.value(
              ByteData.sublistView(await File(fontPath).readAsBytes()),
            ),
          ))
          .load();
    }
  });
}

Future<void> _proof(WidgetTester tester, String name) async {
  final path = const bool.fromEnvironment('BOARD_NATIVE_PROOF')
      ? '${Directory.systemTemp.path}/board-native-proof'
      : const String.fromEnvironment('BOARD_PROOF_DIR');
  if (!const bool.fromEnvironment('BOARD_VISUAL_PROOF') || path.isEmpty) return;
  await tester.runAsync(() async {
    final view = tester.binding.renderViews.first;
    final image = await (view.debugLayer! as OffsetLayer).toImage(
      view.paintBounds,
    );
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    await Directory(path).create(recursive: true);
    await File('$path/$name.png').writeAsBytes(data!.buffer.asUint8List());
    image.dispose();
  });
}

void main() {
  testWidgets('书写光标：跟随末字换行，暂停不漂移，旋转后重新贴合文字', (tester) async {
    await _fonts(tester);
    final (h, _, _) = await _open(
      tester,
      size: const Size(1180, 737.5),
      pause: false,
      problem: const Problem(
        id: 'pen-cursor-angles',
        stem: '已知∠α的补角是137°39′，则∠α的余角度数是______。',
      ),
      beats: const [
        TutorBlock.beat(id: 'intro', say: '先看定义。'),
        TutorBlock.beat(
          id: 'write',
          say: '先把补角和余角的定义写清楚，再根据两角之和计算角的度数。',
          acts: [
            BoardAct(act: BoardActKind.card, card: 'analysis', kind: 'step'),
            BoardAct(
              act: BoardActKind.write,
              line: 'definition',
              content: '补角定义：若两角和为180°，则两角互为补角；余角定义：若两角和为90°，则两角互为余角。',
            ),
          ],
        ),
      ],
    );
    RenderBoardWriting current() =>
        tester.renderObject(find.byType(BoardWriting));
    await tester.runAsync(
      () => precacheImage(
        ResizeImage.resizeIfNeeded(
          256,
          null,
          const AssetImage('assets/art/explain-pencil.png'),
        ),
        tester.element(find.byType(BoardWriting)),
      ),
    );
    await tester.pump();
    final first = current().cursorOffset;
    final layoutSize = current().size;
    await _proof(tester, 'pen-start-landscape');
    await playback.play(tester, 2500);
    final wrapped = current().cursorOffset;
    expect(wrapped.dy, greaterThan(first.dy));
    expect(current().size, layoutSize, reason: '显现进度不改变排版');
    await _proof(tester, 'pen-wrapped-landscape');
    await tester.tap(playback.tooltip('暂停'));
    await tester.pumpAndSettle();
    final paused = current().cursorOffset;
    await tester.pump(const Duration(seconds: 2));
    expect(current().cursorOffset, paused);
    await _proof(tester, 'pen-paused-landscape');
    tester.view.physicalSize = const Size(820, 1180);
    await tester.pumpAndSettle();
    final paragraph = tester.renderObject<RenderParagraph>(
      find
          .descendant(
            of: find.byType(BoardWriting),
            matching: find.byType(RichText),
          )
          .first,
    );
    expect(current().cursorOffset.dx, lessThanOrEqualTo(paragraph.size.width));
    expect(playback.tooltip('继续讲解'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _proof(tester, 'pen-paused-portrait');
    await h.finish();
  });

  testWidgets('参考图同题：左原题右手写解析，按参考比例与 iPad 横竖屏采集', (tester) async {
    await _fonts(tester);
    final (h, _, _) = await _open(
      tester,
      size: const Size(1180, 737.5),
      pause: false,
      problem: const Problem(
        id: 'reference-angles',
        stem: '已知∠α的补角是137°39′，则∠α的余角度数是______。',
      ),
      beats: const [
        TutorBlock.beat(
          id: 'definition',
          say: '先看补角和余角的定义。',
          acts: [
            BoardAct(
              act: BoardActKind.card,
              card: 'analysis',
              kind: 'step',
              title: '',
            ),
            BoardAct(
              act: BoardActKind.write,
              line: 'definition',
              kind: 'text',
              content: '补角定义：若两角和为180°，则两角互为补角；余角定义：若两角和为90°，则两角互为余角',
            ),
          ],
        ),
        TutorBlock.beat(
          id: 'alpha',
          say: r'$\angle\alpha=180^\circ-137^\circ39^\prime$',
          acts: [
            BoardAct(
              act: BoardActKind.write,
              line: 'alpha',
              kind: 'text',
              content: r'求 $\angle\alpha$ 度数：$\angle\alpha=180^\circ-137^\circ39^\prime$',
            ),
            BoardAct(act: BoardActKind.highlight, line: 'alpha'),
          ],
        ),
      ],
    );
    final question = tester.getRect(
      find.byKey(const ValueKey('explain-problem-scroll')),
    );
    final board = tester.getRect(
      find.byKey(const ValueKey('explain-board-scroll')),
    );
    expect(question.right, lessThanOrEqualTo(board.left));
    expect(
      question.width / (question.width + board.width),
      closeTo(0.45, 0.01),
    );
    expect(find.text('思路分析'), findsOneWidget);
    expect(tester.takeException(), isNull);
    // 字幕尚在未闭合公式内，板上公式已按动作出现；与参考图同一书写状态。
    await _proof(tester, 'reference-landscape');
    await tester.tap(playback.tooltip('暂停'));
    tester.view.physicalSize = const Size(820, 1180);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('explain-stacked')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _proof(tester, 'reference-portrait');
    // 同一原生场景重复切换语速（字幕区的菜单），验证菜单关闭后的播放位置与暂停状态。
    await tester.tap(find.text('标准语速'));
    await tester.pumpAndSettle();
    await _proof(tester, 'speed-picker');
    await tester.tap(find.text('1.25×').last);
    await tester.pumpAndSettle();
    expect(playback.tooltip('继续讲解'), findsOneWidget);
    expect(playback.progress('2 / 2'), findsOneWidget);
    await tester.tap(find.text('1.25×'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1.5×').last);
    await tester.pumpAndSettle();
    expect(find.text('1.5×'), findsOneWidget);
    expect(playback.tooltip('继续讲解'), findsOneWidget);
    expect(playback.progress('2 / 2'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await h.finish();
  });

  testWidgets('同题横竖屏重排：暂停和当前位置保留，已有公式可见', (tester) async {
    await _fonts(tester);
    final (h, _, _) = await _open(tester);
    expect(find.byKey(const ValueKey('explain-side-by-side')), findsOneWidget);
    expect(playback.tooltip('继续讲解'), findsOneWidget);
    expect(find.widgetWithText(AppButton, '解释这一行'), findsOneWidget);
    expect(
      tester.widget<MathLine>(find.byType(MathLine).last).latex,
      '0.8x=96',
    );
    await tester.tap(playback.tooltip('继续讲解'));
    await playback.play(
      tester,
      (_beats.last as BeatBlock).say.runes.length * 100 + 40,
    );
    await tester.tap(playback.tooltip('暂停'));
    await tester.pump(const Duration(milliseconds: 400));
    await _proof(tester, 'landscape-paused');
    final state = h.container.read(explainControllerProvider(_openId(h)));
    tester.view.physicalSize = const Size(820, 1180);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('explain-stacked')), findsOneWidget);
    expect(playback.tooltip('继续讲解'), findsOneWidget);
    expect(playback.tooltip('继续讲解'), findsOneWidget);
    expect(
      tester
          .getRect(find.byType(MathLine).last)
          .overlaps(
            tester.getRect(find.byKey(const ValueKey('explain-board-scroll'))),
          ),
      isTrue,
    );
    expect(h.container.read(explainControllerProvider(_openId(h))), state);
    await _proof(tester, 'portrait-paused');
    // iPad 底部 Home 指示区：纸面可以延伸，交互区域必须留在安全区内。
    tester.view
      ..physicalSize = const Size(1180, 820)
      ..padding = const FakeViewPadding(bottom: 24)
      ..viewPadding = const FakeViewPadding(bottom: 24);
    await tester.pumpAndSettle();
    final helpAction = tester.getRect(find.widgetWithText(AppButton, '解释这一行'));
    expect(helpAction.bottom, lessThanOrEqualTo(820 - 24));
    await _proof(tester, 'landscape-safe-area');
    expect(tester.takeException(), isNull);
    await h.finish();
  });

  for (final size in [
    const Size(1180, 820),
    const Size(820, 1180),
    const Size(440, 600),
  ]) {
    testWidgets('当前行求助 $size：传原题与已显示板书，暂停且关闭后不自动播放', (tester) async {
      final help = _Help();
      final (h, fake, id) = await _open(tester, size: size, help: help);
      final previous = h.container.read(explainControllerProvider(id));
      await tester.tap(find.widgetWithText(AppButton, '解释这一行'));
      await h.settle(12);
      expect(help.calls, 1);
      expect(help.received!.selection!.text, r'$$0.8x=96$$');
      expect(help.received!.selection!.contextText, contains(_problem.stem));
      expect(help.received!.selection!.contextText, contains('80'));
      expect(help.received!.selection!.contextText, isNot(contains('120')));
      expect(help.received!.selection!.source, AppRoutes.explain(id));
      expect(fake.requests, [
        const StudentInput.command(command: TutorCommand.showExplanation),
      ]);
      expect(h.container.read(explainControllerProvider(id)), previous);
      final boardScroll = find.byKey(const ValueKey('explain-board-scroll'));
      final currentLine = find
          .descendant(of: boardScroll, matching: find.byType(MathLine))
          .last;
      final viewport = tester.getRect(boardScroll);
      final lineRect = tester.getRect(currentLine);
      expect(
        viewport.contains(lineRect.topLeft) &&
            viewport.contains(lineRect.bottomRight),
        isTrue,
        reason: '求助打开后当前公式仍完整可见：$size',
      );
      expect(tester.takeException(), isNull);
      await _proof(tester, 'help-${size.width.toInt()}');
      // 追问时键盘占据下方空间，关闭入口、输入草稿和请求仍须保留。
      final input = tester.widget<EditableText>(find.byType(EditableText));
      input.controller.text = '为什么是 0.8 倍？';
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      await h.settle(4);
      expect(tester.takeException(), isNull, reason: '求助键盘状态：$size');
      expect(
        find
            .byWidgetPredicate((w) => w is AppIconButton && w.tooltip == '关闭')
            .hitTestable(),
        findsOneWidget,
      );
      expect(
        tester.getRect(find.byKey(const ValueKey('ask-composer'))).bottom,
        lessThanOrEqualTo(size.height - 280),
      );
      await _proof(tester, 'help-keyboard-${size.width.toInt()}');
      tester.view.resetViewInsets();
      await h.settle(4);
      expect(help.calls, 1, reason: '键盘重排不重新发起求助');
      expect(help.cancelled, isFalse);
      expect(
        tester.widget<EditableText>(find.byType(EditableText)).controller.text,
        '为什么是 0.8 倍？',
      );
      if (size.width == 1180) {
        tester.view.physicalSize = const Size(820, 1180);
        await h.settle(4);
        expect(help.calls, 1, reason: '求助中转屏不重新发起请求');
        expect(help.cancelled, isFalse);
        expect(
          tester
              .widget<EditableText>(find.byType(EditableText))
              .controller
              .text,
          '为什么是 0.8 倍？',
        );
        final rotatedBoard = tester.getRect(boardScroll);
        final rotatedLine = tester.getRect(currentLine);
        expect(
          rotatedBoard.contains(rotatedLine.topLeft) &&
              rotatedBoard.contains(rotatedLine.bottomRight),
          isTrue,
        );
        expect(tester.takeException(), isNull);
        await _proof(tester, 'help-rotated-820');
        tester.view.physicalSize = size;
        await h.settle(4);
      }
      await tester.tap(
        find.byWidgetPredicate((w) => w is AppIconButton && w.tooltip == '关闭'),
      );
      await h.settle(4);
      expect(playback.tooltip('继续讲解'), findsOneWidget);
      expect(help.cancelled, isTrue);
      expect(playback.tooltip('继续讲解'), findsOneWidget);
      await playback.play(tester, 1500);
      expect(playback.tooltip('继续讲解'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await h.finish();
      // 取消后清理事件流；在假时钟中 pump 排空 close 的微任务。
      unawaited(help.events.close());
      await tester.pump();
    });
  }

  testWidgets('130% 字号下横竖屏及窄窗仍能暂停和求助', (tester) async {
    for (final size in [
      const Size(1180, 820),
      const Size(820, 1180),
      const Size(440, 600),
    ]) {
      final (h, _, _) = await _open(
        tester,
        size: size,
        scale: TextScaleOption.extraLarge,
      );
      expect(playback.tooltip('继续讲解').hitTestable(), findsOneWidget);
      expect(
        find.widgetWithText(AppButton, '解释这一行').hitTestable(),
        findsOneWidget,
      );
      final board = tester.getRect(
        find.byKey(const ValueKey('explain-board-scroll')),
      );
      final currentLine = tester.getRect(find.byType(MathLine).last);
      expect(
        board.contains(currentLine.topLeft) &&
            board.contains(currentLine.bottomRight),
        isTrue,
        reason: '当前公式应完整留在板书可见范围：$size',
      );
      await _proof(tester, 'large-${size.width.toInt()}');
      expect(tester.takeException(), isNull, reason: '$size');
      await h.finish();
    }
  });

  testWidgets('查看原题先暂停，关闭后保留播放位置', (tester) async {
    final (h, _, _) = await _open(tester);
    await tester.tap(
      find.byWidgetPredicate(
        (w) => w is AppMenuButton<String> && w.tooltip == '讲解选项',
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('查看原题'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(AppDialog), findsOneWidget);
    await tester.tap(find.widgetWithText(AppButton, '关闭'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(playback.tooltip('继续讲解'), findsOneWidget);
    expect(find.byType(MathLine), findsNWidgets(2));
    expect(tester.takeException(), isNull);
    await h.finish();
  });
}

String _openId(AppHarness h) => h.location.split('/').last;
