import 'dart:io';

import 'package:aiclass_pad/features/capture/data/recognition_repositories.dart';
import 'package:aiclass_pad/features/capture/domain/capture_models.dart';
import 'package:aiclass_pad/features/capture/presentation/capture_flow_controller.dart';
import 'package:aiclass_pad/shared/data/problem_image_store.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers.dart';

/// 拍题流程（capture.md）：单题 / 整页两种模式。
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
    flow.setMode(CaptureMode.page);
    expect(await flow.load(photo, CaptureSource.camera), isTrue);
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
    flow.setMode(CaptureMode.page);
    await flow.load(photo, CaptureSource.camera);
    await flow.process();
    await flow.recognize();

    flow.recropAsSingle();
    expect(state().mode, CaptureMode.single);
    expect(state().quad, Quad.inset());
    expect(state().prepared, isNotNull);
    expect(state().recognized, isEmpty);
  });

  test('单题：不自动找边，框选取景框区域；重新开始时保留上次的模式', () async {
    expect(await flow.load(photo, CaptureSource.camera), isTrue);
    expect(state().autoFramed, isFalse);
    expect(state().quad, Quad.inset());

    flow.setMode(CaptureMode.page);
    flow.reset();
    expect(state().mode, CaptureMode.page);
  });
}
