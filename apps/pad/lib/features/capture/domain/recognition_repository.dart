import 'capture_models.dart';

/// 题目识别服务：OCR + 公式识别 + 题型识别 + 题库检索，结果是结构化题目。
abstract interface class RecognitionRepository {
  /// [sampleProblemId]：演示图片对应的题目，只有模拟服务使用。
  Future<RecognitionResult> recognize(
    ProcessedImage image, {
    String? sampleProblemId,
  });
}
