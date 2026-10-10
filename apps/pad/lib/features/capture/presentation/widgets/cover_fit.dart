import 'package:camera/camera.dart';
import 'package:flutter/services.dart' show DeviceOrientation;
import 'package:flutter/widgets.dart';

/// 内容（宽高比 [aspectRatio]，宽 / 高）等比放大到刚好盖住 [viewport]（和 `BoxFit.cover` 一样），
/// 居中；返回内容的位置和大小，比 [viewport] 大的那一边有负的偏移（被裁掉的部分）。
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

/// 铺满 [viewport] 之后，内容里看得到的那一块（按内容归一化，0～1）。
Rect coverVisible(Size viewport, double aspectRatio) {
  final rect = coverRect(viewport, aspectRatio);
  return Rect.fromLTRB(
    -rect.left / rect.width,
    -rect.top / rect.height,
    (viewport.width - rect.left) / rect.width,
    (viewport.height - rect.top) / rect.height,
  );
}

/// 把 [child] 按 [aspectRatio] 排版，再等比放大到盖住整个父组件，多出来的部分裁掉，
/// 不留黑边（capture.md「方向与画面」）。[child] 里的坐标仍按它自己的完整画面算。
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

/// 预览画面（按它此刻显示的方向）的宽高比，和 `CameraPreview` 的算法一致。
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

/// 铺满父组件的相机预览，不留黑边。[overlay] 叠在预览上，和预览的完整画面一样大
/// （画在被裁掉的部分里的东西在屏幕外）。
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
