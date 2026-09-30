import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../app/router/app_routes.dart';
import '../../../core/analytics/analytics.dart';
import '../../../core/config/app_config.dart';
import '../../../core/logging/app_logger.dart';
import '../../../design_system/design_system.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/demo/demo_content.dart';
import '../data/sample_photo_factory.dart';
import '../domain/capture_models.dart';
import 'capture_flow_controller.dart';

enum _CameraStatus { initializing, ready, unavailable, permissionDenied }

/// 拍题相机页（docs/product/features/capture.md「相机页」）。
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
  CameraController? _controller;
  _CameraStatus _status = _CameraStatus.initializing;
  bool _torchOn = false;
  bool _busy = false;
  int _sampleIndex = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ref.read(analyticsProvider).track('capture_open', {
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
    unawaited(_controller?.dispose());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final controller = _controller;
    if (state == AppLifecycleState.inactive) {
      _controller = null;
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

  Future<void> _shoot() async {
    final controller = _controller;
    if (controller == null || _busy || controller.value.isTakingPicture) return;
    setState(() => _busy = true);
    try {
      final file = await controller.takePicture();
      await _load(await file.readAsBytes(), CaptureSource.camera);
    } on CameraException catch (e) {
      _log.warning('takePicture failed: ${e.code}');
      _showError();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickFromGallery() async {
    if (_busy) return;
    final file = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (file == null) {
      if (widget.openGallery && mounted) context.pop();
      return;
    }
    setState(() => _busy = true);
    try {
      await _load(await file.readAsBytes(), CaptureSource.gallery);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _useSample() async {
    if (_busy) return;
    setState(() => _busy = true);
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
  }) async {
    final ok = await ref
        .read(captureFlowProvider.notifier)
        .load(bytes, source, sampleProblemId: sampleProblemId);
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
      icon: Icons.error_outline_rounded,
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
    final mode = ref.watch(captureFlowProvider.select((s) => s.mode));
    final controller = _controller;

    // 取景界面是深色专属界面：整页用深色主题，文字、按钮、加载提示都自动取深色配色
    return Theme(
      data: AppTheme.dark(),
      child: Scaffold(
        backgroundColor: AppCameraColors.background,
        body: Stack(
          fit: StackFit.expand,
          children: [
            if (_status == _CameraStatus.ready && controller != null)
              Center(child: CameraPreview(controller))
            else
              _Placeholder(
                status: _status,
                onGallery: _pickFromGallery,
                onSample: showSample ? _useSample : null,
              ),
            if (_status == _CameraStatus.ready)
              IgnorePointer(
                child: CustomPaint(
                  painter: _FramePainter(page: mode == CaptureMode.page),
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
                          icon: Icons.close_rounded,
                        ),
                        Expanded(
                          child: Center(
                            child: _HintPill(
                              text: mode == CaptureMode.page
                                  ? l10n.captureHintPage
                                  : l10n.captureHintFrame,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSizes.minTouchTarget),
                      ],
                    ),
                    const Spacer(),
                    _ModeSwitch(
                      mode: mode,
                      onChanged: _busy
                          ? null
                          : ref.read(captureFlowProvider.notifier).setMode,
                    ),
                    if (mode == CaptureMode.page)
                      Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.s),
                        child: Text(
                          l10n.capturePagePrivacy,
                          style: context.textStyles.bodySmall?.copyWith(
                            color: AppCameraColors.onBackgroundMuted,
                          ),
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
              icon: Icons.auto_awesome_outlined,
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
              icon: Icons.photo_library_outlined,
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
              icon: Icons.flashlight_off_outlined,
              selectedIcon: Icons.flashlight_on,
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
      return const Center(child: CircularProgressIndicator());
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
                denied
                    ? Icons.no_photography_outlined
                    : Icons.photo_camera_outlined,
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
                icon: Icons.photo_library_outlined,
                label: l10n.captureFromGallery,
              ),
              if (onSample != null) ...[
                const SizedBox(height: AppSpacing.m),
                AppButton.outline(
                  onPressed: onSample,
                  icon: Icons.auto_awesome_outlined,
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

/// 单题 / 整页切换（capture.md「入口与模式」）。
class _ModeSwitch extends StatelessWidget {
  const _ModeSwitch({required this.mode, required this.onChanged});

  final CaptureMode mode;
  final ValueChanged<CaptureMode>? onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppCameraColors.overlay,
        borderRadius: AppRadii.pill,
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xs),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (value, label) in [
              (CaptureMode.single, l10n.captureModeSingle),
              (CaptureMode.page, l10n.captureModePage),
            ])
              Semantics(
                button: true,
                selected: value == mode,
                child: GestureDetector(
                  onTap: onChanged == null ? null : () => onChanged!(value),
                  child: AnimatedContainer(
                    duration: context.motion(AppMotion.fast),
                    curve: AppMotion.standard,
                    constraints: const BoxConstraints(
                      minHeight: AppSizes.minTouchTarget,
                    ),
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.xl,
                    ),
                    decoration: BoxDecoration(
                      color: value == mode
                          ? AppCameraColors.onBackground
                          : null,
                      borderRadius: AppRadii.pill,
                    ),
                    child: Text(
                      label,
                      style: context.textStyles.titleSmall?.copyWith(
                        color: value == mode
                            ? AppCameraColors.background
                            : AppCameraColors.onBackgroundMuted,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// 取景框：框外压暗，四角高亮。整页模式是 A4 竖版比例。
class _FramePainter extends CustomPainter {
  const _FramePainter({required this.page});

  final bool page;

  @override
  void paint(Canvas canvas, Size size) {
    final pageHeight = size.height * 0.72;
    final frame = Rect.fromCenter(
      center: size.center(Offset.zero),
      width: page ? pageHeight / math.sqrt2 : size.width * 0.8,
      height: page ? pageHeight : size.height * 0.56,
    );
    final rrect = RRect.fromRectAndRadius(
      frame,
      const Radius.circular(AppRadii.xl),
    );
    canvas.drawPath(
      Path.combine(
        PathOperation.difference,
        Path()..addRect(Offset.zero & size),
        Path()..addRRect(rrect),
      ),
      Paint()..color = AppCameraColors.viewfinderScrim,
    );
    final corner = Paint()
      ..color = AppCameraColors.onBackground
      ..strokeWidth = 5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    const len = 36.0;
    for (final (point, dx, dy) in [
      (frame.topLeft, 1.0, 1.0),
      (frame.topRight, -1.0, 1.0),
      (frame.bottomRight, -1.0, -1.0),
      (frame.bottomLeft, 1.0, -1.0),
    ]) {
      canvas
        ..drawLine(point, point.translate(len * dx, 0), corner)
        ..drawLine(point, point.translate(0, len * dy), corner);
    }
  }

  @override
  bool shouldRepaint(_FramePainter oldDelegate) => oldDelegate.page != page;
}
