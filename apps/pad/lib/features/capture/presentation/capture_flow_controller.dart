import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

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

  /// 照片准备好了、框好了，等着矫正（框题页在这个阶段）。
  ready,
  processing,
  recognizing,
  recognized,
  failed,
}

/// 拍题流程（相机 → 拍题讲题页；只有「按单题重新框」会经过框题页）跨页面共享的状态。
///
/// 没用 freezed：里面有大块图片字节，按值比较代价太高，这里按引用比较即可。
class CaptureFlowState {
  const CaptureFlowState({
    this.stage = CaptureStage.idle,
    this.mode = CaptureMode.page,
    this.source,
    this.prepared,
    this.quad,
    this.processed,
    this.recognized = const [],
    this.page,
    this.sampleProblemId,
    this.error,
  });

  final CaptureStage stage;
  final CaptureMode mode;
  final CaptureSource? source;
  final PreparedImage? prepared;
  final Quad? quad;

  /// 矫正、压缩后的上传图，和同尺寸显示图。
  final ProcessedImage? processed;
  final List<RecognizedProblem> recognized;

  /// 网关矫正后的整页（整页模式）。有它时各题的位置相对于它。
  final RecognizedPage? page;
  final String? sampleProblemId;
  final AppException? error;

  List<Problem> get problems => [for (final r in recognized) r.problem];

  /// 裁题用的整页：有网关矫正图时以它为准（题的位置相对于它），否则用上传图。
  Uint8List? get pageBytes => page?.bytes ?? processed?.bytes;

  /// 讲题页显示的滤镜图，始终与当前题框使用同一张底图的坐标。
  Uint8List? get displayPageBytes {
    final page = this.page;
    if (page != null) return page.displayBytes ?? page.bytes;
    return processed?.displayBytes ?? processed?.bytes;
  }

  Size? get pageSize {
    final page = this.page;
    if (page != null) {
      return Size(page.width.toDouble(), page.height.toDouble());
    }
    final processed = this.processed;
    if (processed != null) {
      return Size(processed.width.toDouble(), processed.height.toDouble());
    }
    return null;
  }

  /// 相机、相册的照片质量不合格（糊、暗、过曝）：拍题讲题页顶上提示重拍。
  /// 手写、示例题目不查。
  ImageQuality? get poorQuality {
    final quality = processed?.quality;
    final checked =
        source == CaptureSource.camera || source == CaptureSource.gallery;
    return checked && quality != null && !quality.acceptable ? quality : null;
  }

  bool get busy =>
      stage == CaptureStage.preparing ||
      stage == CaptureStage.processing ||
      stage == CaptureStage.recognizing;

  /// 照片是相机拍的或相册选的：拍题讲题页有「重拍」。手写、示例题目没有照片可重拍。
  bool get canRetake =>
      source == CaptureSource.camera || source == CaptureSource.gallery;

  CaptureFlowState copyWith({
    CaptureStage? stage,
    CaptureMode? mode,
    Quad? quad,
    PreparedImage? prepared,
    ProcessedImage? processed,
    List<RecognizedProblem>? recognized,
    RecognizedPage? page,
    AppException? error,
  }) {
    return CaptureFlowState(
      stage: stage ?? this.stage,
      mode: mode ?? this.mode,
      source: source,
      prepared: prepared ?? this.prepared,
      quad: quad ?? this.quad,
      processed: processed ?? this.processed,
      recognized: recognized ?? this.recognized,
      page: page ?? this.page,
      sampleProblemId: sampleProblemId,
      error: error,
    );
  }
}

final captureFlowProvider =
    NotifierProvider<CaptureFlowController, CaptureFlowState>(
      CaptureFlowController.new,
    );

/// 这台设备相机的焦距：焦距 ÷ 照片长边（和分辨率无关），从最近一张相机照片的 EXIF 读出
/// （[CaptureFlowController.begin]）。相机页从取景帧算扫描动画时没有 EXIF，用它算纸张真实的
/// 宽高比（capture.md「自动扫描」）。只记在内存里：App 每次启动后拍完第一张才有。
final cameraFocalProvider = NotifierProvider<CameraFocal, double?>(
  CameraFocal.new,
);

class CameraFocal extends Notifier<double?> {
  @override
  double? build() => null;

  void remember(double ratio) => state = ratio;
}

class CaptureFlowController extends Notifier<CaptureFlowState> {
  final _log = AppLogger.get('capture');

  /// 每次重新开始（拍了新的一张、重拍、reset）加一：上一张照片还在途中的矫正、识别、裁图
  /// 回来时对不上了，结果丢掉，不能写到新的流程里。
  int _generation = 0;
  PreparedImageSource? _source;
  var _sourceEpoch = 0;
  var _sourceUsers = 0;

  @override
  CaptureFlowState build() {
    ref.onDispose(() {
      _source?.dispose();
      _source = null;
    });
    return const CaptureFlowState();
  }

  /// 讲题页和重新框题页持有同一份源图。页面替换时允许两者交接，最后一页离开后释放。
  VoidCallback retainSource() {
    final epoch = _sourceEpoch;
    _sourceUsers++;
    var released = false;
    return () {
      if (released) return;
      released = true;
      if (epoch != _sourceEpoch) return;
      _sourceUsers--;
      Future<void>.delayed(Duration.zero, () {
        if (ref.mounted && epoch == _sourceEpoch && _sourceUsers == 0) reset();
      });
    };
  }

  Analytics get _analytics => ref.read(analyticsProvider);

  bool _current(int generation) => ref.mounted && generation == _generation;

  /// 重新开始拍题。
  void reset() {
    _generation++;
    _source?.dispose();
    _source = null;
    _sourceEpoch++;
    _sourceUsers = 0;
    state = const CaptureFlowState();
  }

  /// 拍了一张照片（相机、相册、手写、演示图片）：找纸张四角 → 矫正 → 开始识别（capture.md「拍题流程」）。
  ///
  /// 返回 true 表示矫正好了，可以进拍题讲题页；识别在后台继续，进度和结果由页面看 [state]。
  /// 找边、矫正失败返回 false，错误在 [CaptureFlowState.error]。
  ///
  /// 拍照、相册导入按整页处理：自动找纸张四角，找不到时用相机预览里最后一次找到的位置
  /// [live]，再找不到就整张照片。手写和示例题目是单题，整张图就是这一页。
  ///
  /// 整页矫正的同时把纸转正（capture.md「整页方向」）：[turns] 是相机页的扫描动画已经判断好的
  /// 顺时针转几个 90°（矫正出来的页要和动画的最后一帧一致）；null 就在矫正时按纸上的字判断
  /// （相册导入、开着"减少动态效果"）。
  Future<bool> begin(
    Uint8List raw,
    CaptureSource source, {
    String? sampleProblemId,
    LiveDocument? live,
    int? turns,
  }) async {
    final generation = ++_generation;
    _source?.dispose();
    _source = null;
    _sourceEpoch++;
    _sourceUsers = 0;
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
    final pipeline = ref.read(imagePipelineProvider);
    try {
      final prepared = await pipeline.prepare(
        raw,
        detectDocument: mode == CaptureMode.page,
      );
      if (!_current(generation)) {
        prepared.source.dispose();
        return false;
      }
      _source = prepared.source;
      final focal = prepared.focalLength;
      if (source == CaptureSource.camera && focal != null) {
        ref
            .read(cameraFocalProvider.notifier)
            .remember(focal / math.max(prepared.width, prepared.height));
      }
      final detected =
          prepared.document ??
          (live != null && live.fits(prepared.aspectRatio) ? live.quad : null);
      state = state.copyWith(
        stage: CaptureStage.ready,
        prepared: prepared,
        quad: detected ?? Quad.inset(horizontal: 0, vertical: 0),
      );
      if (mode == CaptureMode.page) {
        _analytics.track('document_detect', {
          'found': prepared.document != null,
          'duration_ms': prepared.detectMilliseconds,
          // 拍照时预览里已经标出了纸张；found 为 false 而这里为 true 时用的是预览里的位置
          'live_hint': live != null,
        });
      }
    } catch (error, stack) {
      _log.warning('prepare failed', error, stack);
      if (_current(generation)) {
        state = state.copyWith(
          stage: CaptureStage.failed,
          error: AppException.from(error),
        );
      }
      return false;
    }
    return _processAndRecognize(generation, turns: turns);
  }

  /// 框题页（按单题重新框）确认：矫正，识别在后台开始。返回 true 可以进拍题讲题页。
  Future<bool> submitCrop() => _processAndRecognize(_generation);

  /// 矫正 + 质量检查，然后（不等结果）开始识别。
  Future<bool> _processAndRecognize(int generation, {int? turns}) async {
    final prepared = state.prepared;
    final quad = state.quad;
    if (prepared == null || quad == null) return false;
    final pipeline = ref.read(imagePipelineProvider);
    // 重新开始：上一次矫正、识别的结果（按单题重新框之后）不能留着
    state = CaptureFlowState(
      stage: CaptureStage.processing,
      mode: state.mode,
      source: state.source,
      prepared: prepared,
      quad: quad,
      sampleProblemId: state.sampleProblemId,
    );
    try {
      final page = state.mode == CaptureMode.page;
      final processed = await pipeline.process(
        prepared,
        quad,
        // 整页交给网关做弯曲矫正，设备端不做增强，免得影响网关的处理
        enhance:
            state.mode == CaptureMode.single &&
            state.source != CaptureSource.handwriting,
        filterDisplay: page,
        // 整页在设备端就转正（单题、手写不转）
        orient: page,
        turns: page ? turns : null,
      );
      if (!_current(generation)) return false;
      state = state.copyWith(stage: CaptureStage.ready, processed: processed);
      final q = processed.quality;
      if (!q.acceptable) {
        _analytics.track('quality_warning', {
          'blurry': q.isBlurry,
          'dark': q.isDark,
          'overexposed': q.isOverexposed,
        });
      }
    } catch (error, stack) {
      _log.warning('process failed', error, stack);
      if (_current(generation)) {
        state = state.copyWith(
          stage: CaptureStage.failed,
          error: AppException.from(error),
        );
      }
      return false;
    }
    unawaited(recognize());
    return true;
  }

  void updateQuad(Quad quad) => state = state.copyWith(quad: quad);

  Future<void> rotate() async {
    final prepared = state.prepared;
    final quad = state.quad;
    if (prepared == null || quad == null || state.busy) return;
    final generation = _generation;
    final pipeline = ref.read(imagePipelineProvider);
    state = state.copyWith(stage: CaptureStage.preparing);
    try {
      final rotated = await pipeline.rotateClockwise(prepared);
      if (!_current(generation)) return;
      state = state.copyWith(
        stage: CaptureStage.ready,
        prepared: rotated,
        quad: quad.rotatedClockwise(),
      );
    } catch (error, stack) {
      _log.warning('rotate failed', error, stack);
      if (_current(generation)) {
        state = state.copyWith(stage: CaptureStage.ready);
      }
    }
  }

  /// 识别矫正后的这张图（拍题讲题页一打开就在进行；识别失败时「重试」再调一次）。
  Future<bool> recognize() async {
    final processed = state.processed;
    if (processed == null || state.stage == CaptureStage.recognizing) {
      return false;
    }
    final generation = _generation;
    // await 之后不能再用 ref（页面可能已关闭），依赖先取好
    final repository = ref.read(recognitionRepositoryProvider);
    final pipeline = ref.read(imagePipelineProvider);
    final images = ref.read(problemImageStoreProvider);
    final saveImages = ref.read(preferencesProvider).saveProblemImages;
    final grade = ref.read(currentProfileProvider)?.grade;
    final mode = state.mode;
    final sampleProblemId = state.sampleProblemId;
    state = state.copyWith(stage: CaptureStage.recognizing);
    final started = DateTime.now();
    try {
      final result = await repository.recognize(
        processed,
        mode: mode,
        grade: grade,
        sampleProblemId: sampleProblemId,
      );
      if (result.problems.isEmpty) {
        throw const RecognitionFailedException('no problem in image');
      }
      if (!_current(generation)) return false;
      var page = result.page;
      if (mode == CaptureMode.page && page != null) {
        try {
          final displayBytes = await pipeline.filterDocument(page.bytes);
          page = RecognizedPage(
            bytes: page.bytes,
            width: page.width,
            height: page.height,
            displayBytes: displayBytes,
          );
        } catch (error, stack) {
          // 显示增强失败不影响识别；保留网关图，题框仍然对齐。
          _log.warning('page display filter failed', error, stack);
        }
      }
      if (!_current(generation)) return false;
      // 单题：上传的图就是这道题；整页：学生第一次选中哪道才裁哪道（见 choose）
      final imagePath = saveImages && mode == CaptureMode.single
          ? await images.save(processed.bytes)
          : null;
      if (!_current(generation)) return false;
      state = state.copyWith(
        stage: CaptureStage.recognized,
        recognized: [
          for (final r in result.problems)
            r.withProblem(
              r.problem.copyWith(imagePath: imagePath ?? r.problem.imagePath),
            ),
        ],
        page: page,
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
      if (!_current(generation)) return false;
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

  /// 整页模式第一次选中一道题：从整页裁出这道题的图，错题本保存、复习时看；只裁一次。
  /// 返回带上图片路径的这道题（不用裁、裁失败时原样返回）。
  Future<RecognizedProblem?> choose(int index) async {
    if (index < 0 || index >= state.recognized.length) return null;
    final chosen = state.recognized[index];
    final pageBytes = state.pageBytes;
    final region = chosen.region;
    final saveImages = ref.read(preferencesProvider).saveProblemImages;
    if (state.mode != CaptureMode.page ||
        !saveImages ||
        pageBytes == null ||
        region == null ||
        chosen.problem.imagePath != null) {
      return chosen;
    }
    final generation = _generation;
    final pipeline = ref.read(imagePipelineProvider);
    final images = ref.read(problemImageStoreProvider);
    try {
      final cropped = await pipeline.cropRegion(pageBytes, region);
      final imagePath = await images.save(cropped);
      if (!_current(generation)) return chosen;
      // 裁图的时候学生可能改了题干：在最新的这道题上带上图片路径
      final latest = state.recognized[index];
      final updated = latest.withProblem(
        latest.problem.copyWith(imagePath: imagePath),
      );
      state = state.copyWith(
        recognized: [...state.recognized]..[index] = updated,
      );
      return updated;
    } catch (error, stack) {
      // 裁图失败不影响讲题：没有题目图片而已
      _log.warning('crop failed', error, stack);
      return chosen;
    }
  }

  /// 整页切错了：用同一张照片改成单题模式重新框（capture.md「按单题重新框」）。
  ///
  /// 原来的识别结果先留着：框题页盖上来的过渡里拍题讲题页还在下面，不能闪成空的；
  /// 框题页确认（[submitCrop]）时才整个换掉。
  void recropAsSingle() {
    if (state.prepared == null) return;
    _generation++;
    state = state.copyWith(
      stage: CaptureStage.ready,
      mode: CaptureMode.single,
      quad: Quad.inset(),
    );
    _analytics.track('page_recrop_single', {});
  }

  /// 学生修改识别出的第 [index] 道题的题干。
  void editStem(int index, String stem) {
    if (index < 0 || index >= state.recognized.length) return;
    final current = state.recognized[index];
    state = state.copyWith(
      recognized: [...state.recognized]
        ..[index] = current.withProblem(current.problem.copyWith(stem: stem)),
    );
    _analytics.track('confirm_edit', {'chars': stem.length});
  }
}
