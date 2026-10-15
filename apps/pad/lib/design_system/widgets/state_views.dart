import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../app_tone.dart';
import '../motion/flipping_book.dart';
import '../motion/rotating_pages.dart';
import '../tokens.dart';
import 'app_button.dart';
import 'app_progress.dart';

/// 页面五种状态中的"加载中"。超过 3 秒的等待应传入具体的 [message]；
/// 等 AI（识别整页、备课）这类要等好几秒的，用 [ThinkingView]。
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

/// 等 AI 时的视觉形态；构思页片是独立动画，原翻页书的展开行为仍由 deep 控制。
enum ThinkingVisual { book, pages }

/// 等 AI 的整页等待（识别整页、备课）：动画 + 一句说明。
///
/// 等了一阵还没好（约 3 秒）把 [deep] 改成 true：同一本书的书页散开成扇形继续翻，
/// 说明文字淡入新的一句（"题目有点长，马上就好…"）。不要在每次重建时换 `key`，否则书会重新弹出来。
/// [message] 要说清楚在做什么，不要写"加载中"。
class ThinkingView extends StatelessWidget {
  const ThinkingView({
    super.key,
    required this.message,
    this.deep = false,
    this.visual = ThinkingVisual.book,
    this.playing = true,
  });

  final String message;
  final ThinkingVisual visual;
  final bool playing;

  /// false：书本翻页；true：展开成扇形（见 [FlippingBook.expanded]）。
  final bool deep;

  /// 说明文字加上它和书之间的间距，大约占多高：书在高度不够时按这个留出文字的位置。
  static const double _captionHeight = 96;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // 书随窗口缩小：窄窗、字号放大、上面还有别的内容时，先让书小一点，再让文字占地方
        final room = constraints.maxHeight - context.scaled(_captionHeight);
        final pages = visual == ThinkingVisual.pages;
        final aspect = pages ? RotatingPages.aspect : FlippingBook.aspect;
        final size = math.min(
          pages ? AppSizes.loadingPages : AppSizes.loadingBook,
          math.max(
            AppSizes.minTouchTarget * 2,
            math.min(constraints.maxWidth * 0.9, room / aspect),
          ),
        );
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (pages)
                RotatingPages(size: size, playing: playing)
              else
                FlippingBook(expanded: deep, size: size, playing: playing),
              const SizedBox(height: AppSpacing.l),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
                child: Semantics(
                  liveRegion: true,
                  child: AnimatedSwitcher(
                    duration: context.motion(AppMotion.normal),
                    child: Text(
                      message,
                      key: ValueKey(message),
                      style: context.textStyles.bodyLarge,
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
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
    this.secondaryLabel,
    this.onSecondary,
    this.tone = AppTone.brand,
  });

  final IconData icon;
  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;

  /// 主按钮下面的次要操作（文字按钮），例如「重试」旁边的「重拍」。
  final String? secondaryLabel;
  final VoidCallback? onSecondary;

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
                child: Icon(icon, size: AppIconSizes.xl, color: colors.accent),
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
            if (secondaryLabel != null && onSecondary != null) ...[
              const SizedBox(height: AppSpacing.s),
              AppButton.text(label: secondaryLabel, onPressed: onSecondary),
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
    this.secondaryLabel,
    this.onSecondary,
  });

  final String message;
  final VoidCallback? onRetry;
  final String? retryLabel;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;

  @override
  Widget build(BuildContext context) {
    return EmptyView(
      icon: AppIcons.cloudOff,
      title: message,
      actionLabel: retryLabel,
      onAction: onRetry,
      secondaryLabel: secondaryLabel,
      onSecondary: onSecondary,
      tone: AppTone.hint,
    );
  }
}
