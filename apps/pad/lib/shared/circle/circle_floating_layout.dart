import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../design_system/tokens.dart';

/// 冻结画面坐标中的浮层位置；移动浮层不改变选区和截图坐标。
class CircleFloatingLayout {
  CircleFloatingLayout({
    required Size viewport,
    required EdgeInsets padding,
    required EdgeInsets keyboard,
    required Rect anchor,
    required double textScale,
    Offset offset = Offset.zero,
  }) {
    final left = padding.left + AppSpacing.l;
    final top = padding.top + AppSpacing.l;
    safe = Rect.fromLTRB(
      left,
      top,
      math.max(left + 1, viewport.width - padding.right - AppSpacing.l),
      math.max(
        top + 1,
        viewport.height -
            math.max(padding.bottom, keyboard.bottom) -
            AppSpacing.l,
      ),
    );
    capsule = _place(
      anchor,
      Size(
        AppSizes.circleThinkingWidth * textScale,
        AppSizes.circleThinkingHeight * textScale,
      ),
    );
    origin = _place(
      anchor,
      const Size(AppSizes.circlePanelWidth, AppSizes.circlePanelHeight),
    );
    panel = clamp(origin.shift(offset));
  }

  late final Rect safe;
  late final Rect capsule;
  late final Rect origin;
  late final Rect panel;

  Rect clamp(Rect rect) =>
      Offset(
        // 键盘动画的分数像素会让减法结果略小于 safe.left/top。
        // 即便 _place 已将尺寸缩到安全区内，也不能把倒置区间交给 clamp。
        rect.left.clamp(
          safe.left,
          math.max(safe.left, safe.right - rect.width),
        ),
        rect.top.clamp(safe.top, math.max(safe.top, safe.bottom - rect.height)),
      ) &
      rect.size;

  Rect _place(Rect anchor, Size desired) {
    final size = Size(
      math.min(desired.width, safe.width),
      math.min(desired.height, safe.height),
    );
    final candidates = [
      Offset(anchor.right + AppSpacing.m, anchor.top),
      Offset(anchor.left - AppSpacing.m - size.width, anchor.top),
      Offset(anchor.left, anchor.bottom + AppSpacing.m),
      Offset(anchor.left, anchor.top - AppSpacing.m - size.height),
    ].map((p) => clamp(p & size)).toList();
    double score(Rect rect) {
      final intersection = rect.intersect(anchor);
      final overlap = intersection.isEmpty
          ? 0.0
          : intersection.width * intersection.height;
      return overlap;
    }

    candidates.sort((a, b) => score(a).compareTo(score(b)));
    return candidates.first;
  }
}
