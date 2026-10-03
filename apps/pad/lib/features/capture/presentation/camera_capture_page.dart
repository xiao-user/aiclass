import 'dart:async';
import 'dart:io';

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
import '../../../core/utils/clock.dart';
import '../../../design_system/design_system.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/demo/demo_content.dart';
import '../data/live_document_detector.dart';
import '../data/sample_photo_factory.dart';
import '../domain/capture_models.dart';
import '../domain/quad_tracker.dart';
import 'capture_flow_controller.dart';
import 'widgets/live_quad_overlay.dart';

enum _CameraStatus { initializing, ready, unavailable, permissionDenied }

/// 拍题相机页（docs/product/features/capture.md「相机页」）：拍整页，
/// 预览里实时标出找到的纸张。
class CameraCapturePage extends ConsumerStatefulWidget {
  const CameraCapturePage({super.key, this.openGallery = false});

  /// 从首页「从相册导入」进入时，直接打开相册。
  final bool openGallery;

  @override
  ConsumerState<CameraCapturePage> createState() => _CameraCapturePageState();
}

class _CameraCapturePageState extends ConsumerState<CameraCapturePage>
    with WidgetsBindingObserver {
  final _log = AppLogger.get('camera');
  late final Analytics _analytics;
  late final LiveDocumentDetector _detector;
  late final Clock _clock;
  CameraController? _controller;
  _CameraStatus _status = _CameraStatus.initializing;
  bool _torchOn = false;
  bool _busy = false;
  int _sampleIndex = 0;

  // ---- 实时找边（capture.md「实时找边」）----

  /// 找完一帧，隔多久再取下一帧：只留一点时间给界面。以前固定隔 0.2 秒，每秒只更新
  /// 两三次，框跟不上手（capture.md「实时找边」）。
  static const _liveInterval = Duration(milliseconds: 30);

  /// 相机打开后先等一会儿再取帧：曝光、对焦还没稳定，也让预览先显示出来。
  static const _liveStartDelay = Duration(milliseconds: 300);

  /// 等一帧最多等多久（相机被系统收回时不会再来帧）。
  static const _frameTimeout = Duration(seconds: 2);

  final _tracker = QuadTracker();
  Timer? _liveTimer;
  bool _liveGrabbing = false;

  /// 这台设备取不了帧（格式不认识、一直出错），不再尝试。
  bool _liveUnsupported = false;

  /// 连续出错几次就不再尝试：实时标记只是辅助，不能一直报错、白白耗电。
  static const _maxLiveFailures = 5;
  var _liveFailures = 0;
  bool _liveMismatchLogged = false;
  int? _liveTurns;

  /// 预览里正标着的纸张。
  LiveDocument? _live;
  var _liveFrames = 0;
  var _liveFound = 0;
  var _liveMillis = 0;

  /// 开发环境在相机页角落显示实测的找边频率，方便在真机上核对（capture.md「实时找边」）。
  late final bool _showLiveRate;
  final _liveRate = _LiveRate();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // dispose 里不能再用 ref，用到的先取好
    _analytics = ref.read(analyticsProvider);
    _detector = ref.read(liveDocumentDetectorProvider);
    _clock = ref.read(clockProvider);
    _showLiveRate = ref.read(appConfigProvider).showDeveloperOptions;
    _analytics.track('capture_open', {
      'source': widget.openGallery ? 'gallery' : 'camera',
    });
    // 构建阶段不能修改 Provider，放到首帧之后重置上一次的拍题流程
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
    WidgetsBinding.instance.removeObserver(this);
    _liveTimer?.cancel();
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
      _tracker.reset();
      setState(() {
        _controller = null;
        _live = null;
      });
      unawaited(controller?.dispose());
    } else if (state == AppLifecycleState.resumed &&
        controller == null &&
        _status == _CameraStatus.ready) {
      unawaited(_initCamera());
    }
  }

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
        ResolutionPreset.veryHigh,
        enableAudio: false,
        // 实时找边要读预览帧：iOS 取 BGRA（不用换算颜色），安卓取 YUV（相机原生格式）
        imageFormatGroup: defaultTargetPlatform == TargetPlatform.iOS
            ? ImageFormatGroup.bgra8888
            : ImageFormatGroup.yuv420,
      );
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _controller = controller;
        _status = _CameraStatus.ready;
      });
      if (controller.supportsImageStreaming() &&
          _turnsFor(controller) != null) {
        _scheduleLive(_liveStartDelay);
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

  // ------------------------------------------------------------ 实时找边

  /// 当前方向下预览帧要顺时针转几个 90°；这台设备不支持时为 null。
  int? _turnsFor(CameraController controller) =>
      LiveDocumentDetector.quarterTurns(
        platform: defaultTargetPlatform,
        camera: controller.description,
        orientation: _previewOrientation(controller),
      );

  /// 预览画面按哪个方向显示（和 CameraPreview 的算法一致）。
  static DeviceOrientation _previewOrientation(CameraController controller) {
    final value = controller.value;
    return value.previewPauseOrientation ??
        value.lockedCaptureOrientation ??
        value.deviceOrientation;
  }

  /// 预览画面（按界面方向）的宽高比，和 CameraPreview 的算法一致。
  static double _previewAspectRatio(CameraController controller) {
    final landscape = switch (_previewOrientation(controller)) {
      DeviceOrientation.landscapeLeft ||
      DeviceOrientation.landscapeRight => true,
      _ => false,
    };
    final ratio = controller.value.aspectRatio;
    return landscape ? ratio : 1 / ratio;
  }

  void _scheduleLive(Duration delay) {
    _liveTimer?.cancel();
    _liveTimer = Timer(delay, () => unawaited(_detectLive()));
  }

  /// 取一帧、找一次边，然后隔一会儿再来。拍照、看相册、后面的页面盖住相机页时
  /// （[_busy]）只等着，不取帧。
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
      _liveFrames++;
      _liveMillis += watch.elapsedMilliseconds;
      if (detection.quad != null) _liveFound++;
      if (_showLiveRate) {
        _liveRate.add(_clock.now(), grabMillis, watch.elapsedMilliseconds);
      }
      _showLive(controller, detection, turns);
    } on TimeoutException {
      // 相机被系统收回、切到后台时不会再来帧，过一会儿再试
      _log.info('live frame timed out');
    } catch (error) {
      // 取帧、找边出错只影响实时标记，拍照照常
      _log.info('live detect failed: $error');
      // 相机已经换掉（切过后台）时旧相机报的错不算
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

  /// 开始推流，拿到第一帧就停：每一帧都要把整帧从原生拷过来，一直推流太费。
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
    // 转了屏幕：之前的位置作废
    if (turns != _liveTurns) {
      _tracker.reset();
      _liveTurns = turns;
    }
    var found = detection.quad;
    // 帧和预览的取景范围对不上（宽高比不同）时画出来的位置不准，宁可不画
    if (found != null &&
        !LiveDocument(
          found,
          aspectRatio: detection.aspectRatio,
        ).fits(_previewAspectRatio(controller))) {
      if (!_liveMismatchLogged) {
        _liveMismatchLogged = true;
        _log.info(
          'live frame aspect ${detection.aspectRatio} != preview '
          '${_previewAspectRatio(controller)}',
        );
      }
      found = null;
    }
    final shown = _busy ? null : _tracker.update(found, _clock.now());
    if (shown == _live?.quad) {
      // 框没变，开发环境的频率显示照样刷新
      if (_showLiveRate) setState(() {});
      return;
    }
    setState(() {
      _live = shown == null
          ? null
          : LiveDocument(shown, aspectRatio: detection.aspectRatio);
    });
  }

  // ------------------------------------------------------------ 拍照、相册

  Future<void> _shoot() async {
    final controller = _controller;
    if (controller == null || _busy || controller.value.isTakingPicture) return;
    // 预览里已经标出了纸张：照片上找不到时用这个位置
    final live = _live;
    _tracker.reset();
    setState(() {
      _busy = true;
      _live = null;
    });
    try {
      final file = await controller.takePicture();
      final bytes = await file.readAsBytes();
      // 原始照片不保存（capture.md「隐私」）：相机插件把照片写在缓存目录里，读出来就删掉
      await _deleteQuietly(file.path);
      await _load(bytes, CaptureSource.camera, live: live);
    } on CameraException catch (e) {
      _log.warning('takePicture failed: ${e.code}');
      _showError();
    } finally {
      if (mounted) setState(() => _busy = false);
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
    LiveDocument? live,
  }) async {
    final ok = await ref
        .read(captureFlowProvider.notifier)
        .load(bytes, source, sampleProblemId: sampleProblemId, live: live);
    if (!mounted) return;
    if (ok) {
      await context.push(AppRoutes.crop);
    } else {
      _showError();
    }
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

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final showSample = ref.watch(serviceModeProvider) == ServiceMode.mock;
    final controller = _controller;

    // 取景界面是深色专属界面：整页用深色主题，文字、按钮、加载提示都自动取深色配色
    return AppDarkScope(
      child: AppScaffold(
        showHeader: false,
        backgroundColor: AppCameraColors.background,
        body: Stack(
          fit: StackFit.expand,
          children: [
            if (_status != _CameraStatus.ready)
              _Placeholder(
                status: _status,
                onGallery: _pickFromGallery,
                onSample: showSample ? _useSample : null,
              )
            // 切到后台时相机先释放，回来再打开；这段时间只显示黑底
            else if (controller != null)
              Center(
                child: CameraPreview(
                  controller,
                  child: LiveQuadOverlay(quad: _live?.quad),
                ),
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
                            // 纸没拍全时也标出拍到的部分，提示仍是"把整页拍进来"
                            child: _HintPill(
                              text: _live?.complete ?? false
                                  ? l10n.captureHintFound
                                  : l10n.captureHintPage,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSizes.minTouchTarget),
                      ],
                    ),
                    if (_showLiveRate && _liveRate.label != null)
                      Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.xs),
                        child: Text(
                          _liveRate.label!,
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
                        onShoot: _shoot,
                        onGallery: _pickFromGallery,
                        onTorch: _toggleTorch,
                        onSample: showSample ? _useSample : null,
                      ),
                  ],
                ),
              ),
            ),
            if (_busy) BusyOverlay(message: l10n.captureProcessing),
          ],
        ),
      ),
    );
  }
}

/// 最近几次实时找边的频率和耗时（开发环境显示）。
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

  /// 例如"7.8/s · 32+41 ms"：每秒更新几次 · 取一帧 + 找一次边各多少毫秒。不是给学生看的。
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
      decoration: const BoxDecoration(
        color: AppCameraColors.overlay,
        borderRadius: AppRadii.pill,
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
    required this.onShoot,
    required this.onGallery,
    required this.onTorch,
    this.onSample,
  });

  final bool busy;
  final bool torchOn;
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
              kind: AppIconButtonKind.overlay,
              size: AppIconButtonSize.large,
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
              size: AppIconButtonSize.large,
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

/// 没有相机（模拟器、部分设备）或没有权限时的页面：仍然可以走完全流程。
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
    // 外层整页已经是深色主题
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
