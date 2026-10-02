import 'dart:math' as math;

import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../app_tone.dart';
import '../forui/forui_overlays.dart';
import '../tokens.dart';
import 'app_button.dart';

/// 提示条的宿主（在 `AppDesignScope` 里，位于导航器之上，不随页面跳转消失）。
///
/// 页面即将跳转、之后 `context` 不再可用时，先取这个句柄，再跳转，再提示：
/// `final toaster = AppToaster.of(context); router.go(…); showAppToastOn(toaster, …);`
class AppToaster {
  const AppToaster._(this._state);

  final FToasterState _state;

  static AppToaster of(BuildContext context) =>
      AppToaster._(FToaster.of(context));
}

/// 每个宿主当前显示的那一条（同一时间只显示一条）。
///
/// 按宿主记，而不是一个全局变量：宿主销毁时条目一起丢掉；
/// 条目消失（到时间、被划掉、被替换）时 [FToasterEntry.dismiss] 里的状态已经释放，不能再碰它，所以要及时清掉。
final _showing = Expando<FToasterEntry>('showing toast');

/// 操作结果提示（底部浮起的提示条）：1～2 行文字，可带一个操作（如"撤销"）。
/// 按语气着色并带图标：颜色之外再用图形表达含义。同一时间只显示一条。
void showAppToast(
  BuildContext context,
  String message, {
  AppTone tone = AppTone.neutral,
  IconData? icon,
  String? actionLabel,
  VoidCallback? onAction,
}) {
  showAppToastOn(
    AppToaster.of(context),
    message,
    tone: tone,
    icon: icon,
    actionLabel: actionLabel,
    onAction: onAction,
  );
}

/// 用已经取到的 [AppToaster] 弹出提示条。
void showAppToastOn(
  AppToaster toaster,
  String message, {
  AppTone tone = AppTone.neutral,
  IconData? icon,
  String? actionLabel,
  VoidCallback? onAction,
}) {
  final host = toaster._state;
  _showing[host]?.dismiss();
  late final FToasterEntry entry;
  entry = host.show(
    alignment: FToastAlignment.bottomCenter,
    duration: Duration(seconds: actionLabel == null ? 4 : 6),
    onDismiss: () {
      if (identical(_showing[host], entry)) _showing[host] = null;
    },
    builder: (context, entry) => _AppToast(
      message: message,
      tone: tone,
      icon: icon,
      actionLabel: actionLabel,
      onAction: () {
        onAction?.call();
        entry.dismiss();
      },
    ),
  );
  _showing[host] = entry;
}

class _AppToast extends StatelessWidget {
  const _AppToast({
    required this.message,
    required this.tone,
    required this.icon,
    required this.actionLabel,
    required this.onAction,
  });

  final String message;
  final AppTone tone;
  final IconData? icon;
  final String? actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final colors = context.tone(tone);
    final scheme = Theme.of(context).colorScheme;
    final screenWidth = MediaQuery.sizeOf(context).width;
    // forui 的提示条宿主给的高度约束是松的上限，根部要用 IntrinsicHeight 按内容收紧
    return IntrinsicHeight(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: math.min(
            AppSizes.toastMaxWidth,
            screenWidth - AppSpacing.xl,
          ),
        ),
        child: DecoratedBox(
          decoration: ShapeDecoration(
            color: colors.container,
            shadows: AppForuiOverlays.shadow(scheme),
            shape: RoundedRectangleBorder(
              borderRadius: AppRadii.control,
              side: BorderSide(color: colors.accent.withValues(alpha: 0.4)),
            ),
          ),
          child: Padding(
            padding: EdgeInsets.only(
              left: AppSpacing.l,
              right: actionLabel == null ? AppSpacing.l : AppSpacing.s,
              top: AppSpacing.s,
              bottom: AppSpacing.s,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: AppSizes.buttonSmall,
              ),
              child: Row(
                children: [
                  Icon(
                    icon ?? tone.icon,
                    size: AppIconSizes.m,
                    color: colors.accent,
                  ),
                  const SizedBox(width: AppSpacing.m),
                  Expanded(
                    child: Text(
                      message,
                      style: context.textStyles.bodyLarge?.copyWith(
                        color: colors.onContainer,
                      ),
                    ),
                  ),
                  if (actionLabel != null) ...[
                    const SizedBox(width: AppSpacing.s),
                    AppButton.text(
                      label: actionLabel,
                      onPressed: onAction,
                      tone: tone,
                      size: AppButtonSize.small,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
