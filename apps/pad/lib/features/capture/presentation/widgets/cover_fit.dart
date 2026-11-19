import 'package:camera/camera.dart';
import 'package:flutter/services.dart' show DeviceOrientation;
import 'package:flutter/widgets.dart';

Rect coverRect(Size viewport, double aspectRatio) {
  final wider = aspectRatio > viewport.width / viewport.height;
  final size = wider
      ? Size(viewport.height * aspectRatio, viewport.height)
      : Size(viewport.width, viewport.width / aspectRatio);
  return Rect.fromLTWH(
    (viewport.width - size.width) / 2,
    (viewport.height - size.height) / 2,
    size.width,
    size.height,
  );
}

Rect coverVisible(Size viewport, double aspectRatio) {
  final rect = coverRect(viewport, aspectRatio);
  return Rect.fromLTRB(
    -rect.left / rect.width,
    -rect.top / rect.height,
    (viewport.width - rect.left) / rect.width,
    (viewport.height - rect.top) / rect.height,
  );
}

class CoverFit extends StatelessWidget {
  const CoverFit({super.key, required this.aspectRatio, required this.child});

  final double aspectRatio;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final rect = coverRect(constraints.biggest, aspectRatio);
        return ClipRect(
          child: OverflowBox(
            minWidth: rect.width,
            maxWidth: rect.width,
            minHeight: rect.height,
            maxHeight: rect.height,
            child: child,
          ),
        );
      },
    );
  }
}

double previewAspectRatio(CameraValue value) {
  final orientation =
      value.previewPauseOrientation ??
      value.lockedCaptureOrientation ??
      value.deviceOrientation;
  final landscape =
      orientation == DeviceOrientation.landscapeLeft ||
      orientation == DeviceOrientation.landscapeRight;
  return landscape ? value.aspectRatio : 1 / value.aspectRatio;
}

class CameraCoverPreview extends StatelessWidget {
  const CameraCoverPreview(this.controller, {super.key, this.overlay});

  final CameraController controller;
  final Widget? overlay;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<CameraValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        if (!value.isInitialized) return const SizedBox.shrink();
        return CoverFit(
          aspectRatio: previewAspectRatio(value),
          child: CameraPreview(controller, child: overlay),
        );
      },
    );
  }
}
