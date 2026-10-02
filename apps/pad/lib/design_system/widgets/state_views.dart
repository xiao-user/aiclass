import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../app_tone.dart';
import '../tokens.dart';
import 'app_button.dart';
import 'app_progress.dart';

/// 页面五种状态中的"加载中"。超过 3 秒的等待应传入具体的 [message]。
class LoadingView extends StatelessWidget {
  const LoadingView({super.key, this.message});

  final String? message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const AppSpinner(size: AppIconSizes.l),
          if (message != null) ...[
            const SizedBox(height: AppSpacing.l),
            Text(message!, style: context.textStyles.bodyLarge),
          ],
        ],
      ),
    );
  }
}

/// 空状态：语气色圆底图标、一句说明、一个行动按钮。
class EmptyView extends StatelessWidget {
  const EmptyView({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.actionLabel,
    this.onAction,
    this.tone = AppTone.brand,
  });

  final IconData icon;
  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;

  /// 图标圆底的语气：默认品牌蓝；出错用 hint，全部完成用 success。
  final AppTone tone;

  @override
  Widget build(BuildContext context) {
    final colors = context.tone(tone);
    return Center(
      child: Padding(
        padding: AppInsets.cardRoomy,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: colors.container,
                shape: BoxShape.circle,
              ),
              child: SizedBox.square(
                dimension: AppIconSizes.hero,
                child: Icon(
                  icon,
                  size: AppIconSizes.xl,
                  color: colors.onContainer,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.l),
            Text(
              title,
              style: context.textStyles.titleLarge,
              textAlign: TextAlign.center,
            ),
            if (message != null) ...[
              const SizedBox(height: AppSpacing.s),
              Text(
                message!,
                style: context.textStyles.bodyLarge?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
            ],
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: AppSpacing.xl),
              AppButton.primary(label: actionLabel, onPressed: onAction),
            ],
          ],
        ),
      ),
    );
  }
}

/// 错误状态：说清楚发生了什么，并给出能做的事。
class ErrorView extends StatelessWidget {
  const ErrorView({
    super.key,
    required this.message,
    this.onRetry,
    this.retryLabel,
  });

  final String message;
  final VoidCallback? onRetry;
  final String? retryLabel;

  @override
  Widget build(BuildContext context) {
    return EmptyView(
      icon: AppIcons.cloudOff,
      title: message,
      actionLabel: retryLabel,
      onAction: onRetry,
      tone: AppTone.hint,
    );
  }
}
