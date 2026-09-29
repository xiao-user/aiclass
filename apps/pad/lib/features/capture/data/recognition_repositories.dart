import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/app_config.dart';
import '../../../core/error/app_exception.dart';
import '../../../core/network/api_client.dart';
import '../../../shared/demo/demo_content.dart';
import '../../../shared/domain/problem.dart';
import '../domain/capture_models.dart';
import '../domain/recognition_repository.dart';

/// 调用网关识别接口（docs/tech/ai-protocol.md「题目识别」）。
class RemoteRecognitionRepository implements RecognitionRepository {
  RemoteRecognitionRepository(this._dio);

  final Dio _dio;

  @override
  Future<RecognitionResult> recognize(
    ProcessedImage image, {
    String? sampleProblemId,
  }) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/v1/recognitions',
        data: FormData.fromMap({
          'mode': 'single',
          'image': MultipartFile.fromBytes(
            image.bytes,
            filename: 'problem.jpg',
            contentType: DioMediaType('image', 'jpeg'),
          ),
        }),
      );
      final problems =
          (response.data?['problems'] as List<dynamic>? ?? const [])
              .cast<Map<String, dynamic>>()
              .map(Problem.fromJson)
              .toList(growable: false);
      if (problems.isEmpty) {
        throw const RecognitionFailedException('no problem in image');
      }
      return RecognitionResult(problems: problems);
    } catch (error) {
      throw AppException.from(error);
    }
  }
}

/// 模拟识别：演示图片返回对应的示例题，其他图片依次返回示例题。
class MockRecognitionRepository implements RecognitionRepository {
  MockRecognitionRepository(
    this._loadDemo, {
    this.latency = const Duration(milliseconds: 1200),
  });

  final Future<DemoContent> Function() _loadDemo;
  final Duration latency;
  int _next = 0;

  @override
  Future<RecognitionResult> recognize(
    ProcessedImage image, {
    String? sampleProblemId,
  }) async {
    await Future<void>.delayed(latency);
    final demo = await _loadDemo();
    final matched = sampleProblemId == null ? null : demo.byId(sampleProblemId);
    final chosen = matched ?? demo.problems[_next++ % demo.problems.length];
    return RecognitionResult(
      problems: [chosen.problem.copyWith(bankHit: true)],
    );
  }
}

final recognitionRepositoryProvider = Provider<RecognitionRepository>((ref) {
  return switch (ref.watch(serviceModeProvider)) {
    ServiceMode.mock => MockRecognitionRepository(
      () => ref.read(demoContentProvider.future),
    ),
    ServiceMode.remote => RemoteRecognitionRepository(ref.watch(dioProvider)),
  };
});
