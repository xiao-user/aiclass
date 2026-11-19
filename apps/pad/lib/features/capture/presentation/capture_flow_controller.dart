import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/analytics/analytics.dart';
import '../../../core/error/app_exception.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/utils/clock.dart';
import '../../../shared/data/problem_image_store.dart';
import '../../../shared/data/profile_repository.dart';
import '../../../shared/data/settings_providers.dart';
import '../../../shared/domain/enums.dart';
import '../../../shared/domain/problem.dart';
import '../data/image_pipeline.dart';
import '../data/recognition_repositories.dart';
import '../domain/capture_models.dart';
import '../domain/recognition_assembler.dart';
import '../domain/recognition_event.dart';
import '../domain/recognition_repository.dart';

enum CaptureStreamStatus { reading, complete, interrupted }

enum CapturePageImageStatus { ready, downloading, failed }

enum CaptureStage {
  idle,
  preparing,

  ready,
  processing,
  recognizing,
  recognized,
  failed,
}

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
    this.streamStatus,
    this.pageImageStatus = CapturePageImageStatus.ready,
    this.resultEpoch = 0,
    this.retryingPage = false,
    this.profileId,
    this.grade,
    this.textbook = TextbookEdition.pep,
    this.recognitionId,
    this.lastSeq = 0,
    this.pageRevision = 0,
    this.regionsReady = false,
  });

  final CaptureStage stage;
  final CaptureMode mode;
  final CaptureSource? source;
  final PreparedImage? prepared;
  final Quad? quad;

  final ProcessedImage? processed;
  final List<RecognizedProblem> recognized;

  final RecognizedPage? page;
  final String? sampleProblemId;
  final AppException? error;
  final CaptureStreamStatus? streamStatus;
  final CapturePageImageStatus pageImageStatus;
  final int resultEpoch;
  final bool retryingPage;
  final String? profileId;
  final Grade? grade;
  final TextbookEdition textbook;
  final String? recognitionId;
  final int lastSeq;
  final int pageRevision;
  final bool regionsReady;
  int get interruptedCount =>
      streamStatus == CaptureStreamStatus.interrupted ? recognized.length : 0;

  List<Problem> get problems => [for (final r in recognized) r.problem];

  Uint8List? get pageBytes => page?.bytes ?? processed?.bytes;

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
    CaptureStreamStatus? streamStatus,
    CapturePageImageStatus? pageImageStatus,
    int? resultEpoch,
    bool? retryingPage,
    String? recognitionId,
    int? lastSeq,
    int? pageRevision,
    bool? regionsReady,
    bool clearPage = false,
    bool clearStream = false,
  }) {
    return CaptureFlowState(
      stage: stage ?? this.stage,
      mode: mode ?? this.mode,
      source: source,
      prepared: prepared ?? this.prepared,
      quad: quad ?? this.quad,
      processed: processed ?? this.processed,
      recognized: recognized ?? this.recognized,
      page: clearPage ? null : page ?? this.page,
      sampleProblemId: sampleProblemId,
      error: error,
      streamStatus: clearStream ? null : streamStatus ?? this.streamStatus,
      pageImageStatus: pageImageStatus ?? this.pageImageStatus,
      resultEpoch: resultEpoch ?? this.resultEpoch,
      retryingPage: retryingPage ?? this.retryingPage,
      profileId: profileId,
      grade: grade,
      textbook: textbook,
      recognitionId: recognitionId ?? this.recognitionId,
      lastSeq: lastSeq ?? this.lastSeq,
      pageRevision: pageRevision ?? this.pageRevision,
      regionsReady: regionsReady ?? this.regionsReady,
    );
  }
}

final captureFlowProvider =
    NotifierProvider<CaptureFlowController, CaptureFlowState>(
      CaptureFlowController.new,
    );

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

  int _generation = 0;
  PreparedImageSource? _source;
  var _sourceEpoch = 0;
  var _sourceUsers = 0;
  final _work = _CaptureWork();
  bool _firstPageAttempt = true;
  RecognitionAssembler? _assembler;
  RecognizedPage? _readyPage;
  final _chosen = <int>{};
  final _crops = <int, Future<RecognizedProblem?>>{};
  bool _requestRunning = false;

  @override
  CaptureFlowState build() {
    final work = _work;
    ref.listen(
      currentProfileProvider.select((p) => (p?.id, p?.grade, p?.textbook)),
      (previous, next) {
        if (previous != next) reset();
      },
    );
    ref.onDispose(() {
      work.cancel();
      _source?.dispose();
      _source = null;
    });
    return const CaptureFlowState();
  }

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

  void _cancelWork() {
    _work.cancel();
    _requestRunning = false;
    _assembler = null;
    _readyPage = null;
    _chosen.clear();
    _crops.clear();
  }

  void reset() {
    _cancelWork();
    _generation++;
    _source?.dispose();
    _source = null;
    _sourceEpoch++;
    _sourceUsers = 0;
    state = const CaptureFlowState();
  }

  Future<bool> begin(
    Uint8List raw,
    CaptureSource source, {
    String? sampleProblemId,
    LiveDocument? live,
    int? turns,
  }) async {
    _cancelWork();
    final generation = ++_generation;
    final profile = ref.read(currentProfileProvider);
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
      profileId: profile?.id,
      grade: profile?.grade,
      textbook: profile?.textbook ?? TextbookEdition.pep,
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

  Future<bool> submitCrop() => _processAndRecognize(_generation);

  Future<bool> _processAndRecognize(int generation, {int? turns}) async {
    final prepared = state.prepared;
    final quad = state.quad;
    if (prepared == null || quad == null) return false;
    final pipeline = ref.read(imagePipelineProvider);
    _cancelWork();
    _firstPageAttempt = true;
    state = CaptureFlowState(
      stage: CaptureStage.processing,
      mode: state.mode,
      source: state.source,
      prepared: prepared,
      quad: quad,
      sampleProblemId: state.sampleProblemId,
      profileId: state.profileId,
      grade: state.grade,
      textbook: state.textbook,
    );
    try {
      final page = state.mode == CaptureMode.page;
      final processed = await pipeline.process(
        prepared,
        quad,
        enhance:
            state.mode == CaptureMode.single &&
            state.source != CaptureSource.handwriting,
        filterDisplay: page,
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

  Future<bool> recognize() async {
    final processed = state.processed;
    if (processed == null || _requestRunning || state.retryingPage) {
      return false;
    }
    _cancelWork();
    final generation = ++_generation;
    final repository = ref.read(recognitionRepositoryProvider);
    _work.cancelRepository = repository is RecognitionCancellation
        ? (repository as RecognitionCancellation).cancelRecognition
        : null;
    final pipeline = ref.read(imagePipelineProvider);
    final images = ref.read(problemImageStoreProvider);
    final saveImages = ref.read(preferencesProvider).saveProblemImages;
    final analytics = _analytics;
    final clock = ref.read(clockProvider);
    final initial = state;
    final streamed =
        initial.mode == CaptureMode.page &&
        initial.canRetake &&
        _firstPageAttempt;
    _firstPageAttempt = false;
    _requestRunning = true;
    final started = clock.now();
    state = state.copyWith(
      stage: CaptureStage.recognizing,
      clearStream: !streamed,
      streamStatus: streamed ? CaptureStreamStatus.reading : null,
    );
    if (streamed) {
      return _readPage(
        repository,
        pipeline,
        analytics,
        clock,
        started,
        processed,
        generation,
      );
    }
    try {
      final result = await repository.recognize(
        processed,
        mode: initial.mode,
        grade: initial.grade,
        textbook: initial.textbook,
        sampleProblemId: initial.sampleProblemId,
      );
      if (!_current(generation)) return false;
      if (result.problems.isEmpty) {
        throw const RecognitionFailedException('no problem in image');
      }
      final page = initial.mode == CaptureMode.page
          ? await _filterPage(result.page, pipeline)
          : result.page;
      if (!_current(generation)) return false;
      final imagePath = saveImages && initial.mode == CaptureMode.single
          ? await images.save(processed.bytes)
          : null;
      if (!_current(generation)) return false;
      _requestRunning = false;
      state = state.copyWith(
        stage: CaptureStage.recognized,
        clearStream: true,
        pageImageStatus: CapturePageImageStatus.ready,
        clearPage: page == null,
        recognized: [
          for (final r in result.problems)
            r.withProblem(
              r.problem.copyWith(imagePath: imagePath ?? r.problem.imagePath),
            ),
        ],
        page: page,
      );
      _trackResult(analytics, clock, started, success: true);
      return true;
    } catch (error, stack) {
      _log.warning('recognition failed', error, stack);
      if (!_current(generation)) return false;
      _requestRunning = false;
      _trackResult(analytics, clock, started, success: false);
      state = state.copyWith(
        stage: CaptureStage.failed,
        error: AppException.from(error),
      );
      return false;
    }
  }

  Future<RecognizedPage?> _filterPage(
    RecognizedPage? page,
    ImagePipeline pipeline,
  ) async {
    if (page == null) return null;
    try {
      final display = await pipeline.filterDocument(page.bytes);
      return RecognizedPage(
        bytes: page.bytes,
        width: page.width,
        height: page.height,
        displayBytes: display,
      );
    } catch (error, stack) {
      _log.warning('page display filter failed', error, stack);
      return page;
    }
  }

  void _trackResult(
    Analytics analytics,
    Clock clock,
    DateTime started, {
    required bool success,
    bool? streamed,
    int? firstProblemMs,
    bool? partial,
    bool? fallback,
  }) {
    analytics.track('recognition_result', {
      'success': success,
      'mode': state.mode.name,
      'duration_ms': clock.now().difference(started).inMilliseconds,
      'problem_count': state.recognized.length,
      'bank_hit': state.recognized.any((p) => p.problem.bankHit),
      'needs_review': state.recognized.any((p) => p.needsReview),
      'streamed': ?streamed,
      'first_problem_ms': ?firstProblemMs,
      'partial': ?partial,
      'fallback': ?fallback,
    });
  }

  Future<bool> _readPage(
    RecognitionRepository repository,
    ImagePipeline pipeline,
    Analytics analytics,
    Clock clock,
    DateTime started,
    ProcessedImage processed,
    int generation,
  ) {
    final assembler = RecognitionAssembler();
    _assembler = assembler;
    final completed = Completer<bool>();
    _work.completed = completed;
    var terminal = false;
    int? firstProblemMs;
    var fallback = false;
    var queue = Future<void>.value();
    void fail(Object error) {
      if (!_current(generation) || terminal) return;
      terminal = true;
      _requestRunning = false;
      final partial = state.recognized.isNotEmpty;
      state = state.copyWith(
        stage: partial ? state.stage : CaptureStage.failed,
        streamStatus: partial ? CaptureStreamStatus.interrupted : null,
        clearStream: !partial,
        lastSeq: assembler.snapshot.lastSeq,
        error: error is RecognitionProtocolException
            ? ServerException(error.message, cause: error)
            : AppException.from(error),
      );
      _trackResult(
        analytics,
        clock,
        started,
        success: false,
        streamed: true,
        firstProblemMs: firstProblemMs,
        partial: partial,
        fallback: fallback,
      );
      if (!completed.isCompleted) completed.complete(false);
    }

    Future<void> handle(RecognitionEvent event) async {
      if (!_current(generation)) return;
      if (event.local) {
        if (event.recognitionId != state.recognitionId) return;
        if (event is RecognitionPageImage &&
            event.pageRevision == state.pageRevision) {
          await _acceptPageImage(
            event.page,
            event.pageRevision,
            pipeline,
            generation,
          );
        } else if (event is RecognitionPageImageFailed &&
            event.pageRevision == state.pageRevision &&
            state.pageImageStatus != CapturePageImageStatus.ready) {
          state = state.copyWith(
            pageImageStatus: CapturePageImageStatus.failed,
            error: state.error,
          );
        }
        return;
      }
      if (terminal) return;
      final previous = assembler.snapshot;
      final s = assembler.apply(event);
      if (identical(previous, s)) return;
      if (event is RecognitionPage) {
        fallback = event.recognitionId.startsWith('legacy');
        _readyPage = null;
        state = state.copyWith(
          recognitionId: s.recognitionId,
          lastSeq: s.lastSeq,
          pageRevision: s.pageRevision,
          clearPage: true,
          regionsReady: false,
          pageImageStatus: event.page == null
              ? CapturePageImageStatus.ready
              : CapturePageImageStatus.downloading,
        );
      } else if (event is RecognitionProblem) {
        firstProblemMs ??= clock.now().difference(started).inMilliseconds;
        state = state.copyWith(
          stage: state.recognized.isEmpty
              ? CaptureStage.recognized
              : state.stage,
          recognized: [...state.recognized, s.problems.last],
          lastSeq: s.lastSeq,
        );
      } else if (event is RecognitionRegions) {
        _applyRegions();
      } else if (event is RecognitionDone) {
        if (state.recognized.isEmpty) {
          fail(const RecognitionFailedException('no problem in image'));
          return;
        }
        terminal = true;
        _requestRunning = false;
        state = state.copyWith(
          streamStatus: CaptureStreamStatus.complete,
          lastSeq: s.lastSeq,
        );
        _trackResult(
          analytics,
          clock,
          started,
          success: true,
          streamed: true,
          firstProblemMs: firstProblemMs,
          partial: false,
          fallback: fallback,
        );
        if (!completed.isCompleted) completed.complete(true);
      } else if (event is RecognitionError) {
        fail(event.exception);
      } else {
        state = state.copyWith(lastSeq: s.lastSeq);
      }
    }

    final subscription = repository
        .recognizePage(processed, grade: state.grade, textbook: state.textbook)
        .listen(
          (event) {
            queue = queue.then((_) => handle(event)).catchError((
              Object error,
              StackTrace stack,
            ) {
              fail(error);
              if (error is RecognitionProtocolException) {
                unawaited(_work.subscription?.cancel());
              }
            });
          },
          onError: (Object error, StackTrace stack) {
            queue = queue.then((_) => fail(error));
          },
          onDone: () {
            queue = queue.then((_) {
              if (!terminal) {
                fail(
                  const NetworkException(
                    'recognition stream ended without terminal event',
                  ),
                );
              }
            });
          },
        );
    _work.subscription = subscription;
    return completed.future;
  }

  Future<void> _acceptPageImage(
    RecognizedPage page,
    int revision,
    ImagePipeline pipeline,
    int generation,
  ) async {
    final filtered = await _filterPage(page, pipeline);
    if (!_current(generation) || revision != state.pageRevision) return;
    _readyPage = filtered;
    _applyRegions(imageReady: true);
  }

  void _applyRegions({bool imageReady = false}) {
    final s = _assembler?.snapshot;
    if (s == null) return;
    final ready =
        imageReady || state.pageImageStatus == CapturePageImageStatus.ready;
    final recognized = ready && s.regionsReady
        ? [for (final p in state.recognized) p.withRegion(s.regions[p.itemId])]
        : state.recognized;
    state = state.copyWith(
      recognized: recognized,
      page: ready ? _readyPage : null,
      pageImageStatus: ready
          ? CapturePageImageStatus.ready
          : state.pageImageStatus,
      regionsReady: s.regionsReady,
      lastSeq: s.lastSeq,
      error: state.error,
    );
    if (ready && s.regionsReady) {
      for (final index in _chosen.toList()) {
        unawaited(choose(index));
      }
    }
  }

  Future<bool> retryPageImage() async {
    final page = _assembler?.snapshot.page;
    if (page == null ||
        state.pageImageStatus != CapturePageImageStatus.failed) {
      return false;
    }
    final generation = _generation;
    final revision = state.pageRevision;
    final repository = ref.read(recognitionRepositoryProvider);
    final pipeline = ref.read(imagePipelineProvider);
    _work.cancelRepository = repository is RecognitionCancellation
        ? (repository as RecognitionCancellation).cancelRecognition
        : null;
    state = state.copyWith(
      pageImageStatus: CapturePageImageStatus.downloading,
      error: state.error,
    );
    try {
      final downloaded = await repository.downloadPage(page);
      if (!_current(generation) || revision != state.pageRevision) return false;
      if (downloaded == null) {
        throw const NetworkException('page image unavailable');
      }
      await _acceptPageImage(downloaded, revision, pipeline, generation);
      return _current(generation) && revision == state.pageRevision;
    } catch (_) {
      if (_current(generation) && revision == state.pageRevision) {
        state = state.copyWith(
          pageImageStatus: CapturePageImageStatus.failed,
          error: state.error,
        );
      }
      return false;
    }
  }

  Future<bool> retryPage() async {
    if (state.streamStatus != CaptureStreamStatus.interrupted ||
        state.retryingPage ||
        state.processed == null) {
      return false;
    }
    final initial = state;
    final repository = ref.read(recognitionRepositoryProvider);
    final pipeline = ref.read(imagePipelineProvider);
    final analytics = _analytics;
    final clock = ref.read(clockProvider);
    final started = clock.now();
    final previousAssembler = _assembler;
    final previousPage = _readyPage;
    final chosen = _chosen.toSet();
    _cancelWork();
    _work.cancelRepository = repository is RecognitionCancellation
        ? (repository as RecognitionCancellation).cancelRecognition
        : null;
    final generation = ++_generation;
    state = state.copyWith(retryingPage: true);
    try {
      final result = await repository.recognize(
        initial.processed!,
        mode: CaptureMode.page,
        grade: initial.grade,
        textbook: initial.textbook,
      );
      if (!_current(generation)) return false;
      if (result.problems.isEmpty) {
        throw const RecognitionFailedException('no problem in image');
      }
      final page = await _filterPage(result.page, pipeline);
      if (!_current(generation)) return false;
      final assembler = RecognitionAssembler();
      for (final event in recognitionEventsFromResult(
        RecognitionResult(problems: result.problems, page: page),
        width: initial.processed!.width,
        height: initial.processed!.height,
      )) {
        assembler.apply(event);
      }
      _assembler = assembler;
      _readyPage = page;
      state = state.copyWith(
        recognized: assembler.snapshot.toResult().problems,
        page: page,
        clearPage: page == null,
        streamStatus: CaptureStreamStatus.complete,
        retryingPage: false,
        resultEpoch: initial.resultEpoch + 1,
        pageImageStatus: CapturePageImageStatus.ready,
        recognitionId: assembler.snapshot.recognitionId,
        pageRevision: assembler.snapshot.pageRevision,
        lastSeq: assembler.snapshot.lastSeq,
        regionsReady: true,
      );
      _trackResult(
        analytics,
        clock,
        started,
        success: true,
        streamed: false,
        partial: false,
        fallback: false,
      );
      return true;
    } catch (error) {
      if (!_current(generation)) return false;
      _assembler = previousAssembler;
      _readyPage = previousPage;
      _chosen.addAll(chosen);
      state = state.copyWith(
        retryingPage: false,
        error: AppException.from(error),
      );
      _trackResult(
        analytics,
        clock,
        started,
        success: false,
        streamed: false,
        partial: true,
        fallback: false,
      );
      return false;
    }
  }

  Future<RecognizedProblem?> choose(int index) {
    if (index < 0 || index >= state.recognized.length) return Future.value();
    _chosen.add(index);
    final existing = _crops[index];
    if (existing != null) return existing;
    final generation = _generation;
    final future = _choose(index);
    _crops[index] = future;
    unawaited(
      future.whenComplete(() {
        if (_current(generation) && identical(_crops[index], future)) {
          _crops.remove(index);
        }
      }),
    );
    return future;
  }

  Future<RecognizedProblem?> _choose(int index) async {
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
      if (!_current(generation)) return chosen;
      final imagePath = await images.save(cropped);
      if (!_current(generation)) return chosen;
      final latest = state.recognized[index];
      final updated = latest.withProblem(
        latest.problem.copyWith(imagePath: imagePath),
      );
      state = state.copyWith(
        recognized: [...state.recognized]..[index] = updated,
      );
      return updated;
    } catch (error, stack) {
      _log.warning('crop failed', error, stack);
      return chosen;
    }
  }

  void recropAsSingle() {
    if (state.prepared == null) return;
    _cancelWork();
    _generation++;
    state = state.copyWith(
      clearStream: true,
      stage: CaptureStage.ready,
      mode: CaptureMode.single,
      quad: Quad.inset(),
    );
    _analytics.track('page_recrop_single', {});
  }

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

class _CaptureWork {
  StreamSubscription<RecognitionEvent>? subscription;
  Completer<bool>? completed;
  void Function()? cancelRepository;
  void cancel() {
    unawaited(subscription?.cancel());
    cancelRepository?.call();
    cancelRepository = null;
    subscription = null;
    final pending = completed;
    if (pending != null && !pending.isCompleted) pending.complete(false);
    completed = null;
  }
}
