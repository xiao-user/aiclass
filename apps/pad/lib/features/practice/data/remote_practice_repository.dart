import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../../core/error/app_exception.dart';
import '../../../core/logging/app_logger.dart';
import '../../../shared/data/problem_image_store.dart';
import '../../../shared/domain/enums.dart';
import '../../../shared/domain/problem.dart';
import '../domain/practice_models.dart';
import '../domain/practice_repository.dart';

/// 调用网关的练习接口（docs/tech/ai-protocol.md 4.11）。
class RemotePracticeRepository implements PracticeRepository {
  RemotePracticeRepository(this._dio, this._images);

  final Dio _dio;
  final ProblemImageStore _images;
  final _log = AppLogger.get('practice');

  @override
  Future<List<PracticeSetPlan>> recommend(RecommendQuery query) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/v1/practice/recommend',
        data: query.toJson(),
      );
      return [
        for (final json in (response.data?['sets'] as List<dynamic>? ?? []))
          PracticeSetPlan.fromJson(json as Map<String, dynamic>),
      ];
    } catch (error) {
      throw AppException.from(error);
    }
  }

  @override
  Future<List<KpBankStat>> kpStats() async {
    try {
      final response = await _dio.get<Map<String, dynamic>>('/v1/practice/kps');
      return [
        for (final json in (response.data?['kps'] as List<dynamic>? ?? []))
          KpBankStat.fromJson(json as Map<String, dynamic>),
      ];
    } catch (error) {
      throw AppException.from(error);
    }
  }

  @override
  Future<ProblemPage> listProblems({
    required String kp,
    ProblemType? type,
    int? difficulty,
    int offset = 0,
    int limit = 30,
  }) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/v1/practice/problems',
        queryParameters: {
          'kp': kp,
          'type': ?type?.name,
          'difficulty': ?difficulty,
          'offset': offset,
          'limit': limit,
        },
      );
      final data = response.data ?? const <String, dynamic>{};
      return ProblemPage(
        total: data['total'] as int? ?? 0,
        problems: await _parse(data['problems'] as List<dynamic>? ?? const []),
      );
    } catch (error) {
      throw AppException.from(error);
    }
  }

  @override
  Future<List<Problem>> problems(List<String> ids) async {
    if (ids.isEmpty) return const [];
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/v1/practice/problems',
        data: {'ids': ids},
      );
      return await _parse(
        response.data?['problems'] as List<dynamic>? ?? const [],
      );
    } catch (error) {
      throw AppException.from(error);
    }
  }

  @override
  Future<CheckResult> check(
    String problemId,
    PlayerAnswer answer, {
    double? predicted,
    CheckContext? context,
  }) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/v1/practice/check',
        data: {
          'problemId': problemId,
          'answer': answer.toJson(),
          'predicted': ?predicted,
          ...?context?.toJson(),
        },
      );
      return CheckResult.fromJson(response.data!);
    } catch (error) {
      throw AppException.from(error);
    }
  }

  @override
  Future<AdaptiveStep> nextProblem(AdaptiveQuery query) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/v1/practice/next',
        data: query.toJson(),
      );
      return adaptiveStepFromJson(response.data ?? const {});
    } catch (error) {
      final failure = AppException.from(error);
      // 网关没开逐题推题（PRACTICE_POLICY=v1）：照旧用 recommend
      if (failure is ServerException && failure.statusCode == 404) {
        return const AdaptiveUnsupported();
      }
      throw failure;
    }
  }

  @override
  Future<GenerateStatus> generate(GenerateQuery query) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/v1/practice/generate',
        data: query.toJson(),
      );
      return GenerateStatus.fromJson(response.data ?? const {});
    } catch (error) {
      final failure = AppException.from(error);
      // 老网关没有这个接口：当作出不了题，界面退回并提示，不卡在等待页
      if (failure is ServerException && failure.statusCode == 404) {
        return const GenerateStatus(
          state: GenerateState.unavailable,
          reason: GenerateBlocker.unknown,
        );
      }
      throw failure;
    }
  }

  @override
  Future<void> report(String problemId, ProblemReportReason reason) async {
    try {
      await _dio.post<void>(
        '/v1/practice/report',
        data: {'problemId': problemId, 'reason': reason.wire},
      );
    } catch (error) {
      throw AppException.from(error);
    }
  }

  @override
  Future<PracticeHint> hint(String problemId, int level) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/v1/practice/hint',
        data: {'problemId': problemId, 'level': level},
      );
      return PracticeHint.fromJson(response.data!);
    } catch (error) {
      throw AppException.from(error);
    }
  }

  Future<List<Problem>> _parse(List<dynamic> raw) => Future.wait([
    for (final json in raw)
      _withFigures(Problem.fromJson(json as Map<String, dynamic>)),
  ]);

  /// 配图要带令牌下载，存到本地题目图片目录（按文件名缓存，不重复下载）。
  /// 下载失败不影响做题：图保留（只有地址），界面提示"配图没能加载"。
  Future<Problem> _withFigures(Problem problem) async {
    if (problem.figures.isEmpty) return problem;
    final figures = await Future.wait([
      for (final figure in problem.figures) _download(figure),
    ]);
    return problem.copyWith(figures: figures);
  }

  Future<ProblemFigure> _download(ProblemFigure figure) async {
    final url = figure.url;
    if (url == null || figure.localPath != null) return figure;
    final key = Uri.parse(url).pathSegments.last;
    try {
      final cached = await _images.cached(key);
      if (cached != null) return figure.copyWith(localPath: cached);
      final response = await _dio.get<List<int>>(
        url,
        options: Options(responseType: ResponseType.bytes),
      );
      final path = await _images.saveCached(
        key,
        Uint8List.fromList(response.data ?? const []),
      );
      return figure.copyWith(localPath: path);
    } on DioException catch (e) {
      _log.warning('figure download failed: ${e.type}');
      return figure;
    }
  }
}
