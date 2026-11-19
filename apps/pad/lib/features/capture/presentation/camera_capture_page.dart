import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../app/router/app_routes.dart';
import '../../../core/analytics/analytics.dart';
import '../../../core/config/app_config.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/platform/interface_orientation.dart';
import '../../../core/utils/clock.dart';
import '../../../design_system/design_system.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/data/settings_providers.dart';
import '../../../shared/demo/demo_content.dart';
import '../data/frame_sampler.dart';
import '../data/image_pipeline.dart';
import '../data/live_document_detector.dart';
import '../data/sample_photo_factory.dart';
import '../domain/capture_models.dart';
import '../domain/quad_tracker.dart';
import '../domain/steady_gate.dart';
import 'capture_flow_controller.dart';
import 'widgets/cover_fit.dart';
import 'widgets/live_quad_overlay.dart';
import 'widgets/scan_result_animation.dart';

enum _CameraStatus { initializing, ready, unavailable, permissionDenied }

enum _Aim { searching, aimed, holding }

class CameraCapturePage extends ConsumerStatefulWidget {
  const CameraCapturePage({super.key, this.openGallery = false});

  final bool openGallery;

  @override
  ConsumerState<CameraCapturePage> createState() => _CameraCapturePageState();
}

class _CameraCapturePageState extends ConsumerState<CameraCapturePage>
    with WidgetsBindingObserver {
  final _log = AppLogger.get('camera');
  late final Analytics _analytics;
  late final LiveDocumentDetector _detector;
  late final ImagePipeline _pipeline;
  late final InterfaceOrientationSource _interface;
  late final Clock _clock;
  VoidCallback? _releaseSource;
  CameraController? _controller;
  _CameraStatus _status = _CameraStatus.initializing;
  bool _torchOn = false;
  bool _busy = false;

  bool _cameraShot = false;
  int _sampleIndex = 0;

  final _stackKey = GlobalKey();
  final _galleryKey = GlobalKey();

  static const _orientationInterval = Duration(milliseconds: 500);
  Timer? _orientationTimer;
  var _syncingOrientation = false;

  final _gate = SteadyGate();

  var _liveCapable = false;
  _Aim _aim = _Aim.searching;

  String? _notice;
  Timer? _noticeTimer;
  static const _noticeDuration = Duration(seconds: 2);

  var _flash = 0;

  _Scan? _scan;
  Timer? _scanClear;

  _ScanRun? _run;

  static const _scanTimeout = Duration(seconds: 4);

  static const _scanLinger = Duration(milliseconds: 700);

  static const _frameMaxAge = Duration(milliseconds: 1500);

  static const _liveInterval = Duration(milliseconds: 30);

  static const _liveStartDelay = Duration(milliseconds: 300);

  static const _frameTimeout = Duration(seconds: 2);

  final _tracker = QuadTracker();
  Timer? _liveTimer;
  bool _liveGrabbing = false;

  bool _liveUnsupported = false;

  static const _maxLiveFailures = 5;
  var _liveFailures = 0;
  bool _liveMismatchLogged = false;
  int? _liveTurns;

  LiveDocument? _live;

  _LiveFrame? _lastFrame;
  var _liveFrames = 0;
  var _liveFound = 0;
  var _liveMillis = 0;

  late final bool _showLiveRate;
  final _liveRate = _LiveRate();

  String? _shotTiming;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _analytics = ref.read(analyticsProvider);
    _detector = ref.read(liveDocumentDetectorProvider);
    _pipeline = ref.read(imagePipelineProvider);
    _interface = ref.read(interfaceOrientationSourceProvider);
    _clock = ref.read(clockProvider);
    _showLiveRate = ref.read(appConfigProvider).showDeveloperOptions;
    _analytics.track('capture_open', {
      'source': widget.openGallery ? 'gallery' : 'camera',
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(captureFlowProvider.notifier).reset();
      if (widget.openGallery) unawaited(_pickFromGallery());
    });
    if (widget.openGallery) {
      _status = _CameraStatus.unavailable;
    } else {
      unawaited(_initCamera());
    }
  }

  @override
  void dispose() {
    _releaseSource?.call();
    WidgetsBinding.instance.removeObserver(this);
    _liveTimer?.cancel();
    _orientationTimer?.cancel();
    _noticeTimer?.cancel();
    _scanClear?.cancel();
    _run?.cancelled = true;
    _scan?.dispose();
    unawaited(_controller?.dispose());
    if (_liveFrames > 0) {
      _analytics.track('live_detect', {
        'frames': _liveFrames,
        'found': _liveFound,
        'avg_ms': _liveMillis ~/ _liveFrames,
      });
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final controller = _controller;
    if (state == AppLifecycleState.inactive) {
      _liveTimer?.cancel();
      _orientationTimer?.cancel();
      _tracker.reset();
      _gate.reset();
      _lastFrame = null;
      setState(() {
        _controller = null;
        _live = null;
        _aim = _Aim.searching;
      });
      unawaited(controller?.dispose());
    } else if (state == AppLifecycleState.resumed &&
        controller == null &&
        _status == _CameraStatus.ready) {
      unawaited(_initCamera());
    }
  }

  @override
  void didChangeMetrics() => unawaited(_syncOrientation());

  Future<void> _initCamera() async {
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        setState(() => _status = _CameraStatus.unavailable);
        return;
      }
      final camera = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      final controller = CameraController(
        camera,
        defaultTargetPlatform == TargetPlatform.iOS
            ? ResolutionPreset.max
            : ResolutionPreset.veryHigh,
        enableAudio: false,
        imageFormatGroup: defaultTargetPlatform == TargetPlatform.iOS
            ? ImageFormatGroup.bgra8888
            : ImageFormatGroup.yuv420,
      );
      await controller.initialize();
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        await controller.setZoomLevel(1);
      }
      final following = await _followInterface(controller);
      if (!mounted) {
        await controller.dispose();
        return;
      }
      final liveCapable =
          controller.supportsImageStreaming() && _turnsFor(controller) != null;
      setState(() {
        _controller = controller;
        _status = _CameraStatus.ready;
        _liveCapable = liveCapable;
      });
      if (liveCapable) _scheduleLive(_liveStartDelay);
      if (following) {
        _orientationTimer?.cancel();
        _orientationTimer = Timer.periodic(
          _orientationInterval,
          (_) => unawaited(_syncOrientation()),
        );
      }
    } on CameraException catch (e) {
      _log.warning('camera init failed: ${e.code}');
      if (!mounted) return;
      final denied = e.code.contains('Access') || e.code.contains('ermission');
      setState(
        () => _status = denied
            ? _CameraStatus.permissionDenied
            : _CameraStatus.unavailable,
      );
    }
  }

  Future<bool> _followInterface(CameraController controller) async {
    final wanted = await _interface.read();
    if (wanted == null) return false;
    if (!controller.value.isInitialized ||
        controller.value.lockedCaptureOrientation == wanted) {
      return true;
    }
    try {
      await controller.lockCaptureOrientation(wanted);
    } on CameraException catch (e) {
      _log.info('lock orientation failed: ${e.code}');
      return true;
    } on FlutterError {
      return true;
    }
    if (mounted && identical(controller, _controller)) {
      _tracker.reset();
      _gate.reset();
      _lastFrame = null;
      setState(() {
        _live = null;
        _aim = _Aim.searching;
      });
    }
    return true;
  }

  Future<void> _syncOrientation() async {
    final controller = _controller;
    if (controller == null || _syncingOrientation) return;
    _syncingOrientation = true;
    try {
      await _followInterface(controller);
    } finally {
      _syncingOrientation = false;
    }
  }

  int? _turnsFor(CameraController controller) =>
      LiveDocumentDetector.quarterTurns(
        platform: defaultTargetPlatform,
        camera: controller.description,
        orientation: _previewOrientation(controller),
      );

  static DeviceOrientation _previewOrientation(CameraController controller) {
    final value = controller.value;
    return value.previewPauseOrientation ??
        value.lockedCaptureOrientation ??
        value.deviceOrientation;
  }

  Rect _visibleArea(CameraController controller) {
    final size = _stackKey.currentContext?.size;
    if (size == null || size.isEmpty) return const Rect.fromLTRB(0, 0, 1, 1);
    return coverVisible(size, previewAspectRatio(controller.value));
  }

  void _scheduleLive(Duration delay) {
    _liveTimer?.cancel();
    _liveTimer = Timer(delay, () => unawaited(_detectLive()));
  }

  Future<void> _detectLive() async {
    final controller = _controller;
    if (!mounted || controller == null || _liveUnsupported) return;
    final turns = _turnsFor(controller);
    if (_busy ||
        _liveGrabbing ||
        turns == null ||
        !controller.value.isInitialized ||
        controller.value.isTakingPicture ||
        controller.value.isStreamingImages) {
      _scheduleLive(_liveInterval);
      return;
    }
    _liveGrabbing = true;
    try {
      final grab = Stopwatch()..start();
      final image = await _grabFrame(controller);
      final grabMillis = grab.elapsedMilliseconds;
      final frame = LiveDocumentDetector.frameOf(image);
      final watch = Stopwatch()..start();
      final detection = frame == null
          ? null
          : await _detector.detect(frame, quarterTurns: turns);
      if (detection == null) {
        _liveUnsupported = true;
        _log.info('live detect unsupported: ${image.format.group}');
        return;
      }
      _liveFailures = 0;
      if (!mounted || !identical(controller, _controller)) return;
      _lastFrame = _LiveFrame(
        frame!,
        quarterTurns: turns,
        aspectRatio: detection.aspectRatio,
        at: _clock.now(),
      );
      _liveFrames++;
      _liveMillis += watch.elapsedMilliseconds;
      if (detection.quad != null) _liveFound++;
      if (_showLiveRate) {
        _liveRate.add(_clock.now(), grabMillis, watch.elapsedMilliseconds);
      }
      _showLive(controller, detection, turns);
    } on TimeoutException {
      _log.info('live frame timed out');
    } catch (error) {
      _log.info('live detect failed: $error');
      if (identical(controller, _controller) &&
          ++_liveFailures >= _maxLiveFailures) {
        _liveUnsupported = true;
      }
    } finally {
      _liveGrabbing = false;
      if (mounted && identical(controller, _controller) && !_liveUnsupported) {
        _scheduleLive(_liveInterval);
      }
    }
  }

  Future<CameraImage> _grabFrame(CameraController controller) async {
    final first = Completer<CameraImage>();
    await controller.startImageStream((image) {
      if (!first.isCompleted) first.complete(image);
    });
    try {
      return await first.future.timeout(_frameTimeout);
    } finally {
      if (controller.value.isStreamingImages) {
        try {
          await controller.stopImageStream();
        } on CameraException catch (e) {
          _log.info('stop stream failed: ${e.code}');
        }
      }
    }
  }

  void _showLive(
    CameraController controller,
    LiveDetection detection,
    int turns,
  ) {
    if (turns != _liveTurns) {
      _tracker.reset();
      _gate.reset();
      _liveTurns = turns;
    }
    var found = detection.quad;
    final previewAspect = previewAspectRatio(controller.value);
    if (found != null &&
        !LiveDocument(
          found,
          aspectRatio: detection.aspectRatio,
        ).fits(previewAspect)) {
      if (!_liveMismatchLogged) {
        _liveMismatchLogged = true;
        _log.info(
          'live frame aspect ${detection.aspectRatio} != preview '
          '$previewAspect',
        );
      }
      found = null;
    }
    final now = _clock.now();
    final shown = _busy ? null : _tracker.update(found, now);
    final document = shown == null
        ? null
        : LiveDocument(shown, aspectRatio: detection.aspectRatio);

    final area = _visibleArea(controller);
    final autoScan = ref.read(preferencesProvider).autoScan;
    var steady = false;
    if (autoScan && !_busy && _scan == null) {
      steady = _gate.update(document, now, area: area);
    } else {
      _gate.reset();
    }
    final complete = document != null && document.completeWithin(area);
    final aim = !complete
        ? _Aim.searching
        : autoScan && _gate.armed && document.quad.area >= _gate.minArea
        ? _Aim.holding
        : _Aim.aimed;

    if (document?.quad != _live?.quad || aim != _aim) {
      setState(() {
        _live = document;
        _aim = aim;
      });
    } else if (_showLiveRate) {
      setState(() {});
    }
    if (steady) unawaited(_shoot(auto: true));
  }

  Future<void> _shoot({required bool auto}) async {
    final controller = _controller;
    if (controller == null || _busy || controller.value.isTakingPicture) return;
    final watch = Stopwatch()..start();
    final live = _live;
    final plan = live != null && !context.reduceMotion ? live : null;
    final animate = !context.reduceMotion;
    final frame = plan == null ? null : _usableFrame(plan);
    _gate.spend(live?.quad);
    _tracker.reset();
    setState(() {
      _busy = true;
      _cameraShot = true;
      if (frame == null) _live = null;
      _aim = _Aim.searching;
      _flash++;
    });
    final instant = frame == null
        ? null
        : _runScan(_prepareScanFromFrame(frame, plan!.quad), watch);
    _run = instant;
    try {
      final file = await controller.takePicture();
      await _holdPreview(controller, hold: true);
      final bytes = await file.readAsBytes();
      await _deleteQuietly(file.path);
      await _loadShot(
        bytes,
        live: live,
        plan: plan,
        animate: animate,
        auto: auto,
        run: instant,
        watch: watch,
      );
    } on CameraException catch (e) {
      _log.warning('takePicture failed: ${e.code}');
      instant?.cancelled = true;
      _clearScan();
      _showError();
    } finally {
      _run = null;
      if (mounted && identical(controller, _controller)) {
        await _holdPreview(controller, hold: false);
      }
      if (mounted) {
        setState(() {
          _busy = false;
          _cameraShot = false;
          _live = null;
        });
      }
    }
  }

  _LiveFrame? _usableFrame(LiveDocument plan) {
    final frame = _lastFrame;
    if (frame == null) return null;
    if (_clock.now().difference(frame.at) > _frameMaxAge) return null;
    if (!plan.fits(frame.aspectRatio)) return null;
    return frame;
  }

  Future<void> _holdPreview(
    CameraController controller, {
    required bool hold,
  }) async {
    try {
      if (hold) {
        await controller.pausePreview();
      } else {
        await controller.resumePreview();
      }
    } catch (error) {
      _log.info('preview ${hold ? 'pause' : 'resume'} unavailable: $error');
    }
  }

  Future<void> _deleteQuietly(String path) async {
    try {
      await File(path).delete();
    } on FileSystemException catch (e) {
      _log.info('delete photo failed: ${e.message}');
    }
  }

  Future<void> _pickFromGallery() async {
    if (_busy) return;
    final file = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (file == null) {
      if (widget.openGallery && mounted) context.pop();
      return;
    }
    if (!mounted) return;
    _tracker.reset();
    setState(() {
      _busy = true;
      _live = null;
    });
    try {
      await _load(await file.readAsBytes(), CaptureSource.gallery);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _useSample() async {
    if (_busy) return;
    _tracker.reset();
    setState(() {
      _busy = true;
      _live = null;
    });
    try {
      final demo = await ref.read(demoContentProvider.future);
      final problem =
          demo.problems[_sampleIndex++ % demo.problems.length].problem;
      final bytes = await SamplePhotoFactory.render(problem);
      await _load(bytes, CaptureSource.sample, sampleProblemId: problem.id);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _load(
    Uint8List bytes,
    CaptureSource source, {
    String? sampleProblemId,
  }) => _enter(_begin(bytes, source, sampleProblemId: sampleProblemId));

  Future<bool> _begin(
    Uint8List bytes,
    CaptureSource source, {
    String? sampleProblemId,
    LiveDocument? live,
    int? turns,
  }) {
    if (!mounted) return Future.value(false);
    final flow = ref.read(captureFlowProvider.notifier);
    final loading = flow.begin(
      bytes,
      source,
      sampleProblemId: sampleProblemId,
      live: live,
      turns: turns,
    );
    _releaseSource?.call();
    _releaseSource = flow.retainSource();
    return loading;
  }

  Future<void> _loadShot(
    Uint8List bytes, {
    required LiveDocument? live,
    required LiveDocument? plan,
    required bool animate,
    required bool auto,
    required Stopwatch watch,
    _ScanRun? run,
  }) async {
    final scanRun =
        run ?? (animate ? _runScan(_prepareScan(bytes, plan), watch) : null);
    _run = scanRun;
    final turns = run == null ? null : (await run.ready).$1?.turns;
    final loading = _begin(
      bytes,
      CaptureSource.camera,
      live: live,
      turns: turns,
    );
    unawaited(
      loading.then((_) {
        if (_showLiveRate && mounted) {
          setState(
            () => _shotTiming =
                'anim ${scanRun?.readyMillis ?? '-'} ms · '
                'flat ${watch.elapsedMilliseconds} ms · '
                '${run == null ? 'photo' : 'frame'} · turns ${turns ?? 'auto'}',
          );
        }
      }),
    );
    var played = false;
    String? skipReason = animate ? null : 'reduced_motion';
    int? millis;
    int? usedTurns;
    if (scanRun != null) {
      final (scan, reason) = await scanRun.ready;
      millis = scanRun.readyMillis;
      usedTurns = scan?.turns;
      played = await scanRun.played;
      skipReason = reason ?? (played ? null : 'target_unavailable');
    }
    _analytics.track('scan_result', {
      'trigger': auto ? 'auto' : 'manual',
      'played': played,
      'duration_ms': millis,
      'skip_reason': skipReason,
      'path': run == null ? 'photo' : 'frame',
      'turns': usedTurns,
    });
    await _enter(loading);
  }

  _ScanRun _runScan(Future<(_Scan?, String?)> prepare, Stopwatch watch) {
    final run = _ScanRun();
    run.ready = prepare.then((result) {
      run.readyMillis = watch.elapsedMilliseconds;
      return result;
    });
    run.played = () async {
      final (scan, _) = await run.ready;
      if (scan == null) return false;
      if (run.cancelled || !mounted) {
        scan.dispose();
        return false;
      }
      return _play(scan);
    }();
    return run;
  }

  Future<(_Scan?, String?)> _prepareScanFromFrame(
    _LiveFrame frame,
    Quad quad,
  ) async {
    try {
      final preview = await _pipeline
          .scanPreviewFromFrame(
            frame.frame,
            quad,
            quarterTurns: frame.quarterTurns,
            focalRatio: ref.read(cameraFocalProvider),
          )
          .timeout(_scanTimeout);
      if (preview == null) return (null, 'no_preview');
      return (await _scanOf(preview), null);
    } on TimeoutException {
      _log.info(
        'scan preview timed out after ${_scanTimeout.inMilliseconds} ms',
      );
      return (null, 'timeout');
    } catch (error) {
      _log.info('scan preview failed: $error');
      return (null, 'prepare_failed');
    }
  }

  Future<(_Scan?, String?)> _prepareScan(
    Uint8List bytes,
    LiveDocument? document,
  ) async {
    try {
      final preview = await _pipeline
          .scanPreview(bytes, document, detectFallback: true)
          .timeout(_scanTimeout);
      if (preview == null) return (null, 'no_preview');
      return (await _scanOf(preview), null);
    } on TimeoutException {
      _log.info(
        'scan preview timed out after ${_scanTimeout.inMilliseconds} ms',
      );
      return (null, 'timeout');
    } catch (error) {
      _log.info('scan preview failed: $error');
      return (null, 'prepare_failed');
    }
  }

  Future<_Scan> _scanOf(ScanPreview preview) async {
    final photo = await decodeRawPixels(preview.photo);
    final paper = await decodeRawPixels(preview.paper);
    return _Scan(
      photo: photo,
      paper: paper,
      quad: preview.quad,
      turns: preview.turns,
      frameAspectRatio: preview.photo.aspectRatio,
    );
  }

  Future<bool> _play(_Scan scan) async {
    final thumbnail = _thumbnailRect();
    if (!mounted || thumbnail == null) {
      scan.dispose();
      return false;
    }
    scan.thumbnail = thumbnail;
    setState(() => _scan = scan);
    await scan.done.future;
    return mounted;
  }

  Rect? _thumbnailRect() {
    final stack = _stackKey.currentContext?.findRenderObject();
    final target = _galleryKey.currentContext?.findRenderObject();
    if (stack is! RenderBox ||
        target is! RenderBox ||
        !stack.hasSize ||
        !target.hasSize) {
      return null;
    }
    return target.localToGlobal(Offset.zero, ancestor: stack) & target.size;
  }

  Future<void> _enter(Future<bool> loading) async {
    final release = _releaseSource;
    try {
      final ok = await loading;
      if (!mounted) return;
      if (!ok) {
        _clearScan();
        _showError();
        return;
      }
      _scanClear?.cancel();
      _scanClear = Timer(_scanLinger, _clearScan);
      await context.push(AppRoutes.solve);
      _scanClear?.cancel();
      _clearScan();
    } finally {
      release?.call();
      if (identical(_releaseSource, release)) _releaseSource = null;
    }
  }

  void _clearScan() {
    final scan = _scan;
    if (scan == null || !mounted) return;
    setState(() => _scan = null);
    scan.dispose();
  }

  void _showError() {
    final error = ref.read(captureFlowProvider).error;
    showAppToast(
      context,
      context.l10n.errorMessage(error ?? Exception()),
      tone: AppTone.hint,
      icon: AppIcons.alert,
    );
  }

  Future<void> _toggleTorch() async {
    final controller = _controller;
    if (controller == null) return;
    final next = !_torchOn;
    try {
      await controller.setFlashMode(next ? FlashMode.torch : FlashMode.off);
      setState(() => _torchOn = next);
    } on CameraException catch (e) {
      _log.info('torch unsupported: ${e.code}');
    }
  }

  void _toggleAutoScan() {
    final next = !ref.read(preferencesProvider).autoScan;
    unawaited(
      ref
          .read(preferencesProvider.notifier)
          .update((p) => p.copyWith(autoScan: next)),
    );
    _gate.reset();
    final l10n = context.l10n;
    _noticeTimer?.cancel();
    _noticeTimer = Timer(_noticeDuration, () {
      if (mounted) setState(() => _notice = null);
    });
    setState(() {
      _notice = next ? l10n.captureAutoScanOn : l10n.captureAutoScanOff;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final showSample = ref.watch(serviceModeProvider) == ServiceMode.mock;
    final autoScan = ref.watch(preferencesProvider.select((p) => p.autoScan));
    final controller = _controller;

    return AppDarkScope(
      child: AppScaffold(
        showHeader: false,
        backgroundColor: AppCameraColors.background,
        body: Stack(
          key: _stackKey,
          fit: StackFit.expand,
          children: [
            if (_status != _CameraStatus.ready)
              _Placeholder(
                status: _status,
                onGallery: _pickFromGallery,
                onSample: showSample ? _useSample : null,
              )
            else if (controller != null)
              CameraCoverPreview(
                controller,
                overlay: LiveQuadOverlay(quad: _live?.quad),
              ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.l),
                child: Column(
                  children: [
                    Row(
                      children: [
                        AppIconButton(
                          kind: AppIconButtonKind.overlay,
                          tooltip: l10n.commonClose,
                          onPressed: () => context.pop(),
                          icon: AppIcons.close,
                        ),
                        Expanded(
                          child: Center(
                            child: _HintPill(
                              text:
                                  _notice ??
                                  switch (_aim) {
                                    _Aim.searching => l10n.captureHintPage,
                                    _Aim.aimed => l10n.captureHintFound,
                                    _Aim.holding => l10n.captureHintHold,
                                  },
                            ),
                          ),
                        ),
                        if (_liveCapable && !_liveUnsupported)
                          AppIconButton(
                            kind: autoScan
                                ? AppIconButtonKind.tonal
                                : AppIconButtonKind.overlay,
                            tooltip: l10n.captureAutoScan,
                            selected: autoScan,
                            onPressed: _toggleAutoScan,
                            icon: AppIcons.autoScanOff,
                            selectedIcon: AppIcons.autoScan,
                          )
                        else
                          const SizedBox(width: AppSizes.minTouchTarget),
                      ],
                    ),
                    if (_showLiveRate && _liveRate.label != null)
                      Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.xs),
                        child: Text(
                          [_liveRate.label!, ?_shotTiming].join('\n'),
                          textAlign: TextAlign.center,
                          style: context.textStyles.labelSmall?.copyWith(
                            color: AppCameraColors.onBackgroundMuted,
                          ),
                        ),
                      ),
                    const Spacer(),
                    Text(
                      l10n.capturePagePrivacy,
                      style: context.textStyles.bodySmall?.copyWith(
                        color: AppCameraColors.onBackgroundMuted,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.l),
                    if (_status == _CameraStatus.ready)
                      _ShutterBar(
                        busy: _busy,
                        torchOn: _torchOn,
                        galleryKey: _galleryKey,
                        onShoot: () => unawaited(_shoot(auto: false)),
                        onGallery: _pickFromGallery,
                        onTorch: _toggleTorch,
                        onSample: showSample ? _useSample : null,
                      ),
                  ],
                ),
              ),
            ),
            if (_busy && _scan == null)
              if (_cameraShot)
                const AbsorbPointer(child: SizedBox.expand())
              else
                BusyOverlay(message: l10n.captureProcessing),
            if (_scan case final scan?)
              ScanResultAnimation(
                key: ObjectKey(scan),
                photo: scan.photo,
                paper: scan.paper,
                quad: scan.quad,
                turns: scan.turns,
                frameAspectRatio: scan.frameAspectRatio,
                thumbnail: scan.thumbnail,
                onDone: scan.finish,
              ),
            if (_flash > 0) ShutterFlash(key: ValueKey(_flash)),
          ],
        ),
      ),
    );
  }
}

class _Scan {
  _Scan({
    required this.photo,
    required this.paper,
    required this.quad,
    required this.turns,
    required this.frameAspectRatio,
  });

  final ui.Image photo;
  final ui.Image paper;
  final Quad quad;

  final int turns;
  final double frameAspectRatio;

  late Rect thumbnail;
  final done = Completer<void>();
  var _disposed = false;

  void finish() {
    if (!done.isCompleted) done.complete();
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    finish();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      photo.dispose();
      paper.dispose();
    });
  }
}

class _ScanRun {
  late final Future<(_Scan?, String?)> ready;

  late final Future<bool> played;

  int? readyMillis;

  bool cancelled = false;
}

class _LiveFrame {
  const _LiveFrame(
    this.frame, {
    required this.quarterTurns,
    required this.aspectRatio,
    required this.at,
  });

  final CameraFrame frame;

  final int quarterTurns;

  final double aspectRatio;
  final DateTime at;
}

class _LiveRate {
  static const _window = 10;
  final _times = <DateTime>[];
  final _grab = <int>[];
  final _detect = <int>[];

  void add(DateTime at, int grabMillis, int detectMillis) {
    _times.add(at);
    _grab.add(grabMillis);
    _detect.add(detectMillis);
    if (_times.length > _window) {
      _times.removeAt(0);
      _grab.removeAt(0);
      _detect.removeAt(0);
    }
  }

  String? get label {
    if (_times.length < 2) return null;
    final seconds = _times.last.difference(_times.first).inMicroseconds / 1e6;
    if (seconds <= 0) return null;
    int mean(List<int> values) =>
        (values.reduce((a, b) => a + b) / values.length).round();
    final rate = (_times.length - 1) / seconds;
    return '${rate.toStringAsFixed(1)}/s · ${mean(_grab)}+${mean(_detect)} ms';
  }
}

class _HintPill extends StatelessWidget {
  const _HintPill({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const ShapeDecoration(
        color: AppCameraColors.overlay,
        shape: AppShapes.pill,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.l,
          vertical: AppSpacing.s,
        ),
        child: Text(
          text,
          style: context.textStyles.titleSmall?.copyWith(
            color: AppCameraColors.onBackground,
          ),
        ),
      ),
    );
  }
}

class _ShutterBar extends StatelessWidget {
  const _ShutterBar({
    required this.busy,
    required this.torchOn,
    required this.galleryKey,
    required this.onShoot,
    required this.onGallery,
    required this.onTorch,
    this.onSample,
  });

  final bool busy;
  final bool torchOn;

  final GlobalKey galleryKey;
  final VoidCallback onShoot;
  final VoidCallback onGallery;
  final VoidCallback onTorch;
  final VoidCallback? onSample;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (onSample != null)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.m),
            child: AppButton.text(
              onPressed: onSample,
              icon: AppIcons.ai,
              label: l10n.captureUseSample,
            ),
          ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            AppIconButton(
              key: galleryKey,
              kind: AppIconButtonKind.overlay,
              size: AppButtonSize.large,
              tooltip: l10n.captureFromGallery,
              onPressed: onGallery,
              icon: AppIcons.gallery,
            ),
            Semantics(
              button: true,
              label: l10n.captureShutter,
              child: GestureDetector(
                onTap: busy ? null : onShoot,
                child: Container(
                  width: AppSizes.shutterButton,
                  height: AppSizes.shutterButton,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: AppCameraColors.onBackground,
                      width: AppSpacing.xs,
                    ),
                  ),
                  padding: const EdgeInsets.all(AppSpacing.xs),
                  child: const DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppCameraColors.onBackground,
                    ),
                  ),
                ),
              ),
            ),
            AppIconButton(
              kind: AppIconButtonKind.overlay,
              size: AppButtonSize.large,
              tooltip: l10n.captureTorch,
              selected: torchOn,
              onPressed: onTorch,
              icon: AppIcons.flashlightOff,
              selectedIcon: AppIcons.flashlightOn,
            ),
          ],
        ),
      ],
    );
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({
    required this.status,
    required this.onGallery,
    this.onSample,
  });

  final _CameraStatus status;
  final VoidCallback onGallery;
  final VoidCallback? onSample;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (status == _CameraStatus.initializing) {
      return const LoadingView();
    }
    final denied = status == _CameraStatus.permissionDenied;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppSizes.dialogNarrow),
        child: Padding(
          padding: AppInsets.cardRoomy,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                denied ? AppIcons.cameraOff : AppIcons.camera,
                size: AppIconSizes.xxl,
                color: AppCameraColors.onBackgroundMuted,
              ),
              const SizedBox(height: AppSpacing.l),
              Text(
                denied
                    ? l10n.cameraPermissionTitle
                    : l10n.cameraUnavailableTitle,
                style: context.textStyles.titleLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.s),
              Text(
                denied
                    ? l10n.cameraPermissionMessage
                    : l10n.cameraUnavailableMessage,
                style: context.textStyles.bodyLarge?.copyWith(
                  color: AppCameraColors.onBackgroundMuted,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.xl),
              AppButton.primary(
                onPressed: onGallery,
                icon: AppIcons.gallery,
                label: l10n.captureFromGallery,
              ),
              if (onSample != null) ...[
                const SizedBox(height: AppSpacing.m),
                AppButton.outline(
                  onPressed: onSample,
                  icon: AppIcons.ai,
                  label: l10n.captureUseSample,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
