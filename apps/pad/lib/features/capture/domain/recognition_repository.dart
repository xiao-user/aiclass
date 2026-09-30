import '../../../shared/domain/enums.dart';
import 'capture_models.dart';

/// 题目识别服务：OCR + 公式识别 + 切题 + 题库检索，结果是结构化题目（ai-protocol.md §3）。
abstract interface class RecognitionRepository {
  /// [mode]：单题或整页；[grade]：学生年级，帮助判断知识点。
  /// [sampleProblemId]：演示图片对应的题目，只有模拟服务使用。
  Future<RecognitionResult> recognize(
    ProcessedImage image, {
    CaptureMode mode = CaptureMode.single,
    Grade? grade,
    String? sampleProblemId,
  });
}
