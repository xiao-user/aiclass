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

/// 顶部提示说的是什么：还没对准 / 整张纸都看得见了 / 在等拿稳、马上自动扫描。
enum _Aim { searching, aimed, holding }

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
  late final ImagePipeline _pipeline;
  late final InterfaceOrientationSource _interface;
  late final Clock _clock;
  VoidCallback? _releaseSource;
  CameraController? _controller;
  _CameraStatus _status = _CameraStatus.initializing;
  bool _torchOn = false;
  bool _busy = false;

  /// 相机拍下后的素材准备期只保留定格画面，不显示独立 loading。
  bool _cameraShot = false;
  int _sampleIndex = 0;

  /// 预览所在的整块区域（预览铺满它）和相册入口：算"屏幕上看得见多少"、动画往哪里收都靠它们。
  final _stackKey = GlobalKey();
  final _galleryKey = GlobalKey();

  // ---- 方向（capture.md「方向与画面」）----

  /// 隔多久看一次界面朝哪：横屏左右翻转（转 180°）时屏幕尺寸不变，收不到"尺寸变了"的通知。
  static const _orientationInterval = Duration(milliseconds: 500);
  Timer? _orientationTimer;
  var _syncingOrientation = false;

  // ---- 自动扫描（capture.md「自动扫描」）----

  /// 拿稳了没有；拍过一次（自动拍、按快门都算）之前不会再触发。
  final _gate = SteadyGate();

  /// 这台设备能做实时找边：自动扫描和顶部的开关都靠它。
  var _liveCapable = false;
  _Aim _aim = _Aim.searching;

  /// 顶部提示条上临时换成的话（开关自动扫描时说明现在是开还是关）。
  String? _notice;
  Timer? _noticeTimer;
  static const _noticeDuration = Duration(seconds: 2);

  /// 快门闪了几次：每拍一张换一个 key，闪一下。
  var _flash = 0;

  /// 正在播放（或刚播完、还留在左下角）的扫描动画。
  _Scan? _scan;
  Timer? _scanClear;

  /// 这一次拍照的扫描动画（准备素材 → 播放）；页面关掉、拍照失败时要撤掉。
  _ScanRun? _run;

  /// 高分辨率照片解码与实际图片处理并行，不能用 1.5 秒门槛丢弃有效过渡。
  /// 保留上限，异常时仍能进入讲题。
  static const _scanTimeout = Duration(seconds: 4);

  /// 进了拍题讲题页以后，缩略图再留多久（拍题讲题页滑进来盖住相机页之后才撤掉）。
  static const _scanLinger = Duration(milliseconds: 700);

  /// 取景帧超过这么久就不用了：纸可能已经挪了地方。
  static const _frameMaxAge = Duration(milliseconds: 1500);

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

  /// 最近一次找边用的那一帧（连同它要转几个 90°、宽高比、什么时候取的）：按快门的一瞬间，
  /// 扫描动画的素材直接从它算，不等拍照、不解码 JPEG（capture.md「自动扫描」）。
  _LiveFrame? _lastFrame;
  var _liveFrames = 0;
  var _liveFound = 0;
  var _liveMillis = 0;

  /// 开发环境在相机页角落显示实测的找边频率，方便在真机上核对（capture.md「实时找边」）。
  late final bool _showLiveRate;
  final _liveRate = _LiveRate();

  /// 开发环境：最近一次拍照各步花了多久（按快门 → 动画开始 → 矫正完成），在真机上核对
  /// "拍完直接进矫正"有没有做到。
  String? _shotTiming;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // dispose 里不能再用 ref，用到的先取好
    _analytics = ref.read(analyticsProvider);
    _detector = ref.read(liveDocumentDetectorProvider);
    _pipeline = ref.read(imagePipelineProvider);
    _interface = ref.read(interfaceOrientationSourceProvider);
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
    _releaseSource?.call();
    WidgetsBinding.instance.removeObserver(this);
    _liveTimer?.cancel();
    _orientationTimer?.cancel();
    _noticeTimer?.cancel();
    _scanClear?.cancel();
    _run?.cancelled = true;
    // 还在等动画播完的流程不用再等了（它醒来以后看到页面没了就收手）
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

  /// 屏幕转了：马上让相机跟着转，不等下一次定时检查。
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
        // 实时找边要读预览帧：iOS 取 BGRA（不用换算颜色），安卓取 YUV（相机原生格式）
        imageFormatGroup: defaultTargetPlatform == TargetPlatform.iOS
            ? ImageFormatGroup.bgra8888
            : ImageFormatGroup.yuv420,
      );
      await controller.initialize();
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        await controller.setZoomLevel(1);
      }
      // 先让相机按界面的方向取景，再显示预览：不然会先闪一下竖着的画面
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

  // ------------------------------------------------------------ 方向

  /// 让相机按界面此刻的方向取景、拍照（capture.md「方向与画面」）。
  /// 返回这个平台能不能报告界面方向（不能的平台——安卓、鸿蒙——保持插件自己的做法）。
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
      // 等锁定的时候相机被释放了（切到后台）：调试版里会报"用了已释放的对象"，不用管
      return true;
    }
    // 转了屏：之前找到的纸的位置作废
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

  /// 预览铺满屏幕以后看得见的那一块（按预览的整帧归一化）：两边多出来的被裁掉了，
  /// 落在那里的角学生看不见，不能算"整张纸都拍进来了"。
  Rect _visibleArea(CameraController controller) {
    final size = _stackKey.currentContext?.size;
    if (size == null || size.isEmpty) return const Rect.fromLTRB(0, 0, 1, 1);
    return coverVisible(size, previewAspectRatio(controller.value));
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
      _gate.reset();
      _liveTurns = turns;
    }
    var found = detection.quad;
    final previewAspect = previewAspectRatio(controller.value);
    // 帧和预览的取景范围对不上（宽高比不同）时画出来的位置不准，宁可不画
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

    // 整张纸在屏幕上都看得见了吗；自动扫描开着的话，是不是拿稳了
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
      // 框没变，开发环境的频率显示照样刷新
      setState(() {});
    }
    if (steady) unawaited(_shoot(auto: true));
  }

  // ------------------------------------------------------------ 拍照、相册

  /// 拍照。[auto] 是拿稳以后自动拍（不是按快门）。
  Future<void> _shoot({required bool auto}) async {
    final controller = _controller;
    if (controller == null || _busy || controller.value.isTakingPicture) return;
    final watch = Stopwatch()..start();
    // 预览里已经标出了纸张：照片上找不到时用这个位置
    final live = _live;
    // 动画矫正预览里标出的纸，只拍到一部分的也一样（矫正的就是拍到的那部分，和进拍题讲题页
    // 的一致）；预览没标出纸时改用拍下的照片找边，仍播放扫描过渡。开着"减少动态效果"时不播。
    final plan = live != null && !context.reduceMotion ? live : null;
    final animate = !context.reduceMotion;
    // 预览里标出了纸、手里又有刚找边用的那一帧：动画的素材直接从这一帧算，按下的一瞬间
    // 就开始矫正，不等拍照和解码照片（capture.md「自动扫描」）
    final frame = plan == null ? null : _usableFrame(plan);
    // 拍过了：按快门拍的也算，同一张纸不会马上又被自动拍一次
    _gate.spend(live?.quad);
    _tracker.reset();
    setState(() {
      _busy = true;
      _cameraShot = true;
      // 马上开始的动画从预览里标出的纸接过去，蓝框先留着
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
      // 原始照片不保存（capture.md「隐私」）：相机插件把照片写在缓存目录里，读出来就删掉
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
      // 动画已经开始的话撤掉，不能让它在没有照片的情况下一路播完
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

  /// 能直接拿来算动画素材的取景帧：够新，并且和预览里标出的纸是同一个取景范围。
  _LiveFrame? _usableFrame(LiveDocument plan) {
    final frame = _lastFrame;
    if (frame == null) return null;
    if (_clock.now().difference(frame.at) > _frameMaxAge) return null;
    if (!plan.fits(frame.aspectRatio)) return null;
    return frame;
  }

  /// 原生暂停保留最后一帧，不增加另一套照片解码与素材等待。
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
      // 暂停只是视觉衔接：平台不支持或相机已释放时不影响拍题。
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

  /// 相册、示例题目：找边、矫正、压缩，然后进拍题讲题页（识别在那边进行）。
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

  /// 相机拍下的照片（capture.md「自动扫描」）：找边、矫正、压缩在后台做，同时先算动画要的
  /// 两张图（矫正 + 文稿滤镜）、播动画；动画播完、矫正也好了，直接进拍题讲题页。
  ///
  /// [run]：按下快门时已经从取景帧开始的动画；没有（预览里没标出完整的纸、取景帧不能用）
  /// 就等照片拍下来，从照片算动画素材。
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
    // 动画是从取景帧算的：整页转正和动画最后一帧要一致，矫正沿用动画判断出的方向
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

  /// 把"准备素材"和"播放"接起来：素材一好就开始播（不等照片），返回两个信号。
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

  /// 动画要的图，从取景帧直接算：不解码照片，几十到两百毫秒就好，按下快门的一瞬间就能开始。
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
            // 取景帧没有 EXIF：用这台设备上一张照片的焦距，矫正比例和拍题讲题页的整页一致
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
      // 动画只是锦上添花，出错不影响拍题
      _log.info('scan preview failed: $error');
      return (null, 'prepare_failed');
    }
  }

  /// 动画要的图：照片转正后缩小，和矫正、加了文稿滤镜、转正的纸（在 isolate 里算），再变成能画的图。
  /// 预览不能用时，改用照片找边。算不出来或等太久时才跳过动画。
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
      // 动画只是锦上添花，出错不影响拍题
      _log.info('scan preview failed: $error');
      return (null, 'prepare_failed');
    }
  }

  /// 素材变成能画的图。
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

  /// 播放动画，等它播完；返回播没播。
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

  /// 相册入口在整块预览区域里的位置：动画最后缩到这里。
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

  /// 等矫正好，进拍题讲题页；失败就提示。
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
      // 拍题讲题页滑进来盖住相机页以后，左下角的缩略图再撤掉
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

  /// 开关自动扫描：记在本机偏好里，顶部提示条上说一句现在是开还是关。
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

    // 取景界面是深色专属界面：整页用深色主题，文字、按钮、加载提示都自动取深色配色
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
            // 切到后台时相机先释放，回来再打开；这段时间只显示黑底
            else if (controller != null)
              // 铺满整个屏幕，不留黑边（capture.md「方向与画面」）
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
                            // 纸没拍全时也标出拍到的部分，提示仍是"把整页拍进来"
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
                        // 没有实时找边的设备没有自动扫描，也不显示开关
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
            // 相机准备素材时保留定格画面，直接衔接扫描；只阻止重复点击。
            // 相册、示例导入仍有独立处理提示。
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

/// 正在播的（或刚播完、缩略图还留在左下角的）扫描动画：用到的两张图，和播完的信号。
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

  /// 纸要顺时针转几个 90° 才是正的（设备端从字判断的）：矫正动画里一起转。
  final int turns;
  final double frameAspectRatio;

  /// 缩略图落在哪（整块预览区域的坐标）：开始播之前由相机页量好。
  late Rect thumbnail;
  final done = Completer<void>();
  var _disposed = false;

  void finish() {
    if (!done.isCompleted) done.complete();
  }

  /// 不用了：等动画那一层撤掉（下一帧结束）再释放图片，免得它还在画的时候图片没了。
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

/// 一次拍照的扫描动画：素材什么时候算好、什么时候播完。
class _ScanRun {
  /// 素材算好了（失败是 null 和原因）。
  late final Future<(_Scan?, String?)> ready;

  /// 动画播完；没播成（素材没算出来、页面没了、被撤掉）是 false。
  late final Future<bool> played;

  /// 按下快门到素材算好用了多久（毫秒）。
  int? readyMillis;

  /// 拍照失败、页面关了：素材算好以后别再播。
  bool cancelled = false;
}

/// 最近一次实时找边用的那一帧，和找到它时的信息。
class _LiveFrame {
  const _LiveFrame(
    this.frame, {
    required this.quarterTurns,
    required this.aspectRatio,
    required this.at,
  });

  final CameraFrame frame;

  /// 帧要顺时针转几个 90° 才和屏幕上的预览一致。
  final int quarterTurns;

  /// 转正后的帧的宽高比（预览里的纸按它归一化）。
  final double aspectRatio;
  final DateTime at;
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

  /// 相册按钮的位置标记：扫描动画最后缩到这里。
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
                AppButton.secondary(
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
