import 'dart:io';
import 'dart:typed_data';

import 'package:aiclass_pad/features/capture/data/recognition_repositories.dart';
import 'package:aiclass_pad/features/capture/domain/capture_models.dart';
import 'package:aiclass_pad/features/capture/presentation/capture_flow_controller.dart';
import 'package:aiclass_pad/shared/data/problem_image_store.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import '../../helpers.dart';

/// 拍题流程（capture.md）：拍照、相册按整页处理；按单题重新框、示例题目是单题。
void main() {
  late Directory documents;
  late ProviderContainer container;
  late CaptureFlowController flow;
  final photo = File('test/fixtures/photo_page_small.jpg').readAsBytesSync();

  CaptureFlowState state() => container.read(captureFlowProvider);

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

  test('整页：自动框出纸张 → 识别出多道题 → 选中一道时裁出它的图', () async {
    expect(await flow.load(photo, CaptureSource.camera), isTrue);
    expect(state().mode, CaptureMode.page);
    expect(state().autoFramed, isTrue);
    // 自动框选接近纸张的真实四角（按宽高归一化）
    expect(
      (state().quad!.topLeft - const Offset(0.16, 0.08)).distance,
      lessThan(0.03),
    );

    expect(await flow.process(), isNotNull);
    expect(await flow.recognize(), isTrue);
    expect(state().recognized, hasLength(3));
    expect(state().recognized.every((r) => r.region != null), isTrue);
    // 整页模式先不保存图片：学生选了哪道题才裁哪道
    expect(state().problems.every((p) => p.imagePath == null), isTrue);

    await flow.choose(1);
    expect(state().selectedIndex, 1);
    expect(state().preview, isNotNull);
    final saved = state().selectedProblem!.imagePath!;
    expect(File('${documents.path}/$saved').existsSync(), isTrue);
  });

  test('整页切错了：同一张照片改成单题重新框', () async {
    await flow.load(photo, CaptureSource.camera);
    await flow.process();
    await flow.recognize();

    flow.recropAsSingle();
    expect(state().mode, CaptureMode.single);
    expect(state().quad, Quad.inset());
    expect(state().prepared, isNotNull);
    expect(state().recognized, isEmpty);
  });

  test('重新开始拍题：回到整页', () async {
    await flow.load(photo, CaptureSource.camera);
    flow.recropAsSingle();
    expect(state().mode, CaptureMode.single);

    flow.reset();
    expect(state().mode, CaptureMode.page);
    expect(state().prepared, isNull);
  });

  test('示例题目按单题处理：不自动找边，默认框居中的一块', () async {
    expect(await flow.load(photo, CaptureSource.sample), isTrue);
    expect(state().mode, CaptureMode.single);
    expect(state().autoFramed, isFalse);
    expect(state().quad, Quad.inset());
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
      await flow.load(
        blank,
        CaptureSource.camera,
        live: const LiveDocument(live, aspectRatio: 400 / 300),
      );
      expect(state().quad, live);
      expect(state().autoFramed, isTrue);
    });

    test('照片和预览的宽高比不同（取景范围不同）时不用，框整张照片', () async {
      await flow.load(
        blank,
        CaptureSource.camera,
        live: const LiveDocument(live, aspectRatio: 16 / 9),
      );
      expect(state().quad, Quad.inset(horizontal: 0, vertical: 0));
      expect(state().autoFramed, isFalse);
    });

    test('照片上找到了纸：以照片为准（照片更清楚）', () async {
      await flow.load(
        photo,
        CaptureSource.camera,
        live: LiveDocument(live, aspectRatio: _aspectRatioOf(photo)),
      );
      expect(
        (state().quad!.topLeft - const Offset(0.16, 0.08)).distance,
        lessThan(0.03),
      );
    });
  });
}

double _aspectRatioOf(List<int> jpeg) {
  final image = img.decodeJpg(Uint8List.fromList(jpeg))!;
  return image.width / image.height;
}
