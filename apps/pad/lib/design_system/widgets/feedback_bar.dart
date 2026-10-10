import 'package:flutter/widgets.dart';

import '../app_colors.dart';
import '../app_tone.dart';
import '../motion/spring.dart';
import '../tokens.dart';
import '../window_size.dart';

/// 底部反馈条：判分之后从底部弹簧升起，盖住作答区。
/// 答对是成功语气，答错是纠正语气（珊瑚橙，不是红）；图标 + 标题 + 文字，不只靠颜色。
class AppFeedbackBar extends StatelessWidget {
  const AppFeedbackBar({
    super.key,
    required this.tone,
    required this.icon,
    required this.title,
    this.body,
    this.actions = const [],
  });

  final AppTone tone;
  final IconData icon;
  final String title;

  /// 标题下面的内容：一句具体的话，或者标准答案和解析要点。
  final Widget? body;

  /// 按钮（「继续」是主按钮，放在最后）。
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final colors = context.tone(tone);
    final spring = AppSprings.snappy;
    final wide = context.windowSize.atLeastMedium;

    final header = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: AppSizes.feedbackIcon,
          height: AppSizes.feedbackIcon,
          decoration: BoxDecoration(
            color: colors.accent,
            shape: BoxShape.circle,
          ),
          child: Icon(
            icon,
            size: AppIconSizes.m,
            color: context.colors.surface,
          ),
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

    Widget buttons() => wide
        ? Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < actions.length; i++) ...[
                if (i > 0) const SizedBox(width: AppSpacing.m),
                actions[i],
              ],
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < actions.length; i++) ...[
                if (i > 0) const SizedBox(height: AppSpacing.s),
                actions[i],
              ],
            ],
          );

    final content = wide
        ? Row(
            children: [
              Expanded(child: header),
              if (actions.isNotEmpty) ...[
                const SizedBox(width: AppSpacing.xl),
                buttons(),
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
                buttons(),
              ],
            ],
          );

    // 顶上一条语气色的线：按条的形状裁，两头顺着超椭圆的弧收住（描边形状画不出只有上边的线）
    final bar = DecoratedBox(
      decoration: ShapeDecoration(
        color: colors.container,
        shape: AppShapes.sheet,
      ),
      child: ClipRSuperellipse(
        borderRadius: AppRadii.sheet,
        child: Stack(
          children: [
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: AppSizes.borderStrong,
              child: ColoredBox(color: colors.accent),
            ),
            SafeArea(
              top: false,
              child: Center(
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: AppSizes.contentMedium,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.xl,
                      vertical: AppSpacing.l,
                    ),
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
