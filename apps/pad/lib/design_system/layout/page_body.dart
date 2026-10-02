import 'package:material_ui/material_ui.dart';

import '../tokens.dart';
import '../window_size.dart';

/// 页面内容容器：限制最大宽度并居中，按窗口尺寸给出统一的页边距。
class PageBody extends StatelessWidget {
  const PageBody({
    super.key,
    required this.child,
    this.maxWidth = AppSizes.contentMaxWidth,
    this.padding,
  });

  final Widget child;
  final double maxWidth;
  final EdgeInsetsGeometry? padding;

  static EdgeInsets paddingFor(WindowSizeClass size) => switch (size) {
    WindowSizeClass.compact => const EdgeInsets.all(AppSpacing.l),
    WindowSizeClass.medium => const EdgeInsets.all(AppSpacing.xl),
    WindowSizeClass.expanded ||
    WindowSizeClass.large => const EdgeInsets.symmetric(
      horizontal: AppSpacing.xxl,
      vertical: AppSpacing.xl,
    ),
  };

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Padding(
          padding: padding ?? paddingFor(context.windowSize),
          child: child,
        ),
      ),
    );
  }
}
