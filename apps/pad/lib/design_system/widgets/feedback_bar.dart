import 'package:flutter/widgets.dart';

import '../app_colors.dart';
import '../app_tone.dart';
import '../motion/spring.dart';
import '../tokens.dart';

/// 判分反馈：inline 跟随答案排列，默认样式从底部弹簧升起。
/// 答对是成功语气，答错是纠正语气（珊瑚橙，不是红）；图标 + 标题 + 文字，不只靠颜色。
class AppFeedbackBar extends StatelessWidget {
  const AppFeedbackBar({
    super.key,
    required this.tone,
    required this.icon,
    required this.title,
    this.body,
    this.actions = const [],
    this.maxWidth = AppSizes.practiceStageWidth,
    this.inline = false,
  });

  final AppTone tone;
  final IconData icon;
  final String title;

  /// 标题下面的内容：一句具体的话，或者标准答案和解析要点。
  final Widget? body;

  /// 按钮（「继续」是主按钮，放在最后）。
  final List<Widget> actions;
  final double maxWidth;

  /// 跟随答案内容排列，不额外占固定底栏或包一层结果面板。
  final bool inline;

  @override
  Widget build(BuildContext context) {
    final colors = context.tone(tone);
    final spring = AppSprings.snappy;

    if (inline) {
      return Semantics(
        liveRegion: true,
        container: true,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, size: AppIconSizes.m, color: colors.marker),
                const SizedBox(width: AppSpacing.s),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: context.textStyles.titleMedium),
                      if (body != null) ...[
                        const SizedBox(height: AppSpacing.xs),
                        DefaultTextStyle.merge(
                          style: context.textStyles.bodyMedium?.copyWith(
                            color: context.colors.onSurfaceVariant,
                          ),
                          child: body!,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            if (actions.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.m),
              Wrap(
                spacing: AppSpacing.m,
                runSpacing: AppSpacing.s,
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: actions,
              ),
            ],
          ],
        ),
      );
    }

    final header = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: AppSizes.feedbackIcon,
          height: AppSizes.feedbackIcon,
          decoration: BoxDecoration(
            color: colors.marker,
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: AppIconSizes.m, color: colors.onMarker),
        ),
        const SizedBox(width: AppSpacing.m),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: context.textStyles.titleLarge?.copyWith(
                  color: colors.onContainer,
                ),
              ),
              if (body != null) ...[
                const SizedBox(height: AppSpacing.xs),
                DefaultTextStyle.merge(
                  style: context.textStyles.bodyLarge?.copyWith(
                    color: colors.onContainer,
                  ),
                  child: body!,
                ),
              ],
            ],
          ),
        ),
      ],
    );

    final buttons = Wrap(
      spacing: AppSpacing.m,
      runSpacing: AppSpacing.s,
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: actions,
    );
    final content = LayoutBuilder(
      builder: (context, constraints) {
        final wide =
            constraints.maxWidth >= context.scaled(AppSizes.contentMedium);
        return wide
            ? Row(
                children: [
                  Expanded(flex: 5, child: header),
                  if (actions.isNotEmpty) ...[
                    const SizedBox(width: AppSpacing.xl),
                    Expanded(flex: 5, child: buttons),
                  ],
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  header,
                  if (actions.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.l),
                    buttons,
                  ],
                ],
              );
      },
    );

    // 浅色反馈承接选项状态，图标与文字表达结果。
    final bar = DecoratedBox(
      decoration: ShapeDecoration(
        color: colors.container,
        shape: AppShapes.sheet,
      ),
      child: ClipRSuperellipse(
        borderRadius: AppRadii.sheet,
        child: Stack(
          children: [
            SafeArea(
              top: false,
              child: Center(
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: maxWidth),
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.l),
                    child: content,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );

    return Semantics(
      liveRegion: true,
      container: true,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 1, end: 0),
        duration: context.springDuration(spring),
        curve: spring.curve,
        child: bar,
        builder: (context, t, child) =>
            FractionalTranslation(translation: Offset(0, t), child: child),
      ),
    );
  }
}
