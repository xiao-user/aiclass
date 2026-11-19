import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../tokens.dart';
import '../window_size.dart';
import 'surface_scope.dart';

class AppActionBar extends StatelessWidget {
  const AppActionBar({super.key, required this.actions, this.leading});

  final List<Widget> actions;

  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final compact = context.windowSize.isCompact;
    final Widget bar;
    if (compact) {
      bar = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (leading != null) ...[
            leading!,
            const SizedBox(height: AppSpacing.s),
          ],
          Row(
            children: [
              for (var i = 0; i < actions.length; i++) ...[
                if (i > 0) const SizedBox(width: AppSpacing.m),
                Expanded(
                  child: SizedBox(width: double.infinity, child: actions[i]),
                ),
              ],
            ],
          ),
        ],
      );
    } else {
      bar = Row(
        children: [
          if (leading != null) Expanded(child: leading!) else const Spacer(),
          const SizedBox(width: AppSpacing.m),
          for (var i = 0; i < actions.length; i++) ...[
            if (i > 0) const SizedBox(width: AppSpacing.m),
            actions[i],
          ],
        ],
      );
    }
    return SafeArea(
      child: Padding(padding: AppInsets.actionBar, child: bar),
    );
  }
}

class AppBottomPanel extends StatelessWidget {
  const AppBottomPanel({
    super.key,
    required this.child,
    this.padding = AppInsets.bottomPanel,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(color: context.appColors.block),
      child: SafeArea(
        top: false,
        child: AppSurfaceScope(
          level: AppSurfaceLevel.block,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}
