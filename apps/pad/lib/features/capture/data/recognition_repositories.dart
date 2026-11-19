import 'dart:async';
import 'dart:typed_data';
import 'dart:ui';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/app_config.dart';
import '../../../core/error/app_exception.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/sse.dart';
import '../../../core/utils/clock.dart';
import '../../../core/utils/ids.dart';
import '../../../shared/data/problem_image_store.dart';
import '../../../shared/demo/demo_content.dart';
import '../../../shared/domain/enums.dart';
import '../../../shared/domain/problem.dart';
import '../domain/capture_models.dart';
import '../domain/recognition_assembler.dart';
import '../domain/recognition_event.dart';
import '../domain/recognition_repository.dart';

part 'recognition_stream.dart';

class RemoteRecognitionRepository
    implements RecognitionRepository, RecognitionCancellation {
  RemoteRecognitionRepository(
    this._dio,
    this._images, {
    this.clock = const Clock(),
  });

  final Clock clock;

  final Dio _dio;
  final ProblemImageStore _images;
  final _log = AppLogger.get('recognition');
  final _pending = <CancelToken>{};

  @override
  void cancelRecognition() {
    for (final token in _pending.toList()) {
      token.cancel();
    }
  }

  @override
  Future<RecognitionResult> recognize(
    ProcessedImage image, {
    CaptureMode mode = CaptureMode.single,
    Grade? grade,
    TextbookEdition? textbook,
    String? sampleProblemId,
  }) async {
    final token = CancelToken();
    _pending.add(token);
    try {
      return await _recognize(
        image,
        mode: mode,
        grade: grade,
        textbook: textbook,
        sampleProblemId: sampleProblemId,
        token: token,
      );
    } finally {
      _pending.remove(token);
    }
  }

  Future<RecognitionResult> _recognize(
    ProcessedImage image, {
    CaptureMode mode = CaptureMode.single,
    Grade? grade,
    TextbookEdition? textbook,
    String? sampleProblemId,
    CancelToken? token,
  }) async {
    try {
      if (token?.isCancelled ?? false) {
        throw const CancelledException('cancelled');
      }
      final response = await _dio.post<Map<String, dynamic>>(
        '/v1/recognitions',
        cancelToken: token,
        options: Options(
          receiveTimeout: mode == CaptureMode.page
              ? const Duration(seconds: 90)
              : const Duration(seconds: 45),
        ),
        data: FormData.fromMap({
          'mode': mode.name,
          if (grade != null) 'grade': grade.name,
          if (textbook != null) 'textbook': textbook.name,
          'image': MultipartFile.fromBytes(
            image.bytes,
            filename: 'problem.jpg',
            contentType: DioMediaType('image', 'jpeg'),
          ),
        }),
      );
      final data = response.data ?? const <String, dynamic>{};
      final problems = <RecognizedProblem>[];
      for (final json
          in (data['problems'] as List<dynamic>? ?? const [])
              .cast<Map<String, dynamic>>()) {
        final problem = Problem.fromJson(json);
        problems.add(
          _recognized(
            problem.copyWith(
              figures: await _downloadFigures(problem.figures, token: token),
            ),
            json['recognition'] as Map<String, dynamic>?,
          ),
        );
      }
      if (problems.isEmpty) {
        throw const RecognitionFailedException('no problem in image');
      }
      return RecognitionResult(
        problems: problems,
        page: await _downloadPage(
          data['page'] as Map<String, dynamic>?,
          token: token,
        ),
      );
    } catch (error) {
      throw AppException.from(error);
    }
  }

  @override
  Stream<RecognitionEvent> recognizePage(
    ProcessedImage image, {
    Grade? grade,
    TextbookEdition textbook = TextbookEdition.pep,
  }) => _remotePageEvents(this, image, grade: grade, textbook: textbook);

  @override
  Future<RecognizedPage?> downloadPage(RecognitionPageRef page) async {
    final token = CancelToken();
    _pending.add(token);
    try {
      return RecognizedPage(
        bytes: await _download(page.url, token: token),
        width: page.width,
        height: page.height,
      );
    } catch (error) {
      throw AppException.from(error);
    } finally {
      _pending.remove(token);
    }
  }

  RecognizedProblem _recognized(Problem problem, Map<String, dynamic>? info) {
    final region = info?['region'] as Map<String, dynamic>?;
    return RecognizedProblem(
      problem,
      label: info?['label'] as String?,
      section: info?['section'] as String?,
      region: region == null
          ? null
          : Rect.fromLTWH(
              (region['x'] as num).toDouble(),
              (region['y'] as num).toDouble(),
              (region['width'] as num).toDouble(),
              (region['height'] as num).toDouble(),
            ),
      confidence: (info?['confidence'] as num?)?.toDouble() ?? 1,
    );
  }

  Future<List<ProblemFigure>> _downloadFigures(
    List<ProblemFigure> figures, {
    CancelToken? token,
  }) async {
    final result = <ProblemFigure>[];
    for (final figure in figures) {
      final url = figure.url;
      if (url == null) continue;
      try {
        final bytes = await _download(url, token: token);
        result.add(figure.copyWith(localPath: await _images.save(bytes)));
      } on DioException catch (e) {
        _log.warning('figure download failed: ${e.type}');
        result.add(figure);
      }
    }
    return result;
  }

  Future<RecognizedPage?> _downloadPage(
    Map<String, dynamic>? page, {
    CancelToken? token,
  }) async {
    final url = page?['url'] as String?;
    if (page == null || url == null) return null;
    try {
      return RecognizedPage(
        bytes: await _download(url, token: token),
        width: (page['width'] as num).toInt(),
        height: (page['height'] as num).toInt(),
      );
    } on DioException catch (e) {
      _log.warning('page download failed: ${e.type}');
      return null;
    }
  }

  Future<Uint8List> _download(String url, {CancelToken? token}) async {
    if (token?.isCancelled ?? false) {
      throw const CancelledException('cancelled');
    }
    final response = await _dio.get<List<int>>(
      url,
      cancelToken: token,
      options: Options(responseType: ResponseType.bytes),
    );
    return Uint8List.fromList(response.data ?? const []);
  }
}

class MockRecognitionRepository
    with RecognitionEventsFromResult
    implements RecognitionRepository {
  MockRecognitionRepository(
    this._loadDemo, {
    this.latency = const Duration(milliseconds: 1200),
    this.problemGap = Duration.zero,
    this.regionsDelay = Duration.zero,
    this.script = const MockRecognitionScript(),
    this.delay,
  });

  final Future<DemoContent> Function() _loadDemo;
  final Duration latency;
  final Duration problemGap;
  final Duration regionsDelay;
  final MockRecognitionScript script;
  final Future<void> Function(Duration)? delay;

  Future<void> _pause(Duration duration) async {
    if (duration == Duration.zero) return;
    await (delay?.call(duration) ?? Future<void>.delayed(duration));
  }

  int _next = 0;

  @override
  Future<RecognitionResult> recognize(
    ProcessedImage image, {
    CaptureMode mode = CaptureMode.single,
    Grade? grade,
    TextbookEdition? textbook,
    String? sampleProblemId,
  }) async {
    await _pause(latency);
    final demo = await _loadDemo();
    if (mode == CaptureMode.page) {
      final count = demo.problems.length;
      return RecognitionResult(
        problems: [
          for (var i = 0; i < count; i++)
            RecognizedProblem(
              demo.problems[i].problem.copyWith(bankHit: true),
              label: '${i + 1}',
              region: Rect.fromLTWH(
                0.06,
                0.05 + i * 0.9 / count,
                0.88,
                0.8 / count,
              ),
            ),
        ],
      );
    }
    final matched = sampleProblemId == null ? null : demo.byId(sampleProblemId);
    final chosen = matched ?? demo.problems[_next++ % demo.problems.length];
    return RecognitionResult(
      problems: [RecognizedProblem(chosen.problem.copyWith(bankHit: true))],
    );
  }

  @override
  Stream<RecognitionEvent> recognizePage(
    ProcessedImage image, {
    Grade? grade,
    TextbookEdition textbook = TextbookEdition.pep,
  }) => _mockPageEvents(this, image, grade: grade, textbook: textbook);
}

final recognitionRepositoryProvider = Provider<RecognitionRepository>((ref) {
  return switch (ref.watch(serviceModeProvider)) {
    ServiceMode.mock => MockRecognitionRepository(
      () => ref.read(demoContentProvider.future),
    ),
    ServiceMode.remote => RemoteRecognitionRepository(
      ref.watch(dioProvider),
      ref.watch(problemImageStoreProvider),
      clock: ref.watch(clockProvider),
    ),
  };
});
