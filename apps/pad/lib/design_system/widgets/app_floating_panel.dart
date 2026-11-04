import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../forui/forui_overlays.dart';
import '../layout/surface_scope.dart';
import '../tokens.dart';

/// 悬浮面板：盖在页面内容上面的一大块半透明面板（草稿纸弹层）。
///
/// - 底色是 [AppColors.scratchPaper]：半透明的纸，下面的内容隐约透出来（写的时候还看得见题）
/// - 超椭圆圆角（`panel`）、轻阴影，**不描边**；内容按圆角裁切
/// - **不带遮罩**，也不管自己摆在哪、多大：由调用方按内容区的边距定位（`ScratchpadLayer`）
///
/// 里面的东西如果也要铺底色，就别再铺不透明的：那样半透明就白做了。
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
        // 面板本身是"块"，里面的卡片、输入框用嵌入层
        child: AppSurfaceScope(level: AppSurfaceLevel.block, child: child),
      ),
    );
  }
}
