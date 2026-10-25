import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:aiclass_pad/core/error/app_exception.dart';
import 'package:aiclass_pad/features/capture/data/image_pipeline.dart';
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
    expect(state().displayPageBytes, same(state().processed!.displayBytes));
    expect(state().displayPageBytes, isNot(same(state().pageBytes)));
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
    expect(state().displayPageBytes, same(state().processed!.displayBytes));
    // 整页模式先不保存图片：学生选了哪道题才裁哪道
    expect(state().problems.every((p) => p.imagePath == null), isTrue);
  });

  group('网关矫正图的显示滤镜', () {
    // 网关换成竖版，尺寸与设备端上传图不同；题目区域包含红色图形。
    final colored = img.Image(width: 360, height: 640)
      ..clear(img.ColorRgb8(225, 220, 200));
    img.fillRect(
      colored,
      x1: 100,
      y1: 280,
      x2: 140,
      y2: 320,
      color: img.ColorRgb8(200, 25, 30),
    );
    final page = RecognizedPage(
      bytes: img.encodeJpg(colored),
      width: 360,
      height: 640,
    );

    ProviderContainer withPage(
      RecognizedPage page, {
      ImagePipeline pipeline = const ImagePipeline(),
    }) {
      final local = ProviderContainer(
        overrides: [
          documentsDirectoryProvider.overrideWith((ref) async => documents),
          recognitionRepositoryProvider.overrideWithValue(
            _PageRecognition(page),
          ),
          imagePipelineProvider.overrideWithValue(pipeline),
        ],
        retry: (_, _) => null,
      );
      addTearDown(local.dispose);
      return local;
    }

    test('切换到网关同尺寸滤镜图，题框坐标不变，裁题仍保留颜色', () async {
      final local = withPage(page);
      final controller = local.read(captureFlowProvider.notifier);
      await controller.begin(photo, CaptureSource.gallery);
      await until2(local, (s) => s.stage == CaptureStage.recognized);
      final current = local.read(captureFlowProvider);
      expect(current.pageBytes, same(page.bytes));
      expect(current.pageSize, const Size(360, 640));
      expect(current.processed!.width, isNot(360));
      final display = img.decodeJpg(current.displayPageBytes!)!;
      expect(display.width, 360);
      expect(display.height, 640);
      expect(display.getPixel(30, 30).r, greaterThanOrEqualTo(245));
      final figure = display.getPixel(120, 300);
      expect((figure.r - figure.b).abs(), lessThanOrEqualTo(3));
      expect(figure.r, lessThan(150), reason: '图形在原来的坐标');
      expect(
        current.recognized.single.region,
        const Rect.fromLTWH(0.2, 0.4, 0.3, 0.2),
      );
      final chosen = await controller.choose(0);
      final crop = img.decodeJpg(
        File('${documents.path}/${chosen!.problem.imagePath}')
            .readAsBytesSync(),
      )!;
      expect(
        crop.any((p) => p.r > p.g + 100 && p.r > p.b + 100),
        isTrue,
        reason: '裁出的题目包含彩色图形',
      );
    });

    test('网关图滤镜失败仍可识题，并显示当前坐标的网关图', () async {
      final broken = RecognizedPage(
        bytes: Uint8List(64),
        width: 360,
        height: 640,
      );
      final local = withPage(broken);
      await local
          .read(captureFlowProvider.notifier)
          .begin(photo, CaptureSource.camera);
      await until2(local, (s) => s.stage == CaptureStage.recognized);
      final current = local.read(captureFlowProvider);
      expect(current.displayPageBytes, same(broken.bytes));
      expect(
        current.displayPageBytes,
        isNot(same(current.processed!.displayBytes)),
      );
      expect(current.error, isNull);
    });

    test('重拍时上一张的网关滤镜结果不能覆盖新流程', () async {
      final pipeline = _GatedFilter();
      final local = withPage(page, pipeline: pipeline);
      final controller = local.read(captureFlowProvider.notifier);
      await controller.begin(photo, CaptureSource.camera);
      await pipeline.started.future;
      // 已收到旧题目，但网关图仍在加滤镜；新照片是无需网关整页的单题。
      await controller.begin(photo, CaptureSource.sample);
      await until2(local, (s) => s.stage == CaptureStage.recognized);
      pipeline.gate.complete(page.bytes);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      final current = local.read(captureFlowProvider);
      expect(current.mode, CaptureMode.single);
      expect(current.page, isNull);
      expect(current.displayPageBytes, same(current.processed!.bytes));
    });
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
    expect(state().processed!.displayBytes, isNull);
    expect(state().displayPageBytes, same(state().processed!.bytes));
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

  group('原图生命周期', () {
    const pipeline = ImagePipeline();
    final full = Quad.inset(horizontal: 0, vertical: 0);

    Future<void> released(PreparedImage prepared) => expectLater(
      pipeline.process(prepared, full, enhance: false),
      throwsA(isA<CancelledException>()),
    );

    test('重拍或开始下一张会释放旧源，下一张仍可处理', () async {
      await flow.begin(photo, CaptureSource.sample);
      final first = state().prepared!;
      flow.reset();
      await released(first);

      await flow.begin(photo, CaptureSource.sample);
      final second = state().prepared!;
      await flow.begin(photo, CaptureSource.sample);
      await released(second);
      final current = state().prepared!;
      expect(current.source, isNot(same(second.source)));
      expect((await pipeline.process(current, full)).bytes, isNotEmpty);
    });

    test('讲题与框题交接保留同一源；最后一个页面释放时清空流程', () async {
      await flow.begin(photo, CaptureSource.sample);
      await until(() => state().stage == CaptureStage.recognized);
      final prepared = state().prepared!;
      final leaveSolve = flow.retainSource();
      leaveSolve();
      final leaveCrop = flow.retainSource();
      flow.recropAsSingle();
      await Future<void>.delayed(Duration.zero);
      expect(state().prepared!.source, same(prepared.source));
      expect((await pipeline.process(prepared, full)).bytes, isNotEmpty);

      leaveCrop();
      leaveCrop();
      await Future<void>.delayed(Duration.zero);
      expect(state().stage, CaptureStage.idle);
      expect(state().prepared, isNull);
      await released(prepared);
    });

    test('旧页面迟到的离开回调不会清掉新照片', () async {
      await flow.begin(photo, CaptureSource.sample);
      final leaveOld = flow.retainSource();
      await flow.begin(photo, CaptureSource.sample);
      final prepared = state().prepared!;
      final leaveNew = flow.retainSource();
      leaveOld();
      await Future<void>.delayed(Duration.zero);
      expect(state().prepared, same(prepared));
      expect((await pipeline.process(prepared, full)).bytes, isNotEmpty);
      leaveNew();
      await Future<void>.delayed(Duration.zero);
      await released(prepared);
    });

    test('流程容器销毁会释放源图，页面稍后离开也不会访问已销毁状态', () async {
      final owner = ProviderContainer(
        overrides: [
          documentsDirectoryProvider.overrideWith((ref) async => documents),
          recognitionRepositoryProvider.overrideWithValue(
            MockRecognitionRepository(
              () async => loadDemoContent(),
              latency: Duration.zero,
            ),
          ),
        ],
        retry: (_, _) => null,
      );
      final controller = owner.read(captureFlowProvider.notifier);
      await controller.begin(photo, CaptureSource.sample);
      await until2(owner, (s) => s.stage == CaptureStage.recognized);
      final prepared = owner.read(captureFlowProvider).prepared!;
      final leave = controller.retainSource();
      owner.dispose();
      leave();
      await Future<void>.delayed(Duration.zero);
      await released(prepared);
    });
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

  group('整页转正（capture.md「整页方向」）', () {
    test('相机页的动画已经判断好转几次：矫正照着转，页面宽高对调，不再自己判断', () async {
      await flow.begin(photo, CaptureSource.camera, turns: 0);
      final unturned = state().processed!;
      expect(unturned.turns, 0);

      await flow.begin(photo, CaptureSource.camera, turns: 1);
      final turned = state().processed!;
      expect(turned.turns, 1);
      expect(turned.width, unturned.height);
      expect(turned.height, unturned.width);
      expect(state().pageSize!.width, unturned.height.toDouble());
      expect(state().pageSize!.height, unturned.width.toDouble());

      await flow.begin(photo, CaptureSource.camera, turns: 2);
      expect(state().processed!.turns, 2);
      expect(state().processed!.width, unturned.width);
    });

    test('没有给转几次（相册、减少动态效果）：矫正时按纸上的字判断', () async {
      await flow.begin(photo, CaptureSource.gallery);
      // 夹具是一页端正的练习册：不转
      expect(state().processed!.turns, 0);
    });

    test('单题、手写不转，哪怕给了转几次', () async {
      await flow.begin(photo, CaptureSource.sample, turns: 1);
      expect(state().processed!.turns, 0);
      await flow.begin(photo, CaptureSource.handwriting, turns: 3);
      expect(state().processed!.turns, 0);
    });
  });

  test('相机照片 EXIF 里的焦距记下来（相机页从取景帧算动画时用）；相册的照片、没有 EXIF 的照片不记', () async {
    // 64×48 的灰图，EXIF 里写着等效 24 mm
    final exif = File('test/fixtures/exif_focal_24mm.jpg').readAsBytesSync();
    expect(container.read(cameraFocalProvider), isNull);

    await flow.begin(exif, CaptureSource.gallery);
    expect(
      container.read(cameraFocalProvider),
      isNull,
      reason: '相册里的照片可能是别的设备拍的',
    );

    await flow.begin(exif, CaptureSource.camera);
    // 焦距 ÷ 照片长边：等效 24 mm 按 4:3 画幅对角线换算
    const ratio = 24 / 43.27 * 1.25;
    expect(container.read(cameraFocalProvider), closeTo(ratio, 1e-3));

    await flow.begin(photo, CaptureSource.camera);
    expect(
      container.read(cameraFocalProvider),
      closeTo(ratio, 1e-3),
      reason: '没有 EXIF 的照片不把记下的焦距冲掉',
    );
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
class _FlakyRecognition
    with RecognitionEventsFromResult
    implements RecognitionRepository {
  _FlakyRecognition(this._inner, {required this.onCall});

  final RecognitionRepository _inner;
  final bool Function() onCall;

  @override
  Future<RecognitionResult> recognize(
    ProcessedImage image, {
    CaptureMode mode = CaptureMode.single,
    Grade? grade,
    TextbookEdition? textbook,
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
class _EmptyRecognition
    with RecognitionEventsFromResult
    implements RecognitionRepository {
  @override
  Future<RecognitionResult> recognize(
    ProcessedImage image, {
    CaptureMode mode = CaptureMode.single,
    Grade? grade,
    TextbookEdition? textbook,
    String? sampleProblemId,
  }) async => const RecognitionResult(problems: []);
}

class _PageRecognition
    with RecognitionEventsFromResult
    implements RecognitionRepository {
  _PageRecognition(this.page);
  final RecognizedPage page;

  @override
  Future<RecognitionResult> recognize(
    ProcessedImage image, {
    CaptureMode mode = CaptureMode.single,
    Grade? grade,
    TextbookEdition? textbook,
    String? sampleProblemId,
  }) async {
    final result = await MockRecognitionRepository(
      () async => loadDemoContent(),
      latency: Duration.zero,
    ).recognize(image, mode: mode);
    return RecognitionResult(
      problems: [
        RecognizedProblem(
          result.problems.first.problem,
          label: '1',
          region: mode == CaptureMode.page
              ? const Rect.fromLTWH(0.2, 0.4, 0.3, 0.2)
              : null,
        ),
      ],
      page: mode == CaptureMode.page ? page : null,
    );
  }
}

class _GatedFilter extends ImagePipeline {
  final started = Completer<void>();
  final gate = Completer<Uint8List>();

  @override
  Future<Uint8List> filterDocument(Uint8List bytes) {
    started.complete();
    return gate.future;
  }
}
