import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/core/storage/app_database.dart';
import 'package:aiclass_pad/features/ask/data/ask_providers.dart';
import 'package:aiclass_pad/features/ask/data/mock/mock_ask_repository.dart';
import 'package:aiclass_pad/features/ask/data/selection_reader.dart';
import 'package:aiclass_pad/features/ask/domain/ask_models.dart';
import 'package:aiclass_pad/features/ask/presentation/circle_ask_panel.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_protocol.dart';
import 'package:aiclass_pad/features/tutor/tutor.dart';
import 'package:aiclass_pad/shared/circle/circle_capture.dart';
import 'package:aiclass_pad/shared/data/settings_providers.dart';
import 'package:aiclass_pad/shared/demo/demo_content.dart';
import 'package:aiclass_pad/shared/domain/app_preferences.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast.dart';

import 'support/app_harness.dart';

class RecordingAsk extends MockAskRepository {
  AskContext? received;
  @override
  Stream<TutorEvent> startSession({
    required String sessionId,
    required String question,
    required AskContext context,
  }) {
    received = context;
    return super.startSession(
      sessionId: sessionId,
      question: question,
      context: context,
    );
  }
}

class ControlledReader extends SelectionReader {
  ControlledReader() : super(Dio(), mock: true);
  final result = Completer<String?>();
  int calls = 0;
  @override
  Future<String?> read(Uint8List image, String source, CancelToken cancel) {
    expect(image, isNotEmpty);
    calls++;
    return result.future;
  }
}

Future<ui.Image> snapshot() async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawColor(const Color(0xfffafafa), ui.BlendMode.src);
  final picture = recorder.endRecording();
  final image = await picture.toImage(800, 600);
  picture.dispose();
  return image;
}

Future<void> circle(WidgetTester tester) async {
  const center = Offset(230, 260);
  const radius = 80.0;
  final gesture = await tester.startGesture(center + const Offset(radius, 0));
  for (var i = 1; i <= 40; i++) {
    await gesture.moveTo(
      center +
          Offset(math.cos(i * math.pi / 20), math.sin(i * math.pi / 20)) *
              radius,
    );
  }
  await gesture.up();
}

void main() {
  testWidgets('圈选传递独立上下文，关闭保留原页面', (tester) async {
    final repo = RecordingAsk();
    final h = AppHarness(tester);
    await h.start(
      overrides: [
        circleSnapshotProvider.overrideWithValue((_) => snapshot()),
        askRepositoryProvider.overrideWithValue(repo),
      ],
    );
    final route = h.location;
    final beforeRecords = await tester.runAsync(
      () => AppDatabase.practiceRecords.count(h.database.db),
    );
    final beforeSessions = await tester.runAsync(
      () => AppDatabase.tutorSessions.find(h.database.db),
    );
    await tester.tap(find.byKey(const ValueKey('circle-ask-entry')));
    await h.settle();
    await circle(tester);
    await h.settle(40);
    expect(find.byType(CircleAskPanel), findsOneWidget);
    expect(repo.received?.selection?.text, contains('演示识别'));
    expect(repo.received?.selection?.source, route);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await h.settle();
    expect(find.byType(CircleAskPanel), findsNothing);
    expect(h.location, route);
    expect(
      await tester.runAsync(
        () async => {
          for (final row in await AppDatabase.tutorSessions.find(h.database.db))
            row.key: row.value,
        },
      ),
      {for (final row in beforeSessions!) row.key: row.value},
      reason: 'independent circle help must not create a teaching lesson',
    );
    expect(
      await tester.runAsync(
        () => AppDatabase.practiceRecords.count(h.database.db),
      ),
      beforeRecords,
    );
    expect(find.byKey(const ValueKey('circle-ask-entry')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await h.finish();
  });

  testWidgets('讲题中圈选续接原会话且不生成新作答证据', (tester) async {
    final h = AppHarness(tester);
    await h.start(
      overrides: [circleSnapshotProvider.overrideWithValue((_) => snapshot())],
    );
    final demo = await tester.runAsync(
      () => h.container.read(demoContentProvider.future),
    );
    final session = await tester.runAsync(
      () => h.container
          .read(tutorSessionRepositoryProvider)
          .create(demo!.byId('demo-discount')!.problem),
    );
    h.go(AppRoutes.tutor(session!.id));
    await h.settle(45);
    final before = h.container
        .read(tutorControllerProvider(session.id))
        .session!;
    final beforeRecords = await tester.runAsync(
      () => AppDatabase.practiceRecords.count(h.database.db),
    );
    await tester.tap(find.byKey(const ValueKey('circle-ask-entry')));
    await h.settle();
    await circle(tester);
    await h.settle(45);
    final after = h.container
        .read(tutorControllerProvider(session.id))
        .session!;
    expect(h.location, AppRoutes.tutor(session.id));
    expect(find.byType(CircleAskPanel), findsNothing);
    expect(after.id, before.id);
    expect(after.turns.length, greaterThan(before.turns.length));
    final input =
        after.turns.where((t) => t.input != null).last.input! as CommandInput;
    expect(input.command, TutorCommand.dontUnderstand);
    expect(input.focusText, contains('演示识别'));
    expect(after.outcome, isNull);
    expect(
      await tester.runAsync(
        () => AppDatabase.practiceRecords.count(h.database.db),
      ),
      beforeRecords,
    );
    expect(tester.takeException(), isNull);
    await h.finish();
  });

  testWidgets('识别期间原讲题已结束时，保留圈选并打开答疑面板', (tester) async {
    final reader = ControlledReader();
    final h = AppHarness(tester);
    await h.start(
      overrides: [
        circleSnapshotProvider.overrideWithValue((_) => snapshot()),
        selectionReaderProvider.overrideWithValue(reader),
      ],
    );
    final demo = await tester.runAsync(
      () => h.container.read(demoContentProvider.future),
    );
    final session = await tester.runAsync(
      () => h.container
          .read(tutorSessionRepositoryProvider)
          .create(demo!.byId('demo-discount')!.problem),
    );
    h.go(AppRoutes.tutor(session!.id));
    await h.settle(45);
    await tester.tap(find.byKey(const ValueKey('circle-ask-entry')));
    await h.settle();
    await circle(tester);
    await h.settle();
    final controller = h.container.read(
      tutorControllerProvider(session.id).notifier,
    );
    for (final input in [
      const StudentInput.command(command: TutorCommand.iSolvedIt),
      const StudentInput.number(value: '120'),
      const StudentInput.number(value: '200'),
    ]) {
      controller.send(input, displayText: '原会话完成');
      // 解出原题那一轮多了一句收尾的话（模拟服务按真实节奏逐字吐，约多 0.6 秒）
      await h.settle(60);
    }
    final completed = h.container
        .read(tutorControllerProvider(session.id))
        .session!;
    expect(completed.isCompleted, isTrue);
    reader.result.complete('x+3');
    await h.settle(40);
    expect(find.byType(CircleAskPanel), findsOneWidget);
    expect(
      h.container
          .read(tutorControllerProvider(session.id))
          .session!
          .turns
          .length,
      completed.turns.length,
    );
    expect(tester.takeException(), isNull);
    await h.finish();
  });

  testWidgets('取消后到达的识别结果不能打开面板；切页取消选择', (tester) async {
    final reader = ControlledReader();
    final h = AppHarness(tester);
    await h.start(
      overrides: [
        circleSnapshotProvider.overrideWithValue((_) => snapshot()),
        selectionReaderProvider.overrideWithValue(reader),
      ],
    );
    await tester.tap(find.byKey(const ValueKey('circle-ask-entry')));
    await h.settle();
    await circle(tester);
    await h.settle();
    expect(reader.calls, 1);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    reader.result.complete('x + 3');
    await h.settle();
    expect(find.byType(CircleAskPanel), findsNothing);
    await tester.tap(find.byKey(const ValueKey('circle-ask-entry')));
    await h.settle();
    h.go(AppRoutes.ask);
    await h.settle();
    expect(find.text('用笔圈住想问的内容，抬笔开始提问'), findsNothing);
    expect(find.byKey(const ValueKey('circle-ask-entry')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await h.finish();
  });

  testWidgets('窄窗与 130% 字号的面板可追问，返回先关闭圈选', (tester) async {
    final h = AppHarness(tester);
    await h.start(
      size: const Size(390, 844),
      overrides: [
        circleSnapshotProvider.overrideWithValue((_) => snapshot()),
        initialPreferencesProvider.overrideWithValue(
          const AppPreferences(textScale: TextScaleOption.extraLarge),
        ),
      ],
    );
    await tester.tap(find.byKey(const ValueKey('circle-ask-entry')));
    await h.settle();
    await circle(tester);
    await h.settle(40);
    expect(find.byType(CircleAskPanel), findsOneWidget);
    expect(find.byType(EditableText), findsOneWidget);
    expect(tester.takeException(), isNull);
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await h.settle();
    expect(tester.takeException(), isNull);
    await tester.binding.handlePopRoute();
    await h.settle();
    expect(find.byType(CircleAskPanel), findsNothing);
    expect(h.location, AppRoutes.home);
    await h.finish();
  });

  testWidgets('无效落笔不触发识别，隐私设置无圈选入口', (tester) async {
    final reader = ControlledReader();
    final h = AppHarness(tester);
    await h.start(
      overrides: [
        circleSnapshotProvider.overrideWithValue((_) => snapshot()),
        selectionReaderProvider.overrideWithValue(reader),
      ],
    );
    await tester.tap(find.byKey(const ValueKey('circle-ask-entry')));
    await h.settle();
    await tester.tapAt(const Offset(200, 200));
    await h.settle();
    expect(reader.calls, 0);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    h.go('/me/settings');
    await h.settle();
    expect(find.byKey(const ValueKey('circle-ask-entry')), findsNothing);
    await h.finish();
  });
}
