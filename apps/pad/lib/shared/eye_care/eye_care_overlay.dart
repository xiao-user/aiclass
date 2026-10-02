import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../design_system/design_system.dart';
import '../../l10n/l10n.dart';
import 'eye_care_controller.dart';

/// 护眼提醒浮层，盖在所有页面之上（放在 MaterialApp.builder 中）。
/// 外观与普通弹窗完全一致（[AppDialogPanel]），只是它不是路由，所以自己带遮罩。
class EyeCareOverlay extends ConsumerWidget {
  const EyeCareOverlay({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (resting, remaining, snoozeUsed, limitReached, minutes) = ref.watch(
      eyeCareProvider.select(
        (s) => (
          s.resting,
          s.restRemaining,
          s.snoozeUsed,
          s.limitReached,
          s.todayMinutes,
        ),
      ),
    );
    final controller = ref.read(eyeCareProvider.notifier);
    final l10n = context.l10n;

    if (resting) {
      return _Scrim(
        child: AppDialogPanel(
          icon: AppIcons.show,
          title: l10n.eyeRestTitle,
          message: l10n.eyeRestMessage,
          content: Center(
            child: AppProgressRing(
              value: remaining / EyeCareController.restSeconds,
              child: Text(
                remaining > 0 ? '$remaining' : '✓',
                style: context.textStyles.displaySmall,
              ),
            ),
          ),
          actions: [
            if (!snoozeUsed && remaining > 0)
              AppButton.text(
                onPressed: controller.snooze,
                label: l10n.eyeRestSnooze,
              ),
            AppButton.primary(
              size: AppButtonSize.medium,
              onPressed: remaining > 0 ? null : controller.finishRest,
              label: l10n.eyeRestContinue,
            ),
          ],
        ),
      );
    }
    if (limitReached) {
      return _Scrim(
        child: AppDialogPanel(
          icon: AppIcons.rest,
          title: l10n.eyeLimitTitle,
          message: l10n.eyeLimitMessage(minutes),
          actions: [
            AppButton.primary(
              size: AppButtonSize.medium,
              onPressed: controller.dismissLimit,
              label: l10n.eyeLimitDismiss,
            ),
          ],
        ),
      );
    }
    return const SizedBox.shrink();
  }
}

/// 遮罩 + 居中：出现时淡入（[AppMotion.normal]）。
class _Scrim extends StatelessWidget {
  const _Scrim({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: context.motion(AppMotion.normal),
      curve: AppMotion.enter,
      builder: (context, opacity, child) =>
          Opacity(opacity: opacity, child: child),
      child: ColoredBox(
        color: context.appColors.scrim,
        child: Center(
          child: Padding(padding: AppInsets.dialog, child: child),
        ),
      ),
    );
  }
}
