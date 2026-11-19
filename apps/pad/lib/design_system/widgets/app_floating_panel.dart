import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../forui/forui_overlays.dart';
import '../layout/surface_scope.dart';
import '../tokens.dart';

class AppFloatingPanel extends StatelessWidget {
  const AppFloatingPanel({
    super.key,
    required this.child,
    this.backgroundColor,
  });

  final Widget child;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: backgroundColor ?? context.appColors.scratchPaper,
        shape: AppShapes.panel,
        shadows: AppForuiOverlays.shadow(scheme),
      ),
      child: ClipRSuperellipse(
        borderRadius: AppRadii.panel,
        child: AppSurfaceScope(level: AppSurfaceLevel.block, child: child),
      ),
    );
  }
}
