import 'dart:async';
import 'dart:typed_data';
import 'dart:ui';

import 'package:aiclass_pad/features/capture/data/recognition_repositories.dart';
import 'package:aiclass_pad/features/capture/domain/capture_models.dart';
import 'package:aiclass_pad/features/capture/domain/recognition_assembler.dart';
import 'package:aiclass_pad/features/capture/domain/recognition_event.dart';
import 'package:aiclass_pad/features/capture/domain/recognition_repository.dart';
import 'package:aiclass_pad/shared/domain/problem.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers.dart';
import 'recognition_event_test.dart' as f;

final testImage = ProcessedImage(
  bytes: Uint8List.fromList([1]),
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
void sameResult(RecognitionResult actual, RecognitionResult expected) {
  expect(actual.problems.length, expected.problems.length);
  for (var i = 0; i < expected.problems.length; i++) {
    final a = actual.problems[i];
    final b = expected.problems[i];
    expect(a.problem.toJson(), b.problem.toJson());
    expect(a.label, b.label);
    expect(a.section, b.section);
    expect(a.region, b.region);
    expect(a.confidence, b.confidence);
  }
  expect(actual.page?.bytes, expected.page?.bytes);
  expect(actual.page?.width, expected.page?.width);
  expect(actual.page?.height, expected.page?.height);
}

void main() {
  test('旧完整结果 → 同一个映射函数 → 折叠后逐字段一致（包含本地路径、页图）', () {
    final p = (f.event(f.problemJson(0)) as RecognitionProblem).problem;
    final result = RecognitionResult(
      problems: [
        RecognizedProblem(
          p.problem.copyWith(
            imagePath: 'local.jpg',
            figures: const [
              ProblemFigure(
                id: 'f',
                url: '/f',
                localPath: 'f.jpg',
                caption: '图',
              ),
            ],
          ),
          label: p.label,
          section: p.section,
          confidence: p.confidence,
          region: const Rect.fromLTWH(0.1, 0.2, 0.7, 0.1),
        ),
      ],
      page: RecognizedPage(
        bytes: Uint8List.fromList([1, 2, 3]),
        width: 50,
        height: 80,
      ),
    );
    final a = RecognitionAssembler();
    for (final e in recognitionEventsFromResult(
      result,
      recognitionId: 'legacy-fixed',
      width: 200,
      height: 300,
    )) {
      a.apply(e);
    }
    sameResult(a.snapshot.toResult(), result);
  });
  test('默认 mock 顺序与旧整页结果逐字段一致', () async {
    final mock = MockRecognitionRepository(
      () async => loadDemoContent(),
      latency: Duration.zero,
    );
    final old = await mock.recognize(testImage, mode: CaptureMode.page);
    final events = await mock.recognizePage(testImage).toList();
    expect(events.first, isA<RecognitionPage>());
    expect(events.last, isA<RecognitionDone>());
    final a = RecognitionAssembler();
    for (final e in events) {
      a.apply(e);
    }
    sameResult(a.snapshot.toResult(), old);
  });
  for (final script in [
    const MockRecognitionScript(failAfter: 0),
    const MockRecognitionScript(failAfter: 2),
    const MockRecognitionScript(disconnectAfter: 0),
    const MockRecognitionScript(disconnectAfter: 2),
    const MockRecognitionScript(empty: true),
    const MockRecognitionScript(replacePage: true),
    const MockRecognitionScript(pageImageFailed: true),
  ]) {
    test(
      '模拟脚本 ${script.failAfter}/${script.disconnectAfter}/${script.empty}/${script.replacePage}/${script.pageImageFailed}',
      () async {
        final mock = MockRecognitionRepository(
          () async => loadDemoContent(),
          latency: Duration.zero,
          script: script,
        );
        final events = await mock.recognizePage(testImage).toList();
        final a = RecognitionAssembler();
        for (final e in events) {
          a.apply(e);
        }
        if (script.failAfter != null) {
          expect(events.last, isA<RecognitionError>());
          expect(a.snapshot.status, RecognitionStatus.failed);
          expect(a.snapshot.problems, hasLength(script.failAfter!));
        } else if (script.disconnectAfter != null) {
          expect(a.snapshot.status, RecognitionStatus.reading);
          expect(a.snapshot.problems, hasLength(script.disconnectAfter!));
          expect(events.whereType<RecognitionDone>(), isEmpty);
        } else {
          expect(a.snapshot.status, RecognitionStatus.complete);
          if (script.empty) expect(a.snapshot.problems, isEmpty);
          if (script.replacePage) expect(a.snapshot.pageRevision, 2);
          if (script.pageImageFailed) {
            expect(
              events.whereType<RecognitionPageImageFailed>(),
              hasLength(1),
            );
          }
        }
      },
    );
  }
  test('首题 / 题间 / regions 延迟由可控 Future 调度，零延迟不调度', () async {
    final gates = <Completer<void>>[];
    final delays = <Duration>[];
    final mock = MockRecognitionRepository(
      () async => loadDemoContent(),
      latency: const Duration(milliseconds: 11),
      problemGap: const Duration(milliseconds: 22),
      regionsDelay: const Duration(milliseconds: 33),
      delay: (d) {
        delays.add(d);
        final gate = Completer<void>();
        gates.add(gate);
        return gate.future;
      },
    );
    final events = <RecognitionEvent>[];
    final done = Completer<void>();
    final sub = mock
        .recognizePage(testImage)
        .listen(events.add, onDone: done.complete);
    await pumpEventQueue();
    expect(events.whereType<RecognitionProblem>(), isEmpty);
    expect(delays, [const Duration(milliseconds: 11)]);
    gates[0].complete();
    await pumpEventQueue();
    expect(events.whereType<RecognitionProblem>(), hasLength(1));
    gates[1].complete();
    await pumpEventQueue();
    expect(events.whereType<RecognitionProblem>(), hasLength(2));
    gates[2].complete();
    await pumpEventQueue();
    expect(events.whereType<RecognitionProblem>(), hasLength(3));
    expect(events.whereType<RecognitionRegions>(), isEmpty);
    gates[3].complete();
    await done.future;
    expect(delays.map((d) => d.inMilliseconds), [11, 22, 22, 33]);
    expect(events.last, isA<RecognitionDone>());
    await sub.cancel();
    final zero = MockRecognitionRepository(
      () async => loadDemoContent(),
      latency: Duration.zero,
      delay: (_) => throw StateError('zero must not delay'),
    );
    expect(
      (await zero.recognizePage(testImage).toList()).last,
      isA<RecognitionDone>(),
    );
  });
  test('延迟期间取消不继续读题 / 不遗留无主输出', () async {
    final gate = Completer<void>();
    final events = <RecognitionEvent>[];
    final mock = MockRecognitionRepository(
      () async => loadDemoContent(),
      delay: (_) => gate.future,
    );
    final sub = mock.recognizePage(testImage).listen(events.add);
    await pumpEventQueue();
    await sub.cancel();
    gate.complete();
    await pumpEventQueue();
    expect(events.whereType<RecognitionProblem>(), isEmpty);
  });
}
