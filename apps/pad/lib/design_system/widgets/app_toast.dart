import 'dart:math' as math;

import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../app_tone.dart';
import '../forui/forui_overlays.dart';
import '../tokens.dart';
import 'app_button.dart';

class AppToaster {
  const AppToaster._(this._state);

  final FToasterState _state;

  static AppToaster of(BuildContext context) =>
      AppToaster._(FToaster.of(context));
}

final _showing = Expando<FToasterEntry>('showing toast');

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
            shape: AppShapes.control,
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
