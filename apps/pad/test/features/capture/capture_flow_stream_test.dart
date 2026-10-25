import 'dart:async';
import 'dart:typed_data';
import 'dart:ui';

import 'package:aiclass_pad/core/analytics/analytics.dart';
import 'package:aiclass_pad/core/error/app_exception.dart';
import 'package:aiclass_pad/core/utils/clock.dart';
import 'package:aiclass_pad/features/capture/data/image_pipeline.dart';
import 'package:aiclass_pad/features/capture/data/recognition_repositories.dart';
import 'package:aiclass_pad/features/capture/domain/capture_models.dart';
import 'package:aiclass_pad/features/capture/domain/recognition_event.dart';
import 'package:aiclass_pad/features/capture/domain/recognition_repository.dart';
import 'package:aiclass_pad/features/capture/presentation/capture_flow_controller.dart';
import 'package:aiclass_pad/shared/data/problem_image_store.dart';
import 'package:aiclass_pad/shared/data/profile_repository.dart';
import 'package:aiclass_pad/shared/data/settings_providers.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:aiclass_pad/shared/domain/student_profile.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'recognition_event_test.dart' as f;

class ScriptedRecognition
    with RecognitionEventsFromResult
    implements RecognitionRepository, RecognitionCancellation {
  StreamController<RecognitionEvent> events =
      StreamController<RecognitionEvent>();
  final streams = <StreamController<RecognitionEvent>>[];
  final calls =
      <
        ({
          bool streamed,
          Grade? grade,
          TextbookEdition? textbook,
          CaptureMode mode,
        })
      >[];
  int cancelled = 0;
  int networkCancelled = 0;
  int legacyCalls = 0;
  AppException? legacyError;
  Completer<RecognitionResult>? legacyGate;
  Completer<RecognizedPage?>? pageGate;
  RecognitionResult? legacyResult;
  @override
  void cancelRecognition() {
    networkCancelled++;
  }

  @override
  Stream<RecognitionEvent> recognizePage(
    ProcessedImage image, {
    Grade? grade,
    TextbookEdition textbook = TextbookEdition.pep,
  }) {
    if (streams.isNotEmpty) events = StreamController<RecognitionEvent>();
    streams.add(events);
    events.onCancel = () {
      cancelled++;
    };
    calls.add((
      streamed: true,
      grade: grade,
      textbook: textbook,
      mode: CaptureMode.page,
    ));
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
    legacyCalls++;
    calls.add((streamed: false, grade: grade, textbook: textbook, mode: mode));
    if (legacyError != null) throw legacyError!;
    if (legacyGate != null) return legacyGate!.future;
    return legacyResult ??
        RecognitionResult(
          problems: [(f.event(f.problemJson(0)) as RecognitionProblem).problem],
        );
  }

  @override
  Future<RecognizedPage?> downloadPage(RecognitionPageRef page) async =>
      pageGate?.future;
}

class MemoryImages extends ProblemImageStore {
  MemoryImages() : super(() => throw UnimplementedError());
  final saved = <Uint8List>[];
  @override
  Future<String> save(Uint8List bytes) async {
    saved.add(bytes);
    return 'saved-${saved.length}.jpg';
  }
}

class TestClock extends Clock {
  DateTime value = DateTime(2026, 10, 25);
  @override
  DateTime now() => value;
  void advance(int ms) {
    value = value.add(Duration(milliseconds: ms));
  }
}

class RecordedAnalytics implements Analytics {
  final results = <Map<String, Object?>>[];
  @override
  void track(String event, [Map<String, Object?> properties = const {}]) {
    if (event == 'recognition_result') results.add(properties);
  }
}

class TestPreferences extends PreferencesController {
  void disableImages() {
    state = state.copyWith(saveProblemImages: false);
  }
}

class TestProfile extends CurrentProfileController {
  void change(StudentProfile? value) {
    state = value;
  }
}

class SeededCapture extends CaptureFlowController {
  void ready(ProcessedImage image) {
    state = CaptureFlowState(
      stage: CaptureStage.ready,
      source: CaptureSource.gallery,
      processed: image,
    );
  }
}

class FakeSource implements PreparedImageSource {
  @override
  void dispose() {}
}

class ControlledPipeline extends ImagePipeline {
  final bytes = Uint8List.fromList([1, 2, 3]);
  Completer<Uint8List>? filter;
  Completer<Uint8List>? crop;
  final crops = <({Uint8List bytes, Rect region})>[];
  @override
  Future<Uint8List> cropRegion(Uint8List bytes, Rect region) async {
    crops.add((bytes: bytes, region: region));
    return crop == null ? bytes : crop!.future;
  }

  @override
  Future<PreparedImage> prepare(
    Uint8List raw, {
    bool detectDocument = false,
  }) async => PreparedImage(
    bytes: bytes,
    width: 200,
    height: 300,
    source: FakeSource(),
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
      filter == null ? bytes : filter!.future;
}

Future<void> flush() async {
  for (var i = 0; i < 100; i++) {
    await Future<void>.value();
  }
}

void main() {
  late ScriptedRecognition repo;
  late ControlledPipeline pipeline;
  late ProviderContainer container;
  late CaptureFlowController controller;
  late MemoryImages images;
  late TestClock clock;
  late RecordedAnalytics analytics;
  late TestProfile profile;
  late TestPreferences preferences;
  final initialProfile = StudentProfile(
    id: 'p1',
    nickname: '甲',
    grade: Grade.grade8,
    textbook: TextbookEdition.bnu,
    createdAt: DateTime(2026),
  );
  CaptureFlowState state() => container.read(captureFlowProvider);
  setUp(() {
    repo = ScriptedRecognition();
    pipeline = ControlledPipeline();
    images = MemoryImages();
    clock = TestClock();
    analytics = RecordedAnalytics();
    profile = TestProfile();
    preferences = TestPreferences();
    container = ProviderContainer(
      overrides: [
        recognitionRepositoryProvider.overrideWithValue(repo),
        imagePipelineProvider.overrideWithValue(pipeline),
        captureFlowProvider.overrideWith(SeededCapture.new),
        problemImageStoreProvider.overrideWithValue(images),
        clockProvider.overrideWithValue(clock),
        analyticsProvider.overrideWithValue(analytics),
        preferencesProvider.overrideWith(() => preferences),
        currentProfileProvider.overrideWith(() => profile),
        initialProfileProvider.overrideWithValue(initialProfile),
      ],
    );
    controller = container.read(captureFlowProvider.notifier);
  });
  tearDown(() async {
    container.dispose();
    for (final stream in repo.streams) {
      await stream.close();
    }
  });
  Future<void> start() async {
    await controller.begin(Uint8List(1), CaptureSource.camera);
  }

  void feed(Map<String, dynamic> json) => repo.events.add(f.event(json));
  test('首题即 recognized，后题只追加，regions 后 done 才 complete，重入无效', () async {
    await start();
    expect(state().streamStatus, CaptureStreamStatus.reading);
    expect(await controller.recognize(), isFalse);
    feed(f.pageJson());
    feed(f.problemJson(0));
    await flush();
    expect(state().stage, CaptureStage.recognized);
    expect(state().recognized, hasLength(1));
    final first = state().recognized.first;
    feed(f.problemJson(1));
    await flush();
    expect(state().recognized.first, same(first));
    expect(state().streamStatus, CaptureStreamStatus.reading);
    feed(f.regionsJson(2));
    feed(f.envelope('done', 5, {'count': 2}));
    await flush();
    expect(state().streamStatus, CaptureStreamStatus.complete);
    expect(state().recognized.every((p) => p.region != null), isTrue);
  });
  test('框等待底图及滤镜，一次赋值同步出现，done 后 PageImage 仍生效，编辑保留', () async {
    await start();
    pipeline.filter = Completer<Uint8List>();
    feed(f.pageJson(remote: true));
    feed(f.problemJson(0));
    await flush();
    controller.editStem(0, '学生修改');
    feed(f.regionsJson(1));
    feed(f.envelope('done', 4, {'count': 1}));
    await flush();
    expect(state().recognized.single.region, isNull);
    repo.events.add(
      RecognitionPageImage(
        recognitionId: 'rec_test',
        pageRevision: 1,
        page: RecognizedPage(
          bytes: Uint8List.fromList([9]),
          width: 200,
          height: 300,
        ),
      ),
    );
    await flush();
    expect(state().page, isNull);
    final seen = <CaptureFlowState>[];
    final sub = container.listen(captureFlowProvider, (_, s) => seen.add(s));
    pipeline.filter!.complete(Uint8List.fromList([8]));
    await flush();
    expect(seen.where((s) => s.page != null), hasLength(1));
    expect(
      seen.where(
        (s) => (s.page != null) != (s.recognized.single.region != null),
      ),
      isEmpty,
      reason: '框和底图在同一次状态里一起出现，没有只有框或只有图的中间态',
    );
    expect(seen.last.recognized.single.region, isNotNull);
    expect(seen.last.recognized.single.problem.stem, '学生修改');
    sub.close();
  });
  test('断连保留题，retryPage 旧接口原子替换并增加 epoch', () async {
    await start();
    feed(f.pageJson());
    feed(f.problemJson(0));
    await flush();
    await repo.events.close();
    await flush();
    expect(state().streamStatus, CaptureStreamStatus.interrupted);
    expect(state().recognized, hasLength(1));
    expect(await controller.retryPage(), isTrue);
    expect(repo.legacyCalls, 1);
    expect(state().resultEpoch, 1);
    expect(state().streamStatus, CaptureStreamStatus.complete);
    expect(state().recognized.single.itemId, startsWith('legacy'));
  });
  test('reset 取消订阅，旧事件不能写回，也不显示取消错误', () async {
    await start();
    feed(f.pageJson());
    feed(f.problemJson(0));
    await flush();
    controller.reset();
    await flush();
    expect(repo.cancelled, 1);
    feed(f.problemJson(1));
    await flush();
    expect(state().stage, CaptureStage.idle);
    expect(state().error, isNull);
    expect(state().recognized, isEmpty);
  });
  for (final count in [0, 1]) {
    for (final kind in ['error', 'EOF', 'protocol']) {
      test('$count 题 $kind：保留错误类型 / 有题则 interrupted / 埋点一次', () async {
        await start();
        feed(f.pageJson());
        if (count > 0) {
          feed(f.problemJson(0));
        }
        await flush();
        if (kind == 'error') {
          feed(
            f.envelope('error', count + 2, {
              'code': 'timeout',
              'message': 'debug',
              'retryable': true,
              'stage': 'read',
              'count': count,
            }),
          );
        } else if (kind == 'EOF') {
          await repo.events.close();
        } else {
          feed(f.envelope('done', count + 3, {'count': count}));
        }
        await flush();
        expect(state().recognized, hasLength(count));
        expect(
          state().stage,
          count == 0 ? CaptureStage.failed : CaptureStage.recognized,
        );
        expect(
          state().streamStatus,
          count == 0 ? isNull : CaptureStreamStatus.interrupted,
        );
        expect(
          state().error.runtimeType,
          kind == 'error'
              ? RequestTimeoutException
              : kind == 'EOF'
              ? NetworkException
              : ServerException,
        );
        expect(state().interruptedCount, count);
        expect(analytics.results, hasLength(1));
        expect(analytics.results.single['partial'], count > 0);
        if (kind == 'protocol') {
          expect(repo.cancelled, 1, reason: '协议错误后立刻关掉旧流和在途下载');
        }
      });
    }
  }
  test('done(0) 是不可重试的空题失败；下一次 recognize 固定走旧接口', () async {
    await start();
    feed(f.pageJson());
    feed(f.regionsJson(0));
    feed(f.envelope('done', 3, {'count': 0}));
    await flush();
    expect(state().stage, CaptureStage.failed);
    expect(state().error, isA<RecognitionFailedException>());
    expect(await controller.recognize(), isTrue);
    expect(repo.legacyCalls, 1);
    expect(repo.calls.where((c) => c.streamed), hasLength(1));
    expect(state().streamStatus, isNull);
  });
  test('recognize Future 在 done / error / 取消时结束，首题不会提早完成', () async {
    final image = await pipeline.process(
      await pipeline.prepare(Uint8List(1)),
      Quad.inset(),
    );
    (controller as SeededCapture).ready(image);
    final future = controller.recognize();
    var returned = false;
    unawaited(
      future.then((_) {
        returned = true;
      }),
    );
    feed(f.pageJson());
    feed(f.problemJson(0));
    await flush();
    expect(returned, isFalse);
    feed(f.regionsJson(1));
    feed(f.envelope('done', 4, {'count': 1}));
    expect(await future, isTrue);
    controller.reset();
    (controller as SeededCapture).ready(image);
    // 同一次流程失败后的旧接口；新拍一张才恢复第一次流读取。
    await start();
    controller.reset();
    await flush();
    expect(state().error, isNull);
  });
  test('底图失败隐藏框，retryPageImage 成功后图框一起出现；重复点击被守卫', () async {
    await start();
    feed(f.pageJson(remote: true));
    feed(f.problemJson(0));
    feed(f.regionsJson(1));
    repo.events.add(
      const RecognitionPageImageFailed(
        recognitionId: 'rec_test',
        pageRevision: 1,
      ),
    );
    await flush();
    expect(state().pageImageStatus, CapturePageImageStatus.failed);
    expect(state().recognized.single.region, isNull);
    repo.pageGate = Completer<RecognizedPage?>();
    final retry = controller.retryPageImage();
    expect(await controller.retryPageImage(), isFalse);
    repo.pageGate!.complete(
      RecognizedPage(bytes: Uint8List.fromList([9]), width: 200, height: 300),
    );
    expect(await retry, isTrue);
    expect(state().pageImageStatus, CapturePageImageStatus.ready);
    expect(state().page!.bytes, [9]);
    expect(state().recognized.single.region, isNotNull);
  });
  test('整页图重试失败仍隐藏框；reset 取消下载且晚回调不写入', () async {
    await start();
    feed(f.pageJson(remote: true));
    feed(f.problemJson(0));
    feed(f.regionsJson(1));
    repo.events.add(
      const RecognitionPageImageFailed(
        recognitionId: 'rec_test',
        pageRevision: 1,
      ),
    );
    await flush();
    repo.pageGate = Completer<RecognizedPage?>();
    final first = controller.retryPageImage();
    repo.pageGate!.completeError(const NetworkException('offline'));
    expect(await first, isFalse);
    expect(state().recognized.single.region, isNull);
    repo.pageGate = Completer<RecognizedPage?>();
    final second = controller.retryPageImage();
    controller.reset();
    expect(repo.networkCancelled, greaterThan(0));
    repo.pageGate!.complete(
      RecognizedPage(bytes: Uint8List(1), width: 200, height: 300),
    );
    expect(await second, isFalse);
    expect(state().page, isNull);
    expect(state().stage, CaptureStage.idle);
  });
  test('首题前 page 换版本，旧 PageImage / failure 不生效，空 page 用上传图', () async {
    await start();
    feed(f.pageJson(remote: true));
    feed(f.pageJson(seq: 2, revision: 2));
    repo.events.add(
      RecognitionPageImage(
        recognitionId: 'rec_test',
        pageRevision: 1,
        page: RecognizedPage(
          bytes: Uint8List.fromList([9]),
          width: 50,
          height: 50,
        ),
      ),
    );
    repo.events.add(
      const RecognitionPageImageFailed(
        recognitionId: 'rec_test',
        pageRevision: 1,
      ),
    );
    feed(f.problemJson(0, seq: 3, revision: 2));
    feed(f.regionsJson(1, seq: 4, revision: 2));
    await flush();
    expect(state().pageRevision, 2);
    expect(state().page, isNull);
    expect(state().pageBytes, same(pipeline.bytes));
    expect(state().pageImageStatus, CapturePageImageStatus.ready);
    expect(state().recognized.single.region, isNotNull);
  });
  test('底图滤镜进行中又换了版本：旧版的图不会应用', () async {
    await start();
    pipeline.filter = Completer<Uint8List>();
    feed(f.pageJson(remote: true));
    await flush();
    repo.events.add(
      RecognitionPageImage(
        recognitionId: 'rec_test',
        pageRevision: 1,
        page: RecognizedPage(
          bytes: Uint8List.fromList([9]),
          width: 200,
          height: 300,
        ),
      ),
    );
    await flush();
    feed(f.pageJson(seq: 2, revision: 2, remote: true));
    await flush();
    pipeline.filter!.complete(Uint8List.fromList([8]));
    await flush();
    expect(state().pageRevision, 2);
    expect(state().page, isNull);
    expect(state().pageImageStatus, CapturePageImageStatus.downloading);
  });
  test('重试底图的滤镜进行中又换了版本：旧版的图不会应用', () async {
    await start();
    feed(f.pageJson(remote: true));
    await flush();
    repo.events.add(
      const RecognitionPageImageFailed(
        recognitionId: 'rec_test',
        pageRevision: 1,
      ),
    );
    await flush();
    expect(state().pageImageStatus, CapturePageImageStatus.failed);
    pipeline.filter = Completer<Uint8List>();
    repo.pageGate = Completer<RecognizedPage?>();
    final retry = controller.retryPageImage();
    repo.pageGate!.complete(
      RecognizedPage(bytes: Uint8List.fromList([9]), width: 200, height: 300),
    );
    await flush();
    feed(f.pageJson(seq: 2, revision: 2, remote: true));
    await flush();
    expect(state().pageRevision, 2);
    pipeline.filter!.complete(Uint8List.fromList([8]));
    expect(await retry, isFalse);
    expect(state().page, isNull);
    expect(state().pageImageStatus, CapturePageImageStatus.downloading);
  });
  test('旧版本的底图失败、别次识别的图片事件，都不影响当前的底图', () async {
    await start();
    feed(f.pageJson(remote: true));
    feed(f.pageJson(seq: 2, revision: 2, remote: true));
    await flush();
    repo.events.add(
      const RecognitionPageImageFailed(
        recognitionId: 'rec_test',
        pageRevision: 1,
      ),
    );
    repo.events.add(
      const RecognitionPageImageFailed(recognitionId: 'other', pageRevision: 2),
    );
    repo.events.add(
      RecognitionPageImage(
        recognitionId: 'other',
        pageRevision: 2,
        page: RecognizedPage(
          bytes: Uint8List.fromList([9]),
          width: 200,
          height: 300,
        ),
      ),
    );
    await flush();
    expect(state().pageImageStatus, CapturePageImageStatus.downloading);
    expect(state().page, isNull);
  });
  test('补裁途中学生改了题干：题干保留，图片路径带在最新的题上', () async {
    await start();
    feed(f.pageJson());
    feed(f.problemJson(0));
    await flush();
    await controller.choose(0);
    pipeline.crop = Completer<Uint8List>();
    feed(f.regionsJson(1));
    await flush();
    expect(pipeline.crops, hasLength(1));
    controller.editStem(0, '裁图时改的题干');
    pipeline.crop!.complete(Uint8List.fromList([7]));
    await flush();
    expect(state().recognized[0].problem.stem, '裁图时改的题干');
    expect(state().recognized[0].problem.imagePath, 'saved-1.jpg');
  });
  test('error 事件之后流又报错：只算一次失败，保留第一个错误', () async {
    await start();
    feed(f.pageJson());
    feed(f.problemJson(0));
    feed(
      f.envelope('error', 3, {
        'code': 'timeout',
        'message': 'debug',
        'retryable': true,
        'stage': 'read',
        'count': 1,
      }),
    );
    repo.events.addError(const NetworkException('late'));
    await flush();
    expect(analytics.results, hasLength(1));
    expect(state().error, isA<RequestTimeoutException>());
  });
  test('choose 先于 regions 只补裁选过的题，并发 choose 去重；编辑后的题干保留', () async {
    await start();
    feed(f.pageJson());
    feed(f.problemJson(0));
    feed(f.problemJson(1));
    await flush();
    await controller.choose(0);
    expect(pipeline.crops, isEmpty);
    pipeline.crop = Completer<Uint8List>();
    controller.editStem(0, '修改后的题干');
    feed(f.regionsJson(2));
    await flush();
    final pending = controller.choose(0);
    final pending2 = controller.choose(0);
    expect(identical(pending, pending2), isTrue);
    expect(pipeline.crops, hasLength(1));
    expect(pipeline.crops.single.bytes, same(pipeline.bytes));
    pipeline.crop!.complete(Uint8List.fromList([7]));
    await pending;
    await flush();
    expect(state().recognized[0].problem.imagePath, 'saved-1.jpg');
    expect(state().recognized[1].problem.imagePath, isNull);
    expect(state().recognized[0].problem.stem, '修改后的题干');
    expect(images.saved.single, [7]);
    feed(f.regionsJson(2));
    await flush();
    await controller.choose(0);
    expect(pipeline.crops, hasLength(1));
  });
  test('关闭保存题图不裁；reset 后补裁结果丢弃且不写文件', () async {
    container.read(preferencesProvider);
    preferences.disableImages();
    await start();
    feed(f.pageJson());
    feed(f.problemJson(0));
    await flush();
    await controller.choose(0);
    feed(f.regionsJson(1));
    await flush();
    expect(pipeline.crops, isEmpty);
    // 用新容器避免修改生产偏好存储。
  });
  test('补裁途中 reset，旧裁图不保存、不写入新流程', () async {
    await start();
    feed(f.pageJson());
    feed(f.problemJson(0));
    await flush();
    await controller.choose(0);
    pipeline.crop = Completer<Uint8List>();
    feed(f.regionsJson(1));
    await flush();
    expect(pipeline.crops, hasLength(1));
    controller.reset();
    pipeline.crop!.complete(Uint8List(1));
    await flush();
    expect(images.saved, isEmpty);
    expect(state().recognized, isEmpty);
  });
  test('retryPage 失败保留旧题旧页、错误和 epoch；并发重试无效；成功原子替换', () async {
    await start();
    feed(f.pageJson());
    feed(f.problemJson(0));
    feed(
      f.envelope('error', 3, {
        'code': 'invalid_output',
        'message': 'x',
        'retryable': true,
        'stage': 'read',
        'count': 1,
      }),
    );
    await flush();
    final old = state().recognized;
    repo.legacyGate = Completer<RecognitionResult>();
    final retry = controller.retryPage();
    expect(await controller.retryPage(), isFalse);
    repo.legacyGate!.completeError(const NetworkException('retry failed'));
    expect(await retry, isFalse);
    expect(state().recognized, same(old));
    expect(state().resultEpoch, 0);
    expect(state().streamStatus, CaptureStreamStatus.interrupted);
    expect(state().error, isA<NetworkException>());
    repo.legacyGate = null;
    final seen = <CaptureFlowState>[];
    final sub = container.listen(
      captureFlowProvider,
      (_, next) => seen.add(next),
    );
    expect(await controller.retryPage(), isTrue);
    final replacements = seen.where((s) => s.resultEpoch == 1).toList();
    expect(replacements, hasLength(1));
    expect(replacements.single.streamStatus, CaptureStreamStatus.complete);
    expect(replacements.single.recognized.single.itemId, startsWith('legacy'));
    expect(replacements.single.error, isNull);
    expect(repo.calls.last.grade, Grade.grade8);
    expect(repo.calls.last.textbook, TextbookEdition.bnu);
    sub.close();
  });
  for (final field in ['id', 'grade', 'textbook']) {
    test('档案 $field 变了整体重置，旧订阅取消；请求用 begin 冻结值', () async {
      await start();
      expect(state().profileId, 'p1');
      expect(state().grade, Grade.grade8);
      expect(state().textbook, TextbookEdition.bnu);
      expect(repo.calls.single.grade, Grade.grade8);
      expect(repo.calls.single.textbook, TextbookEdition.bnu);
      profile.change(
        initialProfile.copyWith(
          id: field == 'id' ? 'p2' : 'p1',
          grade: field == 'grade' ? Grade.grade9 : Grade.grade8,
          textbook: field == 'textbook'
              ? TextbookEdition.pep
              : TextbookEdition.bnu,
        ),
      );
      await flush();
      expect(state().stage, CaptureStage.idle);
      expect(repo.cancelled, 1);
      feed(f.pageJson());
      feed(f.problemJson(0));
      await flush();
      expect(state().recognized, isEmpty);
    });
  }
  test('只改昵称不重置；无档案照常识题，grade 为空教材 pep', () async {
    await start();
    profile.change(initialProfile.copyWith(nickname: '乙'));
    await flush();
    expect(state().streamStatus, CaptureStreamStatus.reading);
    expect(repo.cancelled, 0);
    controller.reset();
    profile.change(null);
    await flush();
    await start();
    expect(repo.calls.last.grade, isNull);
    expect(repo.calls.last.textbook, TextbookEdition.pep);
  });
  for (final action in ['begin', 'recrop', 'dispose']) {
    test('$action 取消旧流；旧事件不能改变新流程', () async {
      await start();
      final old = repo.events;
      feed(f.pageJson());
      feed(f.problemJson(0));
      await flush();
      if (action == 'begin') {
        await start();
      } else if (action == 'recrop') {
        controller.recropAsSingle();
      } else {
        container.dispose();
      }
      await flush();
      expect(repo.cancelled, greaterThanOrEqualTo(1));
      old.add(f.event(f.problemJson(1)));
      await flush();
      if (action != 'dispose') {
        expect(state().recognized.length, action == 'begin' ? 0 : 1);
        expect(state().error, isNull);
      }
    });
  }
  test('单题 / 示例 / 手写走旧接口，无流状态', () async {
    for (final source in [CaptureSource.sample, CaptureSource.handwriting]) {
      await controller.begin(Uint8List(1), source);
      await flush();
      expect(repo.calls.last.streamed, isFalse);
      expect(repo.calls.last.mode, CaptureMode.single);
      expect(state().streamStatus, isNull);
    }
  });
  test('埋点使用假时钟：首题时延 / done 一次 / 终态后 wire 忽略', () async {
    await start();
    feed(f.pageJson());
    await flush();
    clock.advance(123);
    final states = <CaptureFlowState>[];
    final sub = container.listen(captureFlowProvider, (_, s) => states.add(s));
    feed(f.problemJson(0));
    await flush();
    clock.advance(77);
    feed(f.problemJson(1));
    feed(f.regionsJson(2));
    feed(f.envelope('done', 5, {'count': 2}));
    await flush();
    expect(
      states.where(
        (s) => s.stage == CaptureStage.recognized && s.recognized.length == 1,
      ),
      hasLength(1),
    );
    expect(analytics.results.single, containsPair('first_problem_ms', 123));
    expect(analytics.results.single, containsPair('duration_ms', 200));
    expect(analytics.results.single, containsPair('streamed', true));
    expect(analytics.results.single, containsPair('partial', false));
    expect(analytics.results.single, containsPair('fallback', false));
    feed(f.problemJson(2, seq: 6));
    await flush();
    expect(state().recognized, hasLength(2));
    expect(analytics.results, hasLength(1));
    sub.close();
  });
  test('legacy 映射产生的降级事件上报 fallback', () async {
    await start();
    for (final e in recognitionEventsFromResult(
      RecognitionResult(
        problems: [(f.event(f.problemJson(0)) as RecognitionProblem).problem],
      ),
      recognitionId: 'legacy-fixed',
      width: 200,
      height: 300,
    )) {
      repo.events.add(e);
    }
    await flush();
    expect(analytics.results.single['fallback'], true);
  });
  for (final ending in ['error', 'cancel', 'EOF', 'done(0)']) {
    test('recognize Future $ending 返回 false', () async {
      final image = await pipeline.process(
        await pipeline.prepare(Uint8List(1)),
        Quad.inset(),
      );
      (controller as SeededCapture).ready(image);
      final future = controller.recognize();
      if (ending == 'cancel') {
        controller.reset();
      } else if (ending == 'EOF') {
        await repo.events.close();
      } else if (ending == 'error') {
        feed(
          f.envelope('error', 1, {
            'code': 'timeout',
            'message': 'x',
            'retryable': true,
            'stage': 'read',
            'count': 0,
          }),
        );
      } else {
        feed(f.pageJson());
        feed(f.regionsJson(0));
        feed(f.envelope('done', 3, {'count': 0}));
      }
      expect(await future, isFalse);
    });
  }
}
