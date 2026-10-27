import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Theme;

import '../app_design_scope.dart';
import '../tokens.dart';
import 'art_slot.dart';

/// 枢纽页的外壳：深色主题 + 靛蓝背景 + 浅色状态栏图标。
///
/// 枢纽页固定是深色的（不随系统浅色 / 深色变化），所以里面的 `AppButton`、`AppChip`、`TagChip`、
/// `MasteryRing` 等现成组件会自动取深色的值。背景是静态的，没有循环动画。
class HubScope extends StatelessWidget {
  const HubScope({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AppDarkScope(
      child: Builder(
        builder: (context) {
          final text = Theme.of(context).textTheme.bodyMedium;
          return AnnotatedRegion<SystemUiOverlayStyle>(
            value: SystemUiOverlayStyle.light,
            child: DefaultTextStyle(
              style: (text ?? const TextStyle()).copyWith(
                color: HubPalette.onHub,
              ),
              child: IconTheme(
                data: const IconThemeData(color: HubPalette.onHub),
                child: Stack(
                  fit: StackFit.expand,
                  children: [const HubBackdrop(), child],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// 五个枢纽共用的淡弥散背景。位于翻页容器外，固定且不接收手势。
class HubBackdrop extends StatelessWidget {
  const HubBackdrop({super.key});

  @override
  Widget build(BuildContext context) {
    const slot = ArtSlots.backdropHub;
    return RepaintBoundary(
      child: IgnorePointer(
        child: ExcludeSemantics(
          child: ColoredBox(
            color: HubPalette.backdropBottom,
            child: LayoutBuilder(
              builder: (context, constraints) {
                // 按 cover 后的实际宽度解码，竖屏也不会把背景拉伸。
                final width = math.max(
                  constraints.maxWidth,
                  constraints.maxHeight * slot.width / slot.height,
                );
                final decodeWidth =
                    (width * MediaQuery.devicePixelRatioOf(context))
                        .ceil()
                        .clamp(
                          1,
                          math.min(slot.width, AppSizes.hubBackdropDecodeMax),
                        )
                        .toInt();
                return Image.asset(
                  slot.assetPath,
                  key: const ValueKey('hub-backdrop-image'),
                  fit: BoxFit.cover,
                  cacheWidth: decodeWidth,
                  gaplessPlayback: true,
                  errorBuilder: (context, error, stack) =>
                      const SizedBox.expand(),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
