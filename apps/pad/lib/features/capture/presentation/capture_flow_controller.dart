import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/analytics/analytics.dart';
import '../../../core/error/app_exception.dart';
import '../../../core/logging/app_logger.dart';
import '../../../shared/data/problem_image_store.dart';
import '../../../shared/data/settings_providers.dart';
import '../../../shared/domain/problem.dart';
import '../data/image_pipeline.dart';
import '../data/recognition_repositories.dart';
import '../domain/capture_models.dart';

enum CaptureStage {
  idle,
  preparing,
  ready,
  processing,
  recognizing,
  recognized,
  failed,
}

/// 拍题流程（相机 → 框题 → 确认）跨多个页面共享的状态。
///
/// 没用 freezed：里面有大块图片字节，按值比较代价太高，这里按引用比较即可。
class CaptureFlowState {
  const CaptureFlowState({
    this.stage = CaptureStage.idle,
    this.source,
    this.prepared,
    this.quad,
    this.processed,
    this.problems = const [],
    this.selectedIndex = 0,
    this.sampleProblemId,
    this.error,
  });

  final CaptureStage stage;
  final CaptureSource? source;
  final PreparedImage? prepared;
  final Quad? quad;
  final ProcessedImage? processed;
  final List<Problem> problems;
  final int selectedIndex;
  final String? sampleProblemId;
  final AppException? error;

  Problem? get selectedProblem =>
      selectedIndex < problems.length ? problems[selectedIndex] : null;

  bool get busy =>
      stage == CaptureStage.preparing ||
      stage == CaptureStage.processing ||
      stage == CaptureStage.recognizing;

  CaptureFlowState copyWith({
    CaptureStage? stage,
    PreparedImage? prepared,
    Quad? quad,
    ProcessedImage? processed,
    List<Problem>? problems,
    int? selectedIndex,
    AppException? error,
  }) {
    return CaptureFlowState(
      stage: stage ?? this.stage,
      source: source,
      prepared: prepared ?? this.prepared,
      quad: quad ?? this.quad,
      processed: processed ?? this.processed,
      problems: problems ?? this.problems,
      selectedIndex: selectedIndex ?? this.selectedIndex,
      sampleProblemId: sampleProblemId,
      error: error,
    );
  }
}

final captureFlowProvider =
    NotifierProvider<CaptureFlowController, CaptureFlowState>(
      CaptureFlowController.new,
    );

class CaptureFlowController extends Notifier<CaptureFlowState> {
  final _log = AppLogger.get('capture');

  @override
  CaptureFlowState build() => const CaptureFlowState();

  Analytics get _analytics => ref.read(analyticsProvider);

  void reset() => state = const CaptureFlowState();

  /// 载入一张原始图片（拍照、相册、手写、演示图片）。
  Future<bool> load(
    Uint8List raw,
    CaptureSource source, {
    String? sampleProblemId,
  }) async {
    state = CaptureFlowState(
      stage: CaptureStage.preparing,
      source: source,
      sampleProblemId: sampleProblemId,
    );
    _analytics.track('capture_shot', {'source': source.name});
    try {
      final prepared = await ref.read(imagePipelineProvider).prepare(raw);
      state = state.copyWith(
        stage: CaptureStage.ready,
        prepared: prepared,
        quad: source == CaptureSource.handwriting
            ? Quad.inset(horizontal: 0, vertical: 0)
            : Quad.inset(),
      );
      return true;
    } catch (error, stack) {
      _log.warning('prepare failed', error, stack);
      state = state.copyWith(
        stage: CaptureStage.failed,
        error: AppException.from(error),
      );
      return false;
    }
  }

  void updateQuad(Quad quad) => state = state.copyWith(quad: quad);

  Future<void> rotate() async {
    final prepared = state.prepared;
    final quad = state.quad;
    if (prepared == null || quad == null || state.busy) return;
    state = state.copyWith(stage: CaptureStage.preparing);
    try {
      final rotated = await ref
          .read(imagePipelineProvider)
          .rotateClockwise(prepared);
      state = state.copyWith(
        stage: CaptureStage.ready,
        prepared: rotated,
        quad: quad.rotatedClockwise(),
      );
    } catch (error, stack) {
      _log.warning('rotate failed', error, stack);
      state = state.copyWith(stage: CaptureStage.ready);
    }
  }

  /// 透视矫正 + 质量检查。返回的质量报告由页面决定是否提示重拍。
  Future<ImageQuality?> process() async {
    final prepared = state.prepared;
    final quad = state.quad;
    if (prepared == null || quad == null) return null;
    state = state.copyWith(stage: CaptureStage.processing);
    try {
      final processed = await ref
          .read(imagePipelineProvider)
          .process(
            prepared,
            quad,
            enhance: state.source != CaptureSource.handwriting,
          );
      state = state.copyWith(stage: CaptureStage.ready, processed: processed);
      final q = processed.quality;
      if (!q.acceptable) {
        _analytics.track('quality_warning', {
          'blurry': q.isBlurry,
          'dark': q.isDark,
          'overexposed': q.isOverexposed,
        });
      }
      return q;
    } catch (error, stack) {
      _log.warning('process failed', error, stack);
      state = state.copyWith(
        stage: CaptureStage.failed,
        error: AppException.from(error),
      );
      return null;
    }
  }

  Future<bool> recognize() async {
    final processed = state.processed;
    if (processed == null) return false;
    state = state.copyWith(stage: CaptureStage.recognizing);
    final started = DateTime.now();
    try {
      final result = await ref
          .read(recognitionRepositoryProvider)
          .recognize(processed, sampleProblemId: state.sampleProblemId);
      String? imagePath;
      if (ref.read(preferencesProvider).saveProblemImages) {
        imagePath = await ref
            .read(problemImageStoreProvider)
            .save(processed.bytes);
      }
      state = state.copyWith(
        stage: CaptureStage.recognized,
        problems: [
          for (final p in result.problems)
            p.copyWith(imagePath: imagePath ?? p.imagePath),
        ],
        selectedIndex: 0,
      );
      _analytics.track('recognition_result', {
        'success': true,
        'duration_ms': DateTime.now().difference(started).inMilliseconds,
        'problem_count': result.problems.length,
        'bank_hit': result.problems.any((p) => p.bankHit),
      });
      return true;
    } catch (error, stack) {
      _log.warning('recognition failed', error, stack);
      _analytics.track('recognition_result', {'success': false});
      state = state.copyWith(
        stage: CaptureStage.failed,
        error: AppException.from(error),
      );
      return false;
    }
  }

  void select(int index) => state = state.copyWith(selectedIndex: index);

  /// 学生修改识别出的题干。
  void editSelectedStem(String stem) {
    final problem = state.selectedProblem;
    if (problem == null) return;
    final problems = [...state.problems];
    problems[state.selectedIndex] = problem.copyWith(stem: stem);
    state = state.copyWith(problems: problems);
    _analytics.track('confirm_edit', {'chars': stem.length});
  }
}
