import 'dart:io';
import 'dart:typed_data';

import 'package:aiclass_pad/core/error/app_exception.dart';
import 'package:aiclass_pad/features/capture/data/recognition_repositories.dart';
import 'package:aiclass_pad/features/capture/domain/capture_models.dart';
import 'package:aiclass_pad/features/capture/domain/recognition_repository.dart';
import 'package:aiclass_pad/features/capture/presentation/capture_flow_controller.dart';
import 'package:aiclass_pad/shared/data/problem_image_store.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import '../../helpers.dart';

/// 拍题流程（capture.md）：相机、相册按整页处理，拍完直接矫正、识别，不再有确认边框的步骤；
/// 手写、示例题目是单题；只有「按单题重新框」会回到框题页。
void main() {
  late Directory documents;
  late ProviderContainer container;
  late CaptureFlowController flow;
  final photo = File('test/fixtures/photo_page_small.jpg').readAsBytesSync();

  CaptureFlowState state() => container.read(captureFlowProvider);

  /// 识别在后台进行（`begin` 返回时它才刚开始）：等它出结果。
  Future<void> until(bool Function() done) async {
    final deadline = DateTime.now().add(const Duration(seconds: 30));
    while (!done()) {
      if (DateTime.now().isAfter(deadline)) {
        fail('等了 30 秒仍没到：stage=${state().stage} error=${state().error}');
      }
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  }

  setUp(() {
    documents = Directory.systemTemp.createTempSync('capture_flow_test');
    final demo = loadDemoContent();
    container = ProviderContainer(
      overrides: [
        documentsDirectoryProvider.overrideWith((ref) async => documents),
        recognitionRepositoryProvider.overrideWithValue(
          MockRecognitionRepository(() async => demo, latency: Duration.zero),
        ),
      ],
      retry: (_, _) => null,
    );
    flow = container.read(captureFlowProvider.notifier);
  });

  tearDown(() {
    container.dispose();
    documents.deleteSync(recursive: true);
  });

  test('整页：自动找边、矫正以后直接开始识别 → 识别出多道题', () async {
    expect(await flow.begin(photo, CaptureSource.camera), isTrue);
    // begin 返回时矫正好了，识别在后台进行：拍题讲题页一打开就有整页可以显示
    expect(state().mode, CaptureMode.page);
    expect(state().processed, isNotNull);
    expect(state().pageBytes, isNotNull);
    expect(state().pageSize, isNotNull);
    // 自动找到的是接近纸张的真实四角（按宽高归一化）
    expect(
      (state().quad!.topLeft - const Offset(0.16, 0.08)).distance,
      lessThan(0.03),
    );

    await until(() => state().stage == CaptureStage.recognized);
    expect(state().recognized, hasLength(3));
    expect(state().recognized.every((r) => r.region != null), isTrue);
    expect(state().error, isNull);
    // 整页模式先不保存图片：学生选了哪道题才裁哪道
    expect(state().problems.every((p) => p.imagePath == null), isTrue);
  });

  test('整页：第一次选中一道题时裁出它的图，只裁一次', () async {
    await flow.begin(photo, CaptureSource.camera);
    await until(() => state().stage == CaptureStage.recognized);

    final chosen = await flow.choose(1);
    final saved = chosen!.problem.imagePath!;
    expect(File('${documents.path}/$saved').existsSync(), isTrue);
    expect(state().recognized[1].problem.imagePath, saved);
    // 没选过的题不裁
    expect(state().recognized[0].problem.imagePath, isNull);

    // 再选中同一道：不重新裁
    final again = await flow.choose(1);
    expect(again!.problem.imagePath, saved);
    expect(documents.listSync(recursive: true).whereType<File>(), hasLength(1));

    expect(await flow.choose(9), isNull);
  });

  test('改题干：只改这一道，其余不动', () async {
    await flow.begin(photo, CaptureSource.camera);
    await until(() => state().stage == CaptureStage.recognized);
    final before = state().recognized;

    flow.editStem(1, '改过的题干');
    expect(state().recognized[1].problem.stem, '改过的题干');
    // 位置、题号、置信度跟着留着
    expect(state().recognized[1].region, before[1].region);
    expect(state().recognized[1].label, before[1].label);
    expect(state().recognized[0].problem.stem, before[0].problem.stem);

    flow.editStem(9, '越界');
    expect(state().recognized, hasLength(3));
  });

  test('读不出来的图：begin 返回 false，错误留在状态里', () async {
    expect(
      await flow.begin(Uint8List.fromList([1, 2, 3]), CaptureSource.camera),
      isFalse,
    );
    expect(state().stage, CaptureStage.failed);
    expect(state().error, isNotNull);
    expect(state().pageBytes, isNull);
  });

  test('识别失败：照片还在，重试不用重新拍', () async {
    var calls = 0;
    final demo = loadDemoContent();
    final flaky = ProviderContainer(
      overrides: [
        documentsDirectoryProvider.overrideWith((ref) async => documents),
        recognitionRepositoryProvider.overrideWithValue(
          _FlakyRecognition(
            MockRecognitionRepository(() async => demo, latency: Duration.zero),
            onCall: () => ++calls == 1,
          ),
        ),
      ],
      retry: (_, _) => null,
    );
    addTearDown(flaky.dispose);
    final controller = flaky.read(captureFlowProvider.notifier);

    expect(await controller.begin(photo, CaptureSource.camera), isTrue);
    await until2(flaky, (s) => s.stage == CaptureStage.failed);
    var current = flaky.read(captureFlowProvider);
    expect(current.error, isNotNull);
    expect(current.error!.retryable, isTrue);
    // 失败了，整页还在（拍题讲题页左边还能看）
    expect(current.pageBytes, isNotNull);

    expect(await controller.recognize(), isTrue);
    current = flaky.read(captureFlowProvider);
    expect(current.stage, CaptureStage.recognized);
    expect(current.recognized, hasLength(3));
    expect(current.error, isNull);
    expect(calls, 2);
  });

  test('识别出 0 道题也算失败（认不出题目，重试也一样）', () async {
    final empty = ProviderContainer(
      overrides: [
        documentsDirectoryProvider.overrideWith((ref) async => documents),
        recognitionRepositoryProvider.overrideWithValue(_EmptyRecognition()),
      ],
      retry: (_, _) => null,
    );
    addTearDown(empty.dispose);
    final controller = empty.read(captureFlowProvider.notifier);
    await controller.begin(photo, CaptureSource.camera);
    await until2(empty, (s) => s.stage == CaptureStage.failed);
    final current = empty.read(captureFlowProvider);
    expect(current.error!.retryable, isFalse);
    expect(current.recognized, isEmpty);
  });

  test('整页切错了：同一张照片改成单题重新框；确认前原来的识别结果先留着', () async {
    await flow.begin(photo, CaptureSource.camera);
    await until(() => state().stage == CaptureStage.recognized);

    flow.recropAsSingle();
    expect(state().mode, CaptureMode.single);
    expect(state().stage, CaptureStage.ready);
    expect(state().quad, Quad.inset());
    expect(state().prepared, isNotNull);
    // 框题页盖上来的过渡里，下面的拍题讲题页不能闪成空的
    expect(state().recognized, hasLength(3));
    expect(state().pageBytes, isNotNull);

    // 框题页确认：矫正好以后重新识别，这次是一道题，原来的结果换掉
    expect(await flow.submitCrop(), isTrue);
    expect(state().recognized, isEmpty);
    await until(() => state().stage == CaptureStage.recognized);
    expect(state().mode, CaptureMode.single);
    expect(state().recognized, hasLength(1));
    // 单题：上传的图就是这道题
    expect(state().page, isNull);
  });

  test('重新框的时候，上一次还在途中的识别结果不会写进新的流程', () async {
    final slow = ProviderContainer(
      overrides: [
        documentsDirectoryProvider.overrideWith((ref) async => documents),
        recognitionRepositoryProvider.overrideWithValue(
          MockRecognitionRepository(
            () async => loadDemoContent(),
            latency: const Duration(milliseconds: 300),
          ),
        ),
      ],
      retry: (_, _) => null,
    );
    addTearDown(slow.dispose);
    final controller = slow.read(captureFlowProvider.notifier);

    await controller.begin(photo, CaptureSource.camera);
    expect(slow.read(captureFlowProvider).stage, CaptureStage.recognizing);
    controller.recropAsSingle();
    await Future<void>.delayed(const Duration(milliseconds: 600));
    // 整页的识别回来了，但已经不是这个流程的了
    final current = slow.read(captureFlowProvider);
    expect(current.stage, CaptureStage.ready);
    expect(current.mode, CaptureMode.single);
    expect(current.recognized, isEmpty);
  });

  test('重新开始拍题：回到初始状态', () async {
    await flow.begin(photo, CaptureSource.camera);
    flow.recropAsSingle();
    expect(state().mode, CaptureMode.single);

    flow.reset();
    expect(state().mode, CaptureMode.page);
    expect(state().stage, CaptureStage.idle);
    expect(state().prepared, isNull);
    expect(state().processed, isNull);
  });

  test('示例题目按单题处理：不找边，整张图就是这一页', () async {
    expect(await flow.begin(photo, CaptureSource.sample), isTrue);
    expect(state().mode, CaptureMode.single);
    expect(state().quad, Quad.inset(horizontal: 0, vertical: 0));
    expect(state().canRetake, isFalse);
    // 示例、手写不查照片质量
    expect(state().poorQuality, isNull);

    await until(() => state().stage == CaptureStage.recognized);
    expect(state().recognized, hasLength(1));
    // 单题：整页就是上传的图，没有框
    expect(state().page, isNull);
    expect(state().recognized.single.region, isNull);
  });

  test('相机、相册的照片可以重拍，手写、示例不行', () async {
    await flow.begin(photo, CaptureSource.camera);
    expect(state().canRetake, isTrue);
    await flow.begin(photo, CaptureSource.gallery);
    expect(state().canRetake, isTrue);
    await flow.begin(photo, CaptureSource.handwriting);
    expect(state().canRetake, isFalse);
  });

  test('新拍一张：上一张照片还在途中的结果丢掉', () async {
    final slow = ProviderContainer(
      overrides: [
        documentsDirectoryProvider.overrideWith((ref) async => documents),
        recognitionRepositoryProvider.overrideWithValue(
          MockRecognitionRepository(
            () async => loadDemoContent(),
            latency: const Duration(milliseconds: 300),
          ),
        ),
      ],
      retry: (_, _) => null,
    );
    addTearDown(slow.dispose);
    final controller = slow.read(captureFlowProvider.notifier);

    await controller.begin(photo, CaptureSource.camera);
    // 第一张还在识别，又拍了一张单题的：整页的结果回来时要丢掉
    await controller.begin(photo, CaptureSource.sample);
    await until2(slow, (s) => s.stage == CaptureStage.recognized);
    final current = slow.read(captureFlowProvider);
    expect(current.mode, CaptureMode.single);
    expect(current.recognized, hasLength(1));
  });

  group('预览里实时找到的纸张（capture.md「实时找边」）', () {
    const live = Quad(
      Offset(0.2, 0.1),
      Offset(0.8, 0.12),
      Offset(0.82, 0.9),
      Offset(0.18, 0.88),
    );
    // 照片里没有纸：一片灰
    final blank = img.encodeJpg(
      img.Image(width: 400, height: 300)..clear(img.ColorRgb8(120, 120, 120)),
    );

    test('照片上找不到纸时用预览里的位置', () async {
      await flow.begin(
        blank,
        CaptureSource.camera,
        live: const LiveDocument(live, aspectRatio: 400 / 300),
      );
      expect(state().quad, live);
    });

    test('照片和预览的宽高比不同（取景范围不同）时不用，框整张照片', () async {
      await flow.begin(
        blank,
        CaptureSource.camera,
        live: const LiveDocument(live, aspectRatio: 16 / 9),
      );
      expect(state().quad, Quad.inset(horizontal: 0, vertical: 0));
    });

    test('照片上找到了纸：以照片为准（照片更清楚）', () async {
      await flow.begin(
        photo,
        CaptureSource.camera,
        live: LiveDocument(live, aspectRatio: _aspectRatioOf(photo)),
      );
      expect(
        (state().quad!.topLeft - const Offset(0.16, 0.08)).distance,
        lessThan(0.03),
      );
    });

    test('照片糊 / 暗：拍题讲题页顶上提示重拍（相机、相册才查）', () async {
      await flow.begin(blank, CaptureSource.camera);
      expect(state().poorQuality, isNotNull);
      expect(state().poorQuality!.acceptable, isFalse);

      await flow.begin(blank, CaptureSource.handwriting);
      expect(state().poorQuality, isNull);
    });
  });
}

Future<void> until2(
  ProviderContainer container,
  bool Function(CaptureFlowState) done,
) async {
  final deadline = DateTime.now().add(const Duration(seconds: 30));
  while (!done(container.read(captureFlowProvider))) {
    if (DateTime.now().isAfter(deadline)) fail('等了 30 秒仍没到');
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

double _aspectRatioOf(List<int> jpeg) {
  final image = img.decodeJpg(Uint8List.fromList(jpeg))!;
  return image.width / image.height;
}

/// 第一次调用（[onCall] 返回 true）网络出错，之后正常。
class _FlakyRecognition implements RecognitionRepository {
  _FlakyRecognition(this._inner, {required this.onCall});

  final RecognitionRepository _inner;
  final bool Function() onCall;

  @override
  Future<RecognitionResult> recognize(
    ProcessedImage image, {
    CaptureMode mode = CaptureMode.single,
    Grade? grade,
    String? sampleProblemId,
  }) {
    if (onCall()) throw const NetworkException('offline');
    return _inner.recognize(
      image,
      mode: mode,
      grade: grade,
      sampleProblemId: sampleProblemId,
    );
  }
}

/// 什么题也没认出来。
class _EmptyRecognition implements RecognitionRepository {
  @override
  Future<RecognitionResult> recognize(
    ProcessedImage image, {
    CaptureMode mode = CaptureMode.single,
    Grade? grade,
    String? sampleProblemId,
  }) async => const RecognitionResult(problems: []);
}
