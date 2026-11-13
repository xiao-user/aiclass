import 'dart:async';

import 'package:camera/camera.dart';
import 'package:classroom_protocol/classroom_protocol.dart' as cp;
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';
import '../../data/qr_decoder.dart';

/// 扫大屏上的加入二维码：后置相机取帧，后台 isolate 里解码，每 250 ms 最多解一帧。
/// 相机不能用（没有权限、模拟器）时只显示一句提示，页面上还有"粘贴链接"可以用。
class ClassroomQrScanner extends StatefulWidget {
  const ClassroomQrScanner({super.key, required this.onLink});

  final ValueChanged<cp.JoinLink> onLink;

  @override
  State<ClassroomQrScanner> createState() => _ClassroomQrScannerState();
}

class _ClassroomQrScannerState extends State<ClassroomQrScanner> {
  CameraController? _controller;
  bool _failed = false;
  bool _busy = false;
  bool _found = false;
  int _lastDecodeMs = 0;
  final _clock = Stopwatch()..start();

  @override
  void initState() {
    super.initState();
    unawaited(_open());
  }

  Future<void> _open() async {
    try {
      final cameras = await availableCameras();
      final back = cameras.firstWhere(
        (camera) => camera.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      final controller = CameraController(
        back,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: defaultTargetPlatform == TargetPlatform.iOS
            ? ImageFormatGroup.bgra8888
            : ImageFormatGroup.yuv420,
      );
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      await controller.startImageStream(_onImage);
      setState(() => _controller = controller);
    } on Object {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _onImage(CameraImage image) {
    final now = _clock.elapsedMilliseconds;
    if (_busy || _found || now - _lastDecodeMs < 250) return;
    final frame = LumaFrame.fromCamera(image);
    if (frame == null) return;
    _busy = true;
    _lastDecodeMs = now;
    unawaited(
      decodeQrInBackground(frame).then((text) {
        _busy = false;
        final link = text == null ? null : cp.JoinLink.parse(text);
        if (link != null && mounted && !_found) {
          _found = true;
          widget.onLink(link);
        }
      }, onError: (Object _) => _busy = false),
    );
  }

  @override
  void dispose() {
    final controller = _controller;
    _controller = null;
    if (controller != null) {
      unawaited(() async {
        if (controller.value.isStreamingImages) {
          await controller.stopImageStream();
        }
        await controller.dispose();
      }());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final controller = _controller;
    if (_failed) return AppCallout(message: l10n.classroomCameraUnavailable);
    if (controller == null) return const LoadingView();
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AspectRatio(
          aspectRatio: 1,
          child: ClipRSuperellipse(
            borderRadius: AppRadii.card,
            child: CameraPreview(controller),
          ),
        ),
        const SizedBox(height: AppSpacing.m),
        Text(l10n.classroomScanHint, style: context.textStyles.bodyMedium),
      ],
    );
  }
}
