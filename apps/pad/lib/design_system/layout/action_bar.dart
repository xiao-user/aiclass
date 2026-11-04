import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../tokens.dart';
import '../window_size.dart';
import 'surface_scope.dart';

/// 页面底部操作栏（放在 `Scaffold.bottomNavigationBar`）：
/// 左侧可放一句说明，右侧放按钮，最后一个是主按钮。
/// 窄窗（compact）时按钮撑满一行、平分宽度，方便拇指点。
class AppActionBar extends StatelessWidget {
  const AppActionBar({super.key, required this.actions, this.leading});

  /// 从左到右排列，最后一个是这一屏唯一的主按钮。
  final List<Widget> actions;

  /// 左侧说明文字。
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

/// 页面底部的固定面板（讲题输入区、讲题结束卡）：块层底色 + 安全区，不画顶线
/// （和上面的内容靠底色差分开，03 第 2.7 节）。里面的输入框、卡片用嵌入层。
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
