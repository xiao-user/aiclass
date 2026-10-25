import '../../../core/utils/ids.dart';
import '../../../shared/domain/enums.dart';
import 'capture_models.dart';
import 'recognition_event.dart';

abstract interface class RecognitionRepository {
  Future<RecognitionResult> recognize(
    ProcessedImage image, {
    CaptureMode mode = CaptureMode.single,
    Grade? grade,
    TextbookEdition? textbook,
    String? sampleProblemId,
  });
  Stream<RecognitionEvent> recognizePage(
    ProcessedImage image, {
    Grade? grade,
    TextbookEdition textbook = TextbookEdition.pep,
  });
  Future<RecognizedPage?> downloadPage(RecognitionPageRef page);
}

/// 旧接口的唯一事件映射；远程降级和现有假仓库共用。
Iterable<RecognitionEvent> recognitionEventsFromResult(
  RecognitionResult result, {
  String? recognitionId,
  required int width,
  required int height,
}) sync* {
  final id = recognitionId ?? 'legacy-${newId()}';
  var seq = 1;
  final page = result.page;
  yield RecognitionPage(
    recognitionId: id,
    seq: seq++,
    pageRevision: 1,
    page: page == null
        ? null
        : RecognitionPageRef(
            url: 'legacy:$id',
            width: page.width,
            height: page.height,
          ),
    width: page?.width ?? width,
    height: page?.height ?? height,
  );
  if (page != null) {
    yield RecognitionPageImage(recognitionId: id, pageRevision: 1, page: page);
  }
  for (var i = 0; i < result.problems.length; i++) {
    yield RecognitionProblem(
      recognitionId: id,
      seq: seq++,
      pageRevision: 1,
      itemId: '$id:$i',
      index: i,
      problem: result.problems[i].withRegion(null, itemId: '$id:$i'),
    );
  }
  yield RecognitionRegions(
    recognitionId: id,
    seq: seq++,
    pageRevision: 1,
    items: [
      for (var i = 0; i < result.problems.length; i++)
        RecognitionRegionItem(
          itemId: '$id:$i',
          index: i,
          region: result.problems[i].region,
        ),
    ],
  );
  yield RecognitionDone(
    recognitionId: id,
    seq: seq,
    count: result.problems.length,
  );
}

mixin RecognitionEventsFromResult implements RecognitionRepository {
  @override
  Stream<RecognitionEvent> recognizePage(
    ProcessedImage image, {
    Grade? grade,
    TextbookEdition textbook = TextbookEdition.pep,
  }) async* {
    final result = await recognize(
      image,
      mode: CaptureMode.page,
      grade: grade,
      textbook: textbook,
    );
    yield* Stream.fromIterable(
      recognitionEventsFromResult(
        result,
        width: image.width,
        height: image.height,
      ),
    );
  }

  @override
  Future<RecognizedPage?> downloadPage(RecognitionPageRef page) async => null;
}

/// 可选的取消能力，用于没有订阅句柄的旧请求和整页图重试；不泄露网络类型。
abstract interface class RecognitionCancellation {
  void cancelRecognition();
}
