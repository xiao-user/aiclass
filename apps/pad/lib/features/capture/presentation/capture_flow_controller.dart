import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/analytics/analytics.dart';
import '../../../core/error/app_exception.dart';
import '../../../core/logging/app_logger.dart';
import '../../../shared/data/problem_image_store.dart';
import '../../../shared/data/profile_repository.dart';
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

/// 拍题流程（相机 → 框题 →〔整页：选题〕→ 确认）跨多个页面共享的状态。
///
/// 没用 freezed：里面有大块图片字节，按值比较代价太高，这里按引用比较即可。
class CaptureFlowState {
  const CaptureFlowState({
    this.stage = CaptureStage.idle,
    this.mode = CaptureMode.page,
    this.source,
    this.prepared,
    this.quad,
    this.autoFramed = false,
    this.processed,
    this.recognized = const [],
    this.page,
    this.preview,
    this.selectedIndex = 0,
    this.sampleProblemId,
    this.error,
  });

  final CaptureStage stage;
  final CaptureMode mode;
  final CaptureSource? source;
  final PreparedImage? prepared;
  final Quad? quad;

  /// 框选来自自动找边（框题页据此提示"已自动框出整页"）。
  final bool autoFramed;
  final ProcessedImage? processed;
  final List<RecognizedProblem> recognized;

  /// 网关矫正后的整页（整页模式）。
  final RecognizedPage? page;

  /// 确认页左侧显示的图：整页模式下是选中的这道题裁出来的图，否则为 null（用上传的图）。
  final Uint8List? preview;
  final int selectedIndex;
  final String? sampleProblemId;
  final AppException? error;

  List<Problem> get problems => [for (final r in recognized) r.problem];

  RecognizedProblem? get selected =>
      selectedIndex < recognized.length ? recognized[selectedIndex] : null;

  Problem? get selectedProblem => selected?.problem;

  /// 选题页上显示的整页：优先用网关矫正后的，否则用上传的那张。
  Uint8List? get pageBytes => page?.bytes ?? processed?.bytes;

  bool get busy =>
      stage == CaptureStage.preparing ||
      stage == CaptureStage.processing ||
      stage == CaptureStage.recognizing;

  CaptureFlowState copyWith({
    CaptureStage? stage,
    CaptureMode? mode,
    PreparedImage? prepared,
    Quad? quad,
    bool? autoFramed,
    ProcessedImage? processed,
    List<RecognizedProblem>? recognized,
    RecognizedPage? page,
    Uint8List? preview,
    int? selectedIndex,
    AppException? error,
  }) {
    return CaptureFlowState(
      stage: stage ?? this.stage,
      mode: mode ?? this.mode,
      source: source,
      prepared: prepared ?? this.prepared,
      quad: quad ?? this.quad,
      autoFramed: autoFramed ?? this.autoFramed,
      processed: processed ?? this.processed,
      recognized: recognized ?? this.recognized,
      page: page ?? this.page,
      preview: preview ?? this.preview,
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

  /// 重新开始拍题。
  void reset() => state = const CaptureFlowState();

  /// 载入一张原始图片（拍照、相册、手写、演示图片）。
  ///
  /// 拍照、相册导入按整页处理（capture.md「入口与模式」）：自动找纸张四角，找不到时
  /// 用相机预览里最后一次找到的位置 [live]。手写和示例题目是单题。
  Future<bool> load(
    Uint8List raw,
    CaptureSource source, {
    String? sampleProblemId,
    LiveDocument? live,
  }) async {
    final mode = switch (source) {
      CaptureSource.handwriting || CaptureSource.sample => CaptureMode.single,
      CaptureSource.camera || CaptureSource.gallery => CaptureMode.page,
    };
    state = CaptureFlowState(
      stage: CaptureStage.preparing,
      mode: mode,
      source: source,
      sampleProblemId: sampleProblemId,
    );
    _analytics.track('capture_shot', {
      'source': source.name,
      'mode': mode.name,
    });
    try {
      final prepared = await ref
          .read(imagePipelineProvider)
          .prepare(raw, detectDocument: mode == CaptureMode.page);
      final detected =
          prepared.document ??
          (live != null && live.fits(prepared.aspectRatio) ? live.quad : null);
      state = state.copyWith(
        stage: CaptureStage.ready,
        prepared: prepared,
        quad: switch ((source, mode)) {
          (CaptureSource.handwriting, _) => Quad.inset(
            horizontal: 0,
            vertical: 0,
          ),
          (_, CaptureMode.page) =>
            detected ?? Quad.inset(horizontal: 0, vertical: 0),
          _ => Quad.inset(),
        },
        autoFramed: detected != null,
      );
      if (mode == CaptureMode.page) {
        _analytics.track('document_detect', {
          'found': prepared.document != null,
          'duration_ms': prepared.detectMilliseconds,
          // 拍照时预览里已经标出了纸张；found 为 false 而这里为 true 时用的是预览里的位置
          'live_hint': live != null,
        });
      }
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

  void updateQuad(Quad quad) =>
      state = state.copyWith(quad: quad, autoFramed: false);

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
            // 整页交给网关做方向和弯曲矫正，设备端不做增强，免得影响网关的处理
            enhance:
                state.mode == CaptureMode.single &&
                state.source != CaptureSource.handwriting,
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
    // await 之后不能再用 ref（页面可能已关闭），依赖先取好
    final repository = ref.read(recognitionRepositoryProvider);
    final images = ref.read(problemImageStoreProvider);
    final saveImages = ref.read(preferencesProvider).saveProblemImages;
    final grade = ref.read(currentProfileProvider)?.grade;
    final mode = state.mode;
    state = state.copyWith(stage: CaptureStage.recognizing);
    final started = DateTime.now();
    try {
      final result = await repository.recognize(
        processed,
        mode: mode,
        grade: grade,
        sampleProblemId: state.sampleProblemId,
      );
      // 单题：上传的图就是这道题；整页：等学生选了题再裁（见 choose）
      final imagePath = saveImages && mode == CaptureMode.single
          ? await images.save(processed.bytes)
          : null;
      state = state.copyWith(
        stage: CaptureStage.recognized,
        recognized: [
          for (final r in result.problems)
            r.withProblem(
              r.problem.copyWith(imagePath: imagePath ?? r.problem.imagePath),
            ),
        ],
        page: result.page,
        selectedIndex: 0,
      );
      _analytics.track('recognition_result', {
        'success': true,
        'mode': mode.name,
        'duration_ms': DateTime.now().difference(started).inMilliseconds,
        'problem_count': result.problems.length,
        'bank_hit': result.problems.any((p) => p.problem.bankHit),
        'needs_review': result.problems.any((p) => p.needsReview),
      });
      return true;
    } catch (error, stack) {
      _log.warning('recognition failed', error, stack);
      _analytics.track('recognition_result', {
        'success': false,
        'mode': mode.name,
      });
      state = state.copyWith(
        stage: CaptureStage.failed,
        error: AppException.from(error),
      );
      return false;
    }
  }

  void select(int index) => state = state.copyWith(selectedIndex: index);

  /// 整页模式：选中一道题，从整页裁出这道题的图（确认页显示、错题本保存）。
  Future<void> choose(int index) async {
    final chosen = index < state.recognized.length
        ? state.recognized[index]
        : null;
    final pageBytes = state.pageBytes;
    if (chosen == null) return;
    final pipeline = ref.read(imagePipelineProvider);
    final images = ref.read(problemImageStoreProvider);
    final saveImages = ref.read(preferencesProvider).saveProblemImages;
    _analytics.track('page_pick', {
      'problem_count': state.recognized.length,
      'index': index,
    });
    final region = chosen.region;
    if (pageBytes == null || region == null) {
      state = state.copyWith(selectedIndex: index);
      return;
    }
    try {
      final cropped = await pipeline.cropRegion(pageBytes, region);
      final imagePath = saveImages ? await images.save(cropped) : null;
      final recognized = [...state.recognized];
      recognized[index] = chosen.withProblem(
        chosen.problem.copyWith(imagePath: imagePath),
      );
      state = state.copyWith(
        recognized: recognized,
        selectedIndex: index,
        preview: cropped,
      );
    } catch (error, stack) {
      // 裁图失败不影响讲题：没有题目图片而已
      _log.warning('crop failed', error, stack);
      state = state.copyWith(selectedIndex: index);
    }
  }

  /// 整页切错了：用同一张照片改成单题模式重新框（capture.md「整页的上传、切题和选题」）。
  void recropAsSingle() {
    final prepared = state.prepared;
    if (prepared == null) return;
    state = CaptureFlowState(
      stage: CaptureStage.ready,
      mode: CaptureMode.single,
      source: state.source,
      prepared: prepared,
      quad: Quad.inset(),
      sampleProblemId: state.sampleProblemId,
    );
    _analytics.track('page_recrop_single', {});
  }

  /// 学生修改识别出的题干。
  void editSelectedStem(String stem) {
    final selected = state.selected;
    if (selected == null) return;
    final recognized = [...state.recognized];
    recognized[state.selectedIndex] = selected.withProblem(
      selected.problem.copyWith(stem: stem),
    );
    state = state.copyWith(recognized: recognized);
    _analytics.track('confirm_edit', {'chars': stem.length});
  }
}
