import 'package:flutter/widgets.dart';

import '../app_colors.dart';
import '../layout/app_scaffold.dart';
import '../tokens.dart';

/// 用户提供的桌面背景与连续白纸。只承载讲解页的视觉，不参与播放决策。
class AppLessonSheet extends StatelessWidget {
  const AppLessonSheet({super.key, required this.toolbar, required this.child});

  final Widget toolbar;
  final Widget child;

  @override
  Widget build(BuildContext context) => AppScaffold(
    showHeader: false,
    background: Image.asset(
      'assets/art/backdrop/explain-desk.png',
      fit: BoxFit.cover,
      alignment: Alignment.topCenter,
      excludeFromSemantics: true,
    ),
    body: SafeArea(
      bottom: false,
      child: Column(
        children: [
          const SizedBox(height: AppSpacing.l),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.xl,
              vertical: AppSpacing.m,
            ),
            child: toolbar,
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.l),
              child: ClipRSuperellipse(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(AppRadii.xl),
                ),
                child: ColoredBox(
                  color: context.colors.surface,
                  child: SafeArea(
                    top: false,
                    left: false,
                    right: false,
                    child: child,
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

/// 顶部语速胶囊：视觉轻量，触控区域由 AppButton 保障。
class AppLessonPill extends StatelessWidget {
  const AppLessonPill({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: ShapeDecoration(
      color: context.colors.surface,
      shape: const StadiumBorder(),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.l,
        vertical: AppSpacing.s,
      ),
      child: child,
    ),
  );
}

/// 双页的轻微书脊阴影，避免把题目和解析做成两张独立卡片。
class AppLessonSeam extends StatelessWidget {
  const AppLessonSeam({super.key, this.vertical = true});
  final bool vertical;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: vertical ? 1 : null,
    height: vertical ? null : 1,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: context.colors.outlineVariant.withValues(alpha: 0.3),
        boxShadow: [
          BoxShadow(
            color: context.colors.onSurface.withValues(alpha: 0.04),
            blurRadius: 12,
          ),
        ],
      ),
    ),
  );
}
