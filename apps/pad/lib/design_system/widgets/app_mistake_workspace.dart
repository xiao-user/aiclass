import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import '../app_colors.dart';
import '../feedback/app_feedback.dart';
import '../tokens.dart';
import '../tokens/mistake_detail_palette.dart';
import 'app_button.dart';

/// Figma 8321:2010 / 8328:5813 的局部视觉，不改变其余功能区的主题。
abstract final class AppMistakeStyle {
  static const sky = AppMistakePalette.sky;
  static const skyBottom = AppMistakePalette.skyBottom;
  static const paper = AppMistakePalette.paper;
  static const ink = AppMistakePalette.ink;
  static const secondary = AppMistakePalette.secondary;
  static const blue = AppMistakePalette.blue;
  static const selected = AppMistakePalette.selected;
  static const orange = AppMistakePalette.orange;
  static const orangeEnd = AppMistakePalette.orangeEnd;
  static const horizontalPadding = 40.0;
  static const infoWidth = 240.0;
  static const wideMinWidth = 960.0;
  static const navWidth = 160.0;
  static const answerHeight = 180.0;
  static const lessonHeight = 168.0;
  static const sheetTopShare = 0.2;
  static const sheetMinimumHeight = 180.0;
  static const assetRoot = 'assets/art/mistakes/detail-';

  static TextStyle? question(BuildContext context) => reading(context);

  /// 题面、解题步骤和个人解析使用与板书正文相同的阅读角色。
  static TextStyle? reading(BuildContext context) => context
      .textStyles
      .bodyLarge
      ?.copyWith(height: 1.6, color: ink, fontWeight: FontWeight.w400);

  static TextStyle? body(BuildContext context) => context.textStyles.bodyMedium
      ?.copyWith(color: ink, height: 1.5, fontWeight: FontWeight.w400);

  static TextStyle? label(BuildContext context) => context.textStyles.bodySmall
      ?.copyWith(color: secondary, height: 1.5, fontWeight: FontWeight.w400);
}

class AppMistakeCanvas extends StatelessWidget {
  const AppMistakeCanvas({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [AppMistakeStyle.sky, AppMistakeStyle.skyBottom],
      ),
    ),
    child: child,
  );
}

class AppMistakePanel extends StatelessWidget {
  const AppMistakePanel({
    super.key,
    required this.child,
    this.padding = EdgeInsets.zero,
    this.inset = false,
    this.sheet = false,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool inset;
  final bool sheet;

  @override
  Widget build(BuildContext context) {
    final panel = ClipRSuperellipse(
      borderRadius: sheet
          ? AppRadii.tutorSheet
          : inset
          ? AppRadii.control
          : AppRadii.card,
      child: ColoredBox(
        color: inset ? AppMistakeStyle.paper : context.appColors.paper,
        child: Padding(padding: padding, child: child),
      ),
    );
    if (!sheet) return panel;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: AppSpacing.xxl, end: 0),
      duration: context.motion(AppMotion.normal),
      curve: AppMotion.standard,
      child: panel,
      builder: (context, value, child) =>
          Transform.translate(offset: Offset(0, value), child: child),
    );
  }
}

class AppMistakeHeading extends StatelessWidget {
  const AppMistakeHeading({super.key, required this.title});
  final String title;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      const SizedBox(
        width: AppSpacing.xs,
        height: AppIconSizes.xs,
        child: DecoratedBox(
          decoration: ShapeDecoration(
            color: AppMistakeStyle.blue,
            shape: StadiumBorder(),
          ),
        ),
      ),
      const SizedBox(width: AppSpacing.s),
      Flexible(child: Text(title, style: AppMistakeStyle.body(context))),
    ],
  );
}

/// 设计稿中的轻量胶囊；FTappable 提供键盘、焦点和读屏，热区至少 48。
class AppMistakeButton extends StatelessWidget {
  const AppMistakeButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.primary = false,
    this.selected = false,
    this.iconAsset,
    this.lesson = false,
    this.navigation = false,
    this.quiet = false,
    this.ghost = false,
    this.size = AppButtonSize.medium,
  });
  final String label;
  final VoidCallback? onPressed;
  final bool primary;
  final bool selected;
  final String? iconAsset;
  final bool lesson;
  final bool navigation;
  final bool quiet;
  final bool ghost;
  final AppButtonSize size;

  @override
  Widget build(BuildContext context) => FTappable.static(
    semanticsLabel: label,
    builder: (context, variants, child) => Opacity(
      opacity: onPressed == null
          ? 0.5
          : variants.contains(FTappableVariant.pressed)
          ? 0.8
          : 1,
      child: child,
    ),
    onPress: onPressed == null
        ? null
        : () {
            if (primary || lesson) context.feedback.fire(FeedbackEvent.press);
            onPressed!();
          },
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AppSizes.minTouchTarget),
      child: Center(
        widthFactor: 1,
        heightFactor: 1,
        child: DecoratedBox(
          decoration: ShapeDecoration(
            color: lesson || ghost || (navigation && !selected)
                ? null
                : primary
                ? AppMistakeStyle.blue
                : selected
                ? AppMistakeStyle.selected
                : context.appColors.paper,
            gradient: lesson
                ? const LinearGradient(
                    colors: [AppMistakeStyle.orange, AppMistakeStyle.orangeEnd],
                  )
                : null,
            shape: navigation
                ? AppShapes.of(AppRadii.image)
                : const StadiumBorder(),
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: size.height),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: quiet ? AppSpacing.m : size.horizontalPadding,
                vertical: AppSpacing.s,
              ),
              child: Row(
                textDirection: iconAsset != null && !lesson
                    ? TextDirection.rtl
                    : null,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      label,
                      textAlign: TextAlign.center,
                      style:
                          (quiet
                                  ? AppMistakeStyle.label(context)
                                  : ghost
                                  ? context.textStyles.bodyLarge
                                  : AppMistakeStyle.body(context))
                              ?.copyWith(
                                color: onPressed == null || quiet
                                    ? AppMistakeStyle.secondary
                                    : primary || lesson
                                    ? context.appColors.paper
                                    : quiet || (navigation && !selected)
                                    ? AppMistakeStyle.ink
                                    : AppMistakeStyle.blue,
                              ),
                    ),
                  ),
                  if (iconAsset != null) ...[
                    const SizedBox(width: AppSpacing.s),
                    Image.asset(
                      '${AppMistakeStyle.assetRoot}$iconAsset.png',
                      width: iconAsset == 'imgIconEye'
                          ? AppIconSizes.m
                          : iconAsset == 'imgIconArrowTriangleRight'
                          ? AppSpacing.m
                          : AppIconSizes.xs,
                      height: iconAsset == 'imgIconEye'
                          ? AppIconSizes.m
                          : iconAsset == 'imgIconArrowTriangleRight'
                          ? AppSpacing.m
                          : AppIconSizes.xs,
                      excludeFromSemantics: true,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class AppMistakeIconButton extends StatelessWidget {
  const AppMistakeIconButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.next = false,
    this.close = false,
    this.back = false,
    this.size = AppButtonSize.medium,
  });
  final String label;
  final VoidCallback? onPressed;
  final bool next;
  final bool close;
  final bool back;
  final AppButtonSize size;

  @override
  Widget build(BuildContext context) => FTappable.static(
    semanticsLabel: label,
    onPress: onPressed,
    builder: (context, variants, child) => Opacity(
      opacity: variants.contains(FTappableVariant.pressed) ? 0.8 : 1,
      child: child,
    ),
    child: AppTouchTarget(
      visualHeight: size.height,
      onTap: onPressed,
      child: SizedBox.square(
        dimension: size.height,
        child: Center(
          child: DecoratedBox(
            decoration: ShapeDecoration(
              color: context.appColors.paper.withValues(alpha: close ? 0 : 0.4),
              shape: const StadiumBorder(),
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: back ? 14 : AppSpacing.xs,
                vertical: AppSpacing.xs,
              ),
              child: RotatedBox(
                quarterTurns: next ? 2 : 0,
                child: Image.asset(
                  '${AppMistakeStyle.assetRoot}${close
                      ? 'imgIconCrossMedium'
                      : onPressed == null
                      ? 'imgIconChevronLeftMedium1'
                      : 'imgIconChevronLeftMedium'}.png',
                  width: AppIconSizes.m,
                  height: AppIconSizes.m,
                  opacity: AlwaysStoppedAnimation(onPressed == null ? 0.3 : 1),
                  excludeFromSemantics: true,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// 遮罩只绘制模糊占位，不把真实答案放进可访问性树或可复制文本。
class AppMistakeAnswerCover extends StatelessWidget {
  const AppMistakeAnswerCover({
    super.key,
    required this.label,
    required this.onReveal,
  });
  final String label;
  final VoidCallback onReveal;

  @override
  Widget build(BuildContext context) => AppMistakePanel(
    child: SizedBox(
      height: AppMistakeStyle.answerHeight,
      child: Stack(
        fit: StackFit.expand,
        children: [
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  AppMistakePalette.answerFrom,
                  AppMistakePalette.answerTo,
                ],
              ),
            ),
          ),
          ExcludeSemantics(
            child: ImageFiltered(
              imageFilter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final width in [180.0, 240.0, 150.0])
                      Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.xl),
                        child: SizedBox(
                          width: width,
                          height: AppSpacing.s,
                          child: ColoredBox(
                            color: AppMistakeStyle.ink.withValues(alpha: 0.35),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            right: 0,
            top: AppSpacing.xl,
            child: ExcludeSemantics(
              child: ImageFiltered(
                imageFilter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                child: const _AnswerArtwork(),
              ),
            ),
          ),
          Center(
            child: AppMistakeButton(
              label: label,
              onPressed: onReveal,
              iconAsset: 'imgIconEye',
              ghost: true,
            ),
          ),
        ],
      ),
    ),
  );
}

class _AnswerArtwork extends StatelessWidget {
  const _AnswerArtwork();
  @override
  Widget build(BuildContext context) => SizedBox(
    width: 188.392,
    height: 229.113,
    child: Stack(
      children: [
        Positioned(
          left: 0,
          top: 15.44,
          child: Transform(
            transform: Matrix4.skewX(0.256)..rotateZ(0.0944),
            child: _asset('imgEllipse368', 36.359, 163.366),
          ),
        ),
        Positioned(
          left: 0.02,
          top: 15.44,
          child: Transform(
            transform: Matrix4.skewX(0.256)..rotateZ(0.0944),
            child: _asset('imgEllipse369', 36.359, 163.366),
          ),
        ),
        Positioned(
          left: 15.96,
          top: 20.13,
          child: Transform.rotate(
            angle: -0.1607,
            child: _asset('imgSubtract', 118.127, 187.267),
          ),
        ),
        Positioned(
          right: 11.98,
          top: 32.49,
          child: Transform.rotate(
            angle: 2.913,
            child: Transform.flip(
              flipY: true,
              child: _asset('imgContentFrame', 83.708, 83.854),
            ),
          ),
        ),
        Positioned(
          right: 21.28,
          top: 34.44,
          child: Transform.flip(
            flipY: true,
            child: _asset('imgGroup', 35.799, 26.998),
          ),
        ),
        Positioned(
          right: 10,
          top: 25,
          child: _asset('imgStar8', 50.276, 50.276),
        ),
        Positioned(
          right: 0,
          top: 10,
          child: _asset('imgStar9', 22.345, 22.345),
        ),
      ],
    ),
  );
}

Image _asset(String name, double width, double height) => Image.asset(
  '${AppMistakeStyle.assetRoot}$name.png',
  width: width,
  height: height,
  excludeFromSemantics: true,
  opacity: AlwaysStoppedAnimation(name.startsWith('imgEllipse98') ? 0.18 : 1),
);

class AppMistakeLessonBanner extends StatelessWidget {
  const AppMistakeLessonBanner({
    super.key,
    required this.title,
    required this.action,
    required this.subtitle,
  });
  final String title;
  final Widget action;
  final String subtitle;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final showTeacher =
          constraints.maxWidth >= 400 &&
          MediaQuery.textScalerOf(context).scale(1) <= 1.15;
      return AppMistakePanel(
        child: SizedBox(
          width: double.infinity,
          height: showTeacher ? AppMistakeStyle.lessonHeight : null,
          child: Stack(
            children: [
              Positioned.fill(
                child: ExcludeSemantics(
                  child: ClipRect(
                    child: Stack(
                      children: [
                        Positioned(
                          left: 403.96 - 85.7,
                          top: 5.6 - 85.7,
                          child: _asset('imgEllipse983', 495.435, 248.804),
                        ),
                        Positioned(
                          left: 129.75 - 85.7,
                          top: 5.6 - 85.7,
                          child: _asset('imgEllipse985', 497.302, 248.804),
                        ),
                        Positioned(
                          left: 104.32 - 85.7,
                          top: -85.7,
                          child: _asset('imgEllipse984', 760.539, 247.872),
                        ),
                        Positioned(
                          left: -85.7,
                          top: 5.6 - 85.7,
                          child: _asset('imgEllipse986', 542.109, 248.804),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (showTeacher)
                Positioned(
                  left: 29,
                  bottom: 0,
                  child: Stack(
                    children: [
                      Image.asset(
                        '${AppMistakeStyle.assetRoot}teacher.png',
                        width: 155,
                        height: 150.156,
                        fit: BoxFit.contain,
                        excludeFromSemantics: true,
                      ),
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        height: 56.188,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                context.appColors.paper.withValues(alpha: 0),
                                context.appColors.paper,
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              Padding(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: SizedBox(
                  width: double.infinity,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        title,
                        textAlign: TextAlign.center,
                        style: context.textStyles.bodyLarge?.copyWith(
                          color: AppMistakeStyle.ink,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        subtitle,
                        textAlign: TextAlign.center,
                        style: AppMistakeStyle.label(context),
                      ),
                      const SizedBox(height: AppSpacing.s),
                      action,
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
