import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:aiclass_pad/app/router/app_router.dart';
import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/core/error/app_exception.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/capture/data/image_pipeline.dart';
import 'package:aiclass_pad/features/capture/data/recognition_repositories.dart';
import 'package:aiclass_pad/features/capture/domain/capture_models.dart';
import 'package:aiclass_pad/features/capture/domain/recognition_event.dart';
import 'package:aiclass_pad/features/capture/domain/recognition_repository.dart';
import 'package:aiclass_pad/features/capture/presentation/capture_flow_controller.dart';
import 'package:aiclass_pad/features/capture/presentation/widgets/page_regions_view.dart';
import 'package:aiclass_pad/features/capture/presentation/widgets/recognition_card.dart';
import 'package:aiclass_pad/features/tutor/data/tutor_providers.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_block.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_protocol.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_repositories.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_session.dart';
import 'package:aiclass_pad/features/tutor/presentation/tutor_controller.dart';
import 'package:aiclass_pad/features/tutor/presentation/widgets/dialogue_view.dart';
import 'package:aiclass_pad/features/tutor/presentation/widgets/session_complete_card.dart';
import 'package:aiclass_pad/shared/data/problem_image_store.dart';
import 'package:aiclass_pad/shared/data/settings_providers.dart';
import 'package:aiclass_pad/shared/domain/app_preferences.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:aiclass_pad/shared/domain/problem.dart';
import 'package:aiclass_pad/shared/ink/ink_models.dart';
import 'package:aiclass_pad/shared/ink/scratchpad_layer.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/app_harness.dart';

const invitation = '先自己想一想，可以在草稿纸上试一试';
String reading(int n) => '已读出 $n 道题，还在读后面的题…';
String interrupted(int n) => '已读出 $n 道题，后面的题没读完';
const pageUnavailable = '整页图没能加载，可以先从题号选题';
const tutorContext = TutorContext(
  grade: Grade.grade8,
  textbook: TextbookEdition.pep,
  hintStrictness: HintStrictness.standard,
);

class Recognition
    with RecognitionEventsFromResult
    implements RecognitionRepository {
  final events = StreamController<RecognitionEvent>();
  int seq = 0;
  int count = 0;
  int cancelled = 0;
  int retries = 0;
  int downloads = 0;
  Completer<RecognitionResult>? legacy;
  Completer<RecognizedPage?>? image;
  final beforeRetry = <void Function()>[];
  void feed(String type, Map<String, dynamic> fields) => events.add(
    RecognitionEvent.parse(
      type,
      jsonEncode({
        'event': type,
        'recognitionId': 'r',
        'seq': ++seq,
        ...fields,
      }),
    ),
  );
  void page({bool remote = false}) => feed('page', {
    'pageRevision': 1,
    'width': 200,
    'height': 300,
    if (remote) 'page': {'url': '/page.jpg', 'width': 200, 'height': 300},
  });
  void problem() {
    final i = count++;
    feed('problem', {
      'pageRevision': 1,
      'itemId': 'r:$i',
      'index': i,
      'problem': {
        'id': 'same-bank-id',
        'stem': '题目 $i',
        'type': 'fill',
        'knowledgePointIds': <String>[],
        'recognition': {'label': '${i + 1}', 'confidence': 1.0},
      },
    });
  }

  void regions() => feed('regions', {
    'pageRevision': 1,
    'items': [
      for (var i = 0; i < count; i++)
        {
          'itemId': 'r:$i',
          'index': i,
          'region': {'x': 0.1, 'y': 0.1 + i * 0.3, 'width': 0.8, 'height': 0.2},
        },
    ],
  });
  void done() => feed('done', {'count': count});
  void error() => feed('error', {
    'count': count,
    'code': 'timeout',
    'message': 'test',
    'retryable': true,
    'stage': 'read',
  });
  RecognitionResult replacement() => const RecognitionResult(
    problems: [
      RecognizedProblem(
        Problem(id: 'new', stem: '新题'),
        label: '新',
      ),
    ],
  );
  @override
  Stream<RecognitionEvent> recognizePage(
    ProcessedImage image, {
    Grade? grade,
    TextbookEdition textbook = TextbookEdition.pep,
  }) {
    events.onCancel = () {
      cancelled++;
    };
    return events.stream;
  }

  @override
  Future<RecognitionResult> recognize(
    ProcessedImage image, {
    CaptureMode mode = CaptureMode.single,
    Grade? grade,
    TextbookEdition? textbook,
    String? sampleProblemId,
  }) async {
    retries++;
    for (final check in beforeRetry) {
      check();
    }
    return legacy?.future ?? replacement();
  }

  @override
  Future<RecognizedPage?> downloadPage(RecognitionPageRef page) {
    downloads++;
    return image!.future;
  }
}

// 只用于覆盖缺年级快照；事件仍由 S3A 控制器消费。
class NullGradeFlow extends CaptureFlowController {
  @override
  Future<bool> recognize() {
    state = CaptureFlowState(
      stage: state.stage,
      mode: state.mode,
      source: state.source,
      prepared: state.prepared,
      quad: state.quad,
      processed: state.processed,
      profileId: state.profileId,
    );
    return super.recognize();
  }
}

class Source implements PreparedImageSource {
  @override
  void dispose() {}
}

class Pipeline extends ImagePipeline {
  final bytes = File('test/fixtures/photo_page_small.jpg').readAsBytesSync();
  Completer<Uint8List>? crop;
  Completer<Uint8List>? filter;
  int crops = 0;
  @override
  Future<PreparedImage> prepare(
    Uint8List raw, {
    bool detectDocument = false,
  }) async => PreparedImage(
    bytes: bytes,
    width: 200,
    height: 300,
    source: Source(),
    sourceWidth: 200,
    sourceHeight: 300,
  );
  @override
  Future<ProcessedImage> process(
    PreparedImage image,
    Quad quad, {
    bool enhance = true,
    bool filterDisplay = false,
    bool orient = false,
    int? turns,
  }) async => ProcessedImage(
    bytes: bytes,
    width: 200,
    height: 300,
    quality: const ImageQuality(
      sharpness: 100,
      brightness: 128,
      isBlurry: false,
      isDark: false,
      isOverexposed: false,
    ),
  );
  @override
  Future<Uint8List> filterDocument(Uint8List bytes) async =>
      filter?.future ?? bytes;
  @override
  Future<Uint8List> cropRegion(Uint8List bytes, Rect region) async {
    crops++;
    return crop?.future ?? bytes;
  }
}

class Images extends ProblemImageStore {
  Images() : super(() => throw UnimplementedError());
  int saved = 0;
  @override
  Future<String> save(Uint8List bytes) async => 'crop-${++saved}.jpg';
}

class Sessions implements TutorSessionRepository {
  final sessions = <String, TutorSession>{};
  final scratches = <String, List<InkStroke>>{};
  Completer<void>? createGate;
  Completer<void>? loadGate;
  int creates = 0;
  @override
  Future<TutorSession> create(Problem problem) async {
    final id = 's${++creates}';
    await createGate?.future;
    return sessions[id] = TutorSession(
      id: id,
      problem: problem,
      startedAt: DateTime(2026),
    );
  }

  @override
  Future<TutorSession?> get(String id) async {
    await loadGate?.future;
    return sessions[id];
  }

  @override
  Future<void> save(TutorSession session) async {
    sessions[session.id] = session;
  }

  @override
  Stream<List<TutorSession>> watchRecent({int limit = 30}) =>
      const Stream.empty();
  @override
  Future<List<TutorSession>> startedSince(DateTime since) async =>
      sessions.values.toList();
  @override
  Future<List<InkStroke>> loadScratch(String sessionId) async =>
      scratches[sessionId] ?? [];
  @override
  Future<void> saveScratch(String sessionId, List<InkStroke> strokes) async {
    scratches[sessionId] = strokes;
  }
}

class Tutor implements TutorRepository {
  @override
  Stream<TutorEvent> explainProblem({
    required String sessionId,
    required Problem problem,
    required TutorContext context,
  }) => sendInput(
    sessionId: sessionId,
    input: const StudentInput.command(command: TutorCommand.showExplanation),
  );

  final starts = <({String id, Problem problem})>[];
  final prepared = <Problem>[];
  final cancelled = <String>[];
  final streams = <String, StreamController<TutorEvent>>{};
  @override
  Stream<TutorEvent> startSession({
    required String sessionId,
    required Problem problem,
    required TutorContext context,
  }) {
    starts.add((id: sessionId, problem: problem));
    return (streams[sessionId] = StreamController<TutorEvent>()).stream;
  }

  @override
  Stream<TutorEvent> sendInput({
    required String sessionId,
    required StudentInput input,
    String? eventId,
  }) => const Stream.empty();
  @override
  Future<void> restore({
    required String sessionId,
    required Problem problem,
    required TutorContext context,
    required List<StudentInput> history,
    List<TutorConversationMessage> conversation = const [],
  }) async {}
  @override
  Future<void> cancel(String sessionId) async {
    cancelled.add(sessionId);
  }

  @override
  Future<void> prepare({
    required Problem problem,
    required Grade grade,
    TutorContext? context,
  }) async {
    prepared.add(problem);
  }

  void reply(String id) => streams[id]!
    ..add(const TutorEvent.turnStarted(turnId: 't'))
    ..add(
      const TutorEvent.blockCompleted(
        turnId: 't',
        block: TutorBlock.text(id: 'b', markdown: '先读题。'),
      ),
    );
  void ask(String id) => streams[id]!
    ..add(const TutorEvent.turnStarted(turnId: 't'))
    ..add(
      const TutorEvent.blockCompleted(
        turnId: 't',
        block: TutorBlock.text(id: 'b', markdown: '先读题。'),
      ),
    )
    ..add(
      const TutorEvent.turnCompleted(
        turnId: 't',
        phase: TutorPhase.understand,
        awaiting: AwaitingInput(
          kind: AwaitingKind.choice,
          choices: [
            InputChoice(key: 'a', text: '标价'),
            InputChoice(key: 'b', text: '进价'),
          ],
        ),
        hint: HintState(),
      ),
    );
  void finish(String id) => streams[id]!
    ..add(const TutorEvent.turnStarted(turnId: 't'))
    ..add(
      const TutorEvent.turnCompleted(
        turnId: 't',
        phase: TutorPhase.completed,
        awaiting: AwaitingInput(),
        hint: HintState(),
        outcome: SessionOutcome(
          solved: true,
          hintsUsed: 0,
          maxHintLevel: 0,
          wrongAttempts: 0,
        ),
      ),
    );
}

void main() {
  late Recognition repo;
  late Pipeline pipeline;
  late Tutor tutor;
  late Sessions sessions;
  late Images images;
  setUp(() {
    repo = Recognition();
    pipeline = Pipeline();
    tutor = Tutor();
    sessions = Sessions();
    images = Images();
  });
  final tabs = find.byType(AppQuestionTabs);
  Finder tab(String text) =>
      find.descendant(of: tabs, matching: find.text(text));
  Finder frame(String text) => find.descendant(
    of: find.byType(PageRegionsView),
    matching: find.text(text),
  );
  Future<void> pump(WidgetTester tester, [int n = 12]) async {
    for (var i = 0; i < n; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<AppHarness> open(
    WidgetTester tester, {
    Size size = const Size(1180, 820),
    bool large = false,
    CaptureSource source = CaptureSource.camera,
    bool nullGrade = false,
  }) async {
    final h = AppHarness(tester);
    await h.start(
      size: size,
      overrides: [
        if (nullGrade) captureFlowProvider.overrideWith(NullGradeFlow.new),
        recognitionRepositoryProvider.overrideWithValue(repo),
        imagePipelineProvider.overrideWithValue(pipeline),
        problemImageStoreProvider.overrideWithValue(images),
        tutorRepositoryProvider.overrideWithValue(tutor),
        tutorSessionRepositoryProvider.overrideWithValue(sessions),
        tutorContextProvider.overrideWithValue((_) async => tutorContext),
      ],
    );
    if (large) {
      await tester.runAsync(
        () => h.container
            .read(preferencesProvider.notifier)
            .update((p) => p.copyWith(textScale: TextScaleOption.extraLarge)),
      );
    }
    h.go(AppRoutes.capture);
    await h.settle(4);
    await h.container
        .read(captureFlowProvider.notifier)
        .begin(pipeline.bytes, source);
    unawaited(h.container.read(appRouterProvider).push(AppRoutes.solve));
    await pump(tester);
    return h;
  }

  Future<void> first(WidgetTester tester) async {
    repo.page();
    repo.problem();
    await pump(tester);
  }

  Future<void> confirm(WidgetTester tester, {bool cancel = false}) async {
    await tester.tap(find.text('重试整页').first);
    await pump(tester);
    expect(find.text('重试会重新识别整页，当前讲题和草稿会保留在记录里。'), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(AppDialog),
        matching: find.widgetWithText(AppButton, cancel ? '取消' : '重试整页'),
      ),
    );
    await pump(tester);
  }

  testWidgets('首题前只有识别等待；首题开讲一次，追加保留选中/会话，不预开后题，done 去掉读取说明', (tester) async {
    final h = await open(tester);
    expect(find.text('正在识别整页，会把每道题分开…'), findsOneWidget);
    expect(tabs, findsNothing);
    expect(find.byType(AppFab), findsNothing);
    expect(find.textContaining('已读出'), findsNothing);
    await first(tester);
    expect(tab('第 1 题'), findsOneWidget);
    expect(find.text(reading(1)), findsOneWidget);
    expect(
      find.ancestor(
        of: find.text(reading(1)),
        matching: find.byWidgetPredicate(
          (w) => w is Semantics && w.properties.liveRegion == true,
        ),
      ),
      findsWidgets,
    );
    expect(sessions.sessions, hasLength(1));
    expect(tutor.starts, hasLength(1));
    final id = tutor.starts.single.id;
    expect(find.byType(RecognitionCard), findsOneWidget);
    expect(frame('1'), findsNothing);
    repo.problem();
    repo.problem();
    await pump(tester);
    expect(tester.widget<AppQuestionTabs>(tabs).tabs, hasLength(3));
    expect(tester.widget<AppQuestionTabs>(tabs).selected, 0);
    expect(sessions.sessions, hasLength(1));
    expect(tutor.starts.single.id, id);
    expect(find.text(reading(3)), findsOneWidget);
    expect(tutor.prepared, isEmpty);
    repo.regions();
    repo.done();
    await pump(tester);
    expect(find.textContaining('还在读后面的题'), findsNothing);
    expect(find.text('按单题重新框'), findsOneWidget);
    await h.finish();
  });
  testWidgets('regions 等待底图/滤镜；图框一起出现，可点框选题；补裁进入原会话不重开讲', (tester) async {
    final h = await open(tester);
    repo.page(remote: true);
    repo.problem();
    repo.problem();
    await pump(tester);
    final id = tutor.starts.single.id;
    repo.regions();
    await pump(tester);
    expect(frame('1'), findsNothing);
    pipeline.filter = Completer<Uint8List>();
    repo.events.add(
      RecognitionPageImage(
        recognitionId: 'r',
        pageRevision: 1,
        page: RecognizedPage(bytes: pipeline.bytes, width: 200, height: 300),
      ),
    );
    await pump(tester);
    expect(frame('1'), findsNothing);
    pipeline.filter!.complete(pipeline.bytes);
    await pump(tester);
    expect(frame('1'), findsOneWidget);
    expect(
      h.container.read(tutorControllerProvider(id)).session!.problem.imagePath,
      'crop-1.jpg',
    );
    expect(sessions.sessions[id]!.problem.imagePath, 'crop-1.jpg');
    expect(tutor.starts, hasLength(1));
    await tester.tap(frame('2'));
    await pump(tester);
    expect(tab('第 2 题'), findsOneWidget);
    expect(tutor.starts, hasLength(2));
    await h.finish();
  });
  testWidgets('底图失败期间题号选题和开讲仍可用，重试成功图框恢复', (tester) async {
    final h = await open(tester);
    repo.page(remote: true);
    repo.problem();
    repo.problem();
    repo.regions();
    repo.events.add(
      const RecognitionPageImageFailed(recognitionId: 'r', pageRevision: 1),
    );
    await pump(tester);
    expect(find.text(pageUnavailable), findsOneWidget);
    await tester.tap(tab('2'));
    await pump(tester);
    expect(tab('第 2 题'), findsOneWidget);
    expect(tutor.starts, hasLength(2));
    expect(frame('2'), findsNothing);
    repo.image = Completer<RecognizedPage?>();
    await tester.tap(find.text('重试'));
    await pump(tester);
    expect(repo.downloads, 1);
    repo.image!.complete(
      RecognizedPage(bytes: pipeline.bytes, width: 200, height: 300),
    );
    await pump(tester);
    expect(find.text(pageUnavailable), findsNothing);
    expect(frame('2'), findsOneWidget);
    expect(tutor.starts, hasLength(2));
    await h.finish();
  });
  for (final phase in ['creating', 'loading']) {
    testWidgets('补裁路径在会话 $phase 期间到达也不漏图', (tester) async {
      final gate = Completer<void>();
      if (phase == 'creating') {
        sessions.createGate = gate;
      } else {
        sessions.loadGate = gate;
      }
      final h = await open(tester);
      await first(tester);
      expect(find.text(invitation), findsOneWidget);
      if (phase == 'creating') expect(find.text('打开草稿纸'), findsNothing);
      repo.regions();
      await pump(tester);
      gate.complete();
      await pump(tester);
      final id = tutor.starts.single.id;
      expect(
        h.container
            .read(tutorControllerProvider(id))
            .session!
            .problem
            .imagePath,
        'crop-1.jpg',
      );
      expect(tutor.starts, hasLength(1));
      await h.finish();
    });
  }
  testWidgets('关闭保存题图，不补裁或附加图', (tester) async {
    final h = await open(tester);
    await tester.runAsync(
      () => h.container
          .read(preferencesProvider.notifier)
          .update((p) => p.copyWith(saveProblemImages: false)),
    );
    await first(tester);
    repo.regions();
    await pump(tester);
    expect(pipeline.crops, 0);
    expect(sessions.sessions.values.single.problem.imagePath, isNull);
    await h.finish();
  });
  for (final ending in ['error', 'EOF', 'badDone']) {
    testWidgets('$ending 中断保留两题和对话；取消不重试；确认先停全部会话，成功换 epoch/草稿/绑定且不 abandon', (
      tester,
    ) async {
      final h = await open(tester);
      await first(tester);
      repo.problem();
      await pump(tester);
      await tester.tap(tab('2'));
      await pump(tester);
      final oldIds = tutor.starts.map((e) => e.id).toList();
      tutor.streams[oldIds.first]!.add(
        const TutorEvent.turnStarted(turnId: 't'),
      );
      await pump(tester);
      final oldScratch = tester
          .widget<ScratchpadLayer>(find.byType(ScratchpadLayer))
          .controller;
      final oldKey = tester.widget<AppQuestionTabs>(tabs).key;
      if (ending == 'error') {
        repo.error();
      } else if (ending == 'EOF') {
        unawaited(repo.events.close());
      } else {
        repo.done();
      }
      await pump(tester);
      expect(find.text(interrupted(2)), findsOneWidget);
      expect(tab('第 2 题'), findsOneWidget);
      expect(find.text('按单题重新框'), findsNothing);
      await confirm(tester, cancel: true);
      expect(repo.retries, 0);
      expect(tutor.cancelled, isEmpty);
      repo.legacy = Completer<RecognitionResult>();
      repo.beforeRetry.add(() {
        expect(tutor.cancelled, containsAll(oldIds));
      });
      await confirm(tester);
      expect(repo.retries, 1);
      expect(find.text('正在重新识别整页…'), findsOneWidget);
      expect(find.text('重试整页'), findsNothing);
      expect(sessions.sessions, hasLength(2));
      repo.legacy!.complete(repo.replacement());
      await pump(tester);
      expect(tester.widget<AppQuestionTabs>(tabs).key, isNot(oldKey));
      expect(tester.widget<AppQuestionTabs>(tabs).selected, 0);
      expect(tutor.starts, hasLength(3));
      expect(tutor.starts.last.problem.id, 'new');
      expect(
        tester.widget<ScratchpadLayer>(find.byType(ScratchpadLayer)).controller,
        isNot(same(oldScratch)),
      );
      expect(
        tester.widget<ScratchpadLayer>(find.byType(ScratchpadLayer)).open,
        isFalse,
      );
      for (final id in oldIds) {
        expect(sessions.sessions[id]!.abandoned, isFalse);
      }
      await h.finish();
    });
  }
  testWidgets('重试失败保留旧题/页/会话/草稿，显示新错误并可再次重试', (tester) async {
    final h = await open(tester);
    await first(tester);
    final old = h.container.read(captureFlowProvider);
    final scratch = tester
        .widget<ScratchpadLayer>(find.byType(ScratchpadLayer))
        .controller;
    repo.error();
    await pump(tester);
    repo.legacy = Completer<RecognitionResult>();
    await confirm(tester);
    repo.legacy!.completeError(const NetworkException('retry failed'));
    await pump(tester);
    expect(
      h.container.read(captureFlowProvider).recognized,
      same(old.recognized),
    );
    expect(
      h.container.read(captureFlowProvider).displayPageBytes,
      same(old.displayPageBytes),
    );
    expect(tutor.starts, hasLength(1));
    expect(
      tester.widget<ScratchpadLayer>(find.byType(ScratchpadLayer)).controller,
      same(scratch),
    );
    expect(find.text('重试整页'), findsOneWidget);
    final banner = tester.widget<AppCallout>(find.byType(AppCallout));
    expect(banner.message, '网络好像断了，检查一下网络再试试');
    await h.finish();
  });
  testWidgets('邀请在对话末项，入口礼貌语义/尺寸；打开后隐藏，首段到达保留纸，旋转保留开合，切题收起且全程安静', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final h = await open(tester);
    await first(tester);
    expect(
      find.descendant(
        of: find.byType(DialogueView),
        matching: find.text(invitation),
      ),
      findsOneWidget,
    );
    expect(
      tester.widget<ScratchpadLayer>(find.byType(ScratchpadLayer)).open,
      isFalse,
    );
    final entry = find.widgetWithText(AppButton, '打开草稿纸');
    await tester.ensureVisible(entry);
    await pump(tester);
    expect(find.bySemanticsLabel('打开当前题的草稿纸'), findsOneWidget);
    expect(
      tester.getSemantics(find.bySemanticsLabel('打开当前题的草稿纸')),
      matchesSemantics(label: '打开当前题的草稿纸', isButton: true, hasTapAction: true),
    );
    expect(tester.getSize(entry).height, greaterThanOrEqualTo(48));
    await tester.tap(entry);
    await pump(tester);
    expect(find.text(invitation), findsNothing);
    expect(find.text('打开草稿纸'), findsNothing);
    final scratch = tester
        .widget<ScratchpadLayer>(find.byType(ScratchpadLayer))
        .controller;
    tutor.reply(tutor.starts.single.id);
    await pump(tester);
    expect(
      tester.widget<ScratchpadLayer>(find.byType(ScratchpadLayer)).open,
      isTrue,
    );
    tester.view.physicalSize = const Size(420, 900);
    await pump(tester);
    expect(
      tester.widget<ScratchpadLayer>(find.byType(ScratchpadLayer)).open,
      isTrue,
    );
    expect(
      tester.widget<ScratchpadLayer>(find.byType(ScratchpadLayer)).controller,
      same(scratch),
    );
    tester.view.physicalSize = const Size(1180, 820);
    await pump(tester);
    await tester.tap(find.text('收起'));
    await pump(tester);
    expect(find.text(invitation), findsNothing);
    repo.problem();
    await pump(tester);
    await tester.tap(tab('2'));
    await pump(tester);
    expect(find.text(invitation), findsOneWidget);
    await tester.tap(find.text('打开草稿纸'));
    await pump(tester);
    await tester.tap(tab('1'));
    await pump(tester);
    expect(
      tester.widget<ScratchpadLayer>(find.byType(ScratchpadLayer)).open,
      isFalse,
    );
    repo.regions();
    repo.done();
    await pump(tester);
    expect(h.feedback.player.played, isEmpty);
    expect(h.feedback.haptics.performed, isEmpty);
    semantics.dispose();
    await h.finish();
  });
  for (final end in ['error', 'stop', 'abandon', 'complete']) {
    testWidgets('邀请在 $end 后消失', (tester) async {
      final h = await open(tester);
      await first(tester);
      final id = tutor.starts.single.id;
      if (end == 'error') {
        tutor.streams[id]!.addError(const NetworkException('offline'));
      } else if (end == 'complete') {
        tutor.finish(id);
      } else {
        tutor.streams[id]!.add(const TutorEvent.turnStarted(turnId: 't'));
        await pump(tester);
        if (end == 'stop') {
          h.container.read(tutorControllerProvider(id).notifier).stop();
        } else {
          await h.container
              .read(tutorControllerProvider(id).notifier)
              .abandon();
        }
      }
      await pump(tester);
      expect(find.text(invitation), findsNothing);
      await h.finish();
    });
  }
  testWidgets('首段到前不预热，下一题晚到补一次，第3题只等第2题首段', (tester) async {
    final h = await open(tester);
    await first(tester);
    expect(tutor.prepared, isEmpty);
    tutor.reply(tutor.starts.single.id);
    await pump(tester);
    expect(tutor.prepared, isEmpty);
    repo.problem();
    await pump(tester);
    expect(tutor.prepared, hasLength(1));
    expect(tutor.prepared.single.stem, '题目 1');
    repo.problem();
    await pump(tester);
    expect(tutor.prepared, hasLength(1));
    await tester.tap(tab('2'));
    await pump(tester);
    expect(tutor.prepared, hasLength(1));
    tutor.reply(tutor.starts.last.id);
    await pump(tester);
    expect(tutor.prepared.map((p) => p.stem), ['题目 1', '题目 2']);
    await h.finish();
  });
  testWidgets('冻结年级为空不预热', (tester) async {
    final h = await open(tester, nullGrade: true);
    await first(tester);
    repo.problem();
    await pump(tester);
    expect(h.container.read(captureFlowProvider).grade, isNull);
    tutor.reply(tutor.starts.single.id);
    await pump(tester);
    repo.problem();
    await pump(tester);
    expect(tutor.prepared, isEmpty);
    await h.finish();
  });
  testWidgets('整页替换清空已存/预热/首段记录及未存笔迹，旧创建回调不能绑定新题', (tester) async {
    final h = await open(tester);
    await first(tester);
    repo.problem();
    await pump(tester);
    tutor.reply(tutor.starts.single.id);
    await pump(tester);
    expect(tutor.prepared, hasLength(1));
    await tester.tap(find.text('存入错题本'));
    await h.settle(6);
    expect(find.widgetWithText(AppButton, '已存入错题本'), findsOneWidget);
    final firstId = tutor.starts.single.id;
    final scratch = tester
        .widget<ScratchpadLayer>(find.byType(ScratchpadLayer))
        .controller!;
    // 不推进 800 ms 自动保存，整页成功后由 dispose 补存。
    sessions.createGate = Completer<void>();
    await tester.tap(tab('2'));
    await pump(tester);
    repo.error();
    await pump(tester);
    repo.legacy = Completer<RecognitionResult>();
    await confirm(tester);
    scratch.commitStroke('unsaved', const [InkPoint(1, 2, 0.5)]);
    repo.legacy!.complete(
      const RecognitionResult(
        problems: [
          RecognizedProblem(
            Problem(id: 'new1', stem: '新第一题'),
            label: '新1',
          ),
          RecognizedProblem(
            Problem(id: 'new2', stem: '新第二题'),
            label: '新2',
          ),
        ],
      ),
    );
    await pump(tester);
    expect(sessions.scratches[firstId]!.single.id, 'unsaved');
    sessions.createGate!.complete();
    await pump(tester);
    expect(tutor.starts, hasLength(2));
    expect(tutor.starts.last.problem.id, 'new1');
    expect(tester.widget<AppQuestionTabs>(tabs).selected, 0);
    expect(find.widgetWithText(AppButton, '已存入错题本'), findsNothing);
    expect(tutor.prepared, hasLength(1), reason: '旧首段记录已清，不能立即预热新第2题');
    tutor.reply(tutor.starts.last.id);
    await pump(tester);
    expect(tutor.prepared.map((p) => p.stem), ['题目 1', '新第二题']);
    await h.finish();
  });
  testWidgets('下一题已到：首段来时恰好预热一次', (tester) async {
    final h = await open(tester);
    await first(tester);
    repo.problem();
    await pump(tester);
    expect(tutor.prepared, isEmpty);
    tutor.reply(tutor.starts.single.id);
    await pump(tester);
    expect(tutor.prepared, hasLength(1));
    repo.problem();
    await pump(tester);
    expect(tutor.prepared, hasLength(1));
    await h.finish();
  });
  testWidgets('完成卡：读取中不再拍，新题到可下一题；done 后都讲完才再拍', (tester) async {
    final h = await open(tester);
    await first(tester);
    tutor.finish(tutor.starts.single.id);
    await pump(tester);
    final card = find.byType(SessionCompleteCard);
    expect(find.text('再拍一道'), findsNothing);
    expect(
      find.descendant(of: card, matching: find.text(reading(1))),
      findsOneWidget,
    );
    repo.problem();
    await pump(tester);
    expect(find.text('下一题'), findsOneWidget);
    await tester.tap(find.text('下一题'));
    await pump(tester);
    expect(tutor.starts, hasLength(2));
    tutor.finish(tutor.starts.last.id);
    await pump(tester);
    expect(find.text('再拍一道'), findsNothing);
    repo.regions();
    repo.done();
    await pump(tester);
    expect(find.text('再拍一道'), findsOneWidget);
    await h.finish();
  });
  for (final action in ['返回', '重拍']) {
    testWidgets('读取中 $action 取消订阅，后到事件不更新页面', (tester) async {
      final h = await open(tester);
      await first(tester);
      if (action == '返回') {
        await tester.tap(find.byIcon(AppIcons.arrowBack));
      } else {
        await tester.tap(find.text('重拍'));
      }
      await pump(tester);
      expect(repo.cancelled, 1);
      repo.problem();
      await pump(tester);
      expect(find.byType(RecognitionCard), findsNothing);
      expect(tester.takeException(), isNull);
      await h.finish();
    });
  }
  testWidgets('旧手写路径没有流提示，等待首段仍有邀请', (tester) async {
    final h = await open(tester, source: CaptureSource.handwriting);
    expect(h.container.read(captureFlowProvider).streamStatus, isNull);
    expect(find.textContaining('已读出'), findsNothing);
    expect(find.text('重试整页'), findsNothing);
    expect(find.text(invitation), findsOneWidget);
    await h.finish();
  });
  testWidgets('整页替换后，旧的首段记录不让新的后几题提前预热', (tester) async {
    final h = await open(tester);
    await first(tester);
    repo.problem();
    await pump(tester);
    tutor.reply(tutor.starts.single.id);
    await pump(tester);
    await tester.tap(tab('2'));
    await pump(tester);
    tutor.reply(tutor.starts.last.id);
    await pump(tester);
    expect(tutor.prepared.map((p) => p.stem), ['题目 1']);

    repo.error();
    await pump(tester);
    repo.legacy = Completer<RecognitionResult>();
    await confirm(tester);
    repo.legacy!.complete(
      const RecognitionResult(
        problems: [
          RecognizedProblem(
            Problem(id: 'n1', stem: '新一'),
            label: '新1',
          ),
          RecognizedProblem(
            Problem(id: 'n2', stem: '新二'),
            label: '新2',
          ),
          RecognizedProblem(
            Problem(id: 'n3', stem: '新三'),
            label: '新3',
          ),
        ],
      ),
    );
    await pump(tester);
    expect(tutor.starts.last.problem.id, 'n1');
    tutor.reply(tutor.starts.last.id);
    await pump(tester);
    expect(tutor.prepared.map((p) => p.stem), [
      '题目 1',
      '新二',
    ], reason: '新第 1 题的首段到了只备新第 2 题；新第 3 题要等新第 2 题的首段');
    await h.finish();
  });
  testWidgets('首题的会话还在创建时整页重试成功：新首题照样开讲，旧的创建完成后不绑定', (tester) async {
    final h = await open(tester);
    sessions.createGate = Completer<void>();
    await first(tester);
    expect(sessions.creates, 1);
    expect(tutor.starts, isEmpty);
    repo.error();
    await pump(tester);
    repo.legacy = Completer<RecognitionResult>();
    await confirm(tester);
    repo.legacy!.complete(
      const RecognitionResult(
        problems: [
          RecognizedProblem(
            Problem(id: 'n1', stem: '新一'),
            label: '新1',
          ),
        ],
      ),
    );
    await pump(tester);
    expect(sessions.creates, 2, reason: '新首题不等旧的创建');
    sessions.createGate!.complete();
    await pump(tester);
    expect(tutor.starts, hasLength(1));
    expect(tutor.starts.single.problem.id, 'n1');
    await h.finish();
  });
  testWidgets('整页替换的那一刻，重试等待期间才开的旧会话来了首段：不算新页的首段', (tester) async {
    final h = await open(tester);
    await first(tester);
    repo.problem();
    await pump(tester);
    repo.error();
    await pump(tester);
    repo.legacy = Completer<RecognitionResult>();
    await confirm(tester);
    // 停会话是在确认的时候；等待期间点第 2 题新开的会话没有被停
    await tester.tap(tab('2'));
    await pump(tester);
    expect(tutor.starts, hasLength(2));
    final stale = tutor.starts.last.id;
    // 新页一换上（页面还没重建），旧会话的首段到了
    h.container.listen(captureFlowProvider, (previous, next) {
      if (previous != null && next.resultEpoch > previous.resultEpoch) {
        tutor.reply(stale);
      }
    });
    repo.legacy!.complete(
      const RecognitionResult(
        problems: [
          RecognizedProblem(
            Problem(id: 'n1', stem: '新一'),
            label: '新1',
          ),
          RecognizedProblem(
            Problem(id: 'n2', stem: '新二'),
            label: '新2',
          ),
          RecognizedProblem(
            Problem(id: 'n3', stem: '新三'),
            label: '新3',
          ),
        ],
      ),
    );
    await pump(tester);
    expect(tutor.starts.last.problem.id, 'n1');
    expect(tutor.prepared, isEmpty, reason: '旧会话的首段不能让新页的第 3 题提前预热');
    await h.finish();
  });
  testWidgets('旧页的取图还没回来时整页重试成功：回来以后不再为旧题建会话', (tester) async {
    final h = await open(tester);
    repo.page();
    repo.problem();
    repo.problem();
    repo.regions();
    await pump(tester);
    // 第 1 题的补裁已经做完；点第 2 题时的裁图卡住
    pipeline.crop = Completer<Uint8List>();
    await tester.tap(tab('2'));
    await pump(tester);
    expect(sessions.creates, 1);
    repo.error();
    await pump(tester);
    repo.legacy = Completer<RecognitionResult>();
    await confirm(tester);
    repo.legacy!.complete(
      const RecognitionResult(
        problems: [
          RecognizedProblem(
            Problem(id: 'n1', stem: '新一'),
            label: '新1',
          ),
          RecognizedProblem(
            Problem(id: 'n2', stem: '新二'),
            label: '新2',
          ),
        ],
      ),
    );
    await pump(tester);
    expect(sessions.creates, 2);
    pipeline.crop!.complete(pipeline.bytes);
    await pump(tester);
    expect(sessions.creates, 2, reason: '旧页第 2 题的会话不该再建');
    expect(tutor.starts.map((s) => s.problem.id), ['same-bank-id', 'n1']);
    await h.finish();
  });
  testWidgets('邀请在还没开始任何一轮就被放弃的会话上也消失', (tester) async {
    final h = await open(tester);
    await first(tester);
    expect(find.text(invitation), findsOneWidget);
    await h.container
        .read(tutorControllerProvider(tutor.starts.single.id).notifier)
        .abandon();
    await pump(tester);
    expect(find.text(invitation), findsNothing);
    await h.finish();
  });
  testWidgets('草稿纸开着时作答选项先不弹出，收纸后再出现', (tester) async {
    final h = await open(tester);
    await first(tester);
    await tester.tap(find.text('打开草稿纸'));
    await pump(tester);
    expect(
      tester.widget<ScratchpadLayer>(find.byType(ScratchpadLayer)).open,
      isTrue,
    );
    tutor.ask(tutor.starts.single.id);
    await pump(tester);
    expect(find.byType(AppTutorResponseDock), findsNothing);
    expect(
      tester.widget<ScratchpadLayer>(find.byType(ScratchpadLayer)).open,
      isTrue,
      reason: '选项到了也不收纸',
    );
    await tester.tap(find.text('收起'));
    await pump(tester);
    expect(find.byType(AppTutorResponseDock), findsOneWidget);
    await h.finish();
  });
  testWidgets('按单题重新框：读取中不出现，读完才有', (tester) async {
    final h = await open(tester);
    await first(tester);
    expect(find.text('按单题重新框'), findsNothing);
    repo.regions();
    repo.done();
    await pump(tester);
    expect(find.text('按单题重新框'), findsOneWidget);
    await h.finish();
  });
  for (final size in [
    const Size(1180, 820),
    const Size(800, 1100),
    const Size(420, 900),
  ]) {
    for (final large in [false, true]) {
      testWidgets(
        '窗口 $size 字号 ${large ? 130 : 100}%：读取/邀请/图失败/中断完成卡无溢出，操作48dp',
        (tester) async {
          final h = await open(tester, size: size, large: large);
          repo.page(remote: true);
          repo.problem();
          await pump(tester);
          expect(find.text(reading(1)), findsOneWidget);
          await tester.scrollUntilVisible(
            find.text(invitation),
            100,
            scrollable: find.descendant(
              of: find.byType(DialogueView),
              matching: find.byType(Scrollable),
            ),
          );
          expect(find.text(invitation), findsOneWidget);
          expect(tester.takeException(), isNull);
          final entry = find.widgetWithText(AppButton, '打开草稿纸');
          await tester.ensureVisible(entry);
          await pump(tester);
          expect(tester.getSize(entry).height, greaterThanOrEqualTo(48));
          expect(
            tester.getRect(entry).bottom,
            lessThanOrEqualTo(
              tester.getRect(find.byType(ScratchpadLayer)).bottom -
                  AppSizes.fabClearance,
            ),
          );
          repo.events.add(
            const RecognitionPageImageFailed(
              recognitionId: 'r',
              pageRevision: 1,
            ),
          );
          await pump(tester);
          expect(find.text(pageUnavailable), findsOneWidget);
          expect(tester.takeException(), isNull);
          repo.image = Completer<RecognizedPage?>();
          await tester.tap(find.text('重试'));
          await pump(tester);
          expect(repo.downloads, 1);
          repo.image!.complete(
            RecognizedPage(bytes: pipeline.bytes, width: 200, height: 300),
          );
          await pump(tester);
          expect(find.text(pageUnavailable), findsNothing);
          tutor.finish(tutor.starts.single.id);
          repo.error();
          await pump(tester);
          expect(find.text('再拍一道'), findsNothing);
          final card = find.byType(SessionCompleteCard);
          expect(
            find.descendant(of: card, matching: find.text(interrupted(1))),
            findsOneWidget,
          );
          expect(
            find.descendant(of: card, matching: find.text('重试整页')),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);
          for (final button in tester.widgetList<AppButton>(
            find.byType(AppButton),
          )) {
            final target = find.byWidget(button);
            expect(tester.getSize(target).height, greaterThanOrEqualTo(48));
          }
          await h.finish();
        },
      );
    }
  }
}
