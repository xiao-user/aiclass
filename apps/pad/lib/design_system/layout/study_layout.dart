import 'package:flutter/widgets.dart';

import '../app_colors.dart';
import '../app_design_scope.dart';
import '../tokens.dart';
import 'app_scaffold.dart';
import 'surface_scope.dart';

/// 专注工作区：顶带、带留白的完整面板，可保留拍题的弥散背景。
class AppStudyLayout extends StatelessWidget {
  const AppStudyLayout({
    super.key,
    required this.body,
    required this.leading,
    required this.title,
    this.actions = const [],
    this.background,
    this.backgroundColor,
    this.bottom,
  });

  final Widget body;
  final Widget leading;
  final Widget? title;
  final List<Widget> actions;
  final Widget? background;
  final Color? backgroundColor;
  final Widget? bottom;

  @override
  Widget build(BuildContext context) {
    final workspace = Builder(
      builder: (context) {
        return AppScaffold(
          showHeader: false,
          backgroundColor: background == null
              ? backgroundColor ?? AppStudyColors.background
              : null,
          background: background,
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.only(
                left: AppSpacing.l,
                right: AppSpacing.l,
                top: AppSpacing.s,
                bottom: AppSpacing.l,
              ),
              child: Column(
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(
                      minHeight: AppSizes.minTouchTarget,
                    ),
                    child: DefaultTextStyle(
                      style: context.textStyles.titleLarge!.copyWith(
                        color: background == null
                            ? HubPalette.onHub
                            : context.colors.onSurface,
                      ),
                      child: Row(
                        children: [
                          leading,
                          const SizedBox(width: AppSpacing.l),
                          Expanded(child: title ?? const SizedBox.shrink()),
                          for (final action in actions) ...[
                            SizedBox(
                              width: background == null
                                  ? AppSpacing.l
                                  : AppSpacing.s,
                            ),
                            action,
                          ],
                        ],
                      ),
                    ),
                  ),
                  ?bottom,
                  const SizedBox(height: AppSpacing.s),
                  Expanded(
                    child: AppLightScope(
                      child: Builder(
                        builder: (context) => DecoratedBox(
                          decoration: ShapeDecoration(
                            color: background == null
                                ? context.appColors.block
                                : context.appColors.block.withValues(
                                    alpha: 0.6,
                                  ),
                            shape: AppShapes.panel,
                          ),
                          child: ClipRSuperellipse(
                            borderRadius: AppRadii.panel,
                            // 主面板是"块"，里面的卡片、选项、输入框用嵌入层
                            child: AppSurfaceScope(
                              level: AppSurfaceLevel.block,
                              child: DefaultTextStyle(
                                style: context.textStyles.bodyMedium!,
                                child: body,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
    return background == null
        ? AppDarkScope(child: workspace)
        : AppLightScope(child: workspace);
  }
}
