import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../app_colors.dart';
import '../layout/app_scaffold.dart';
import '../layout/surface_scope.dart';
import '../tokens.dart';
import 'math_text.dart';
import 'rich_text_parser.dart';

/// 用户提供的桌面背景与连续纸面。只承载讲解页的视觉，不参与播放决策。
///
/// 跟随系统深浅色：浅色是白纸放在桌面背景图上；深色是深色纸面（`block`）放在画布底色上，
/// 不放浅色的桌面图。纸面是"块"这一层（[AppSurfaceScope]），放在上面的字幕区取嵌入层底色。
class AppLessonSheet extends StatelessWidget {
  const AppLessonSheet({super.key, required this.toolbar, required this.child});

  final Widget toolbar;
  final Widget child;

  @override
  Widget build(BuildContext context) => AppScaffold(
    showHeader: false,
    background: context.colors.brightness == Brightness.dark
        ? null
        : Image.asset(
            'assets/art/backdrop/explain-desk.png',
            fit: BoxFit.cover,
            alignment: Alignment.topCenter,
            excludeFromSemantics: true,
          ),
    body: SafeArea(
      bottom: false,
      child: Column(
        children: [
          const SizedBox(height: AppSpacing.l),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.xl,
              vertical: AppSpacing.m,
            ),
            child: toolbar,
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.l),
              child: ClipRSuperellipse(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(AppRadii.xl),
                ),
                child: ColoredBox(
                  color: context.appColors.block,
                  child: AppSurfaceScope(
                    level: AppSurfaceLevel.block,
                    child: SafeArea(
                      top: false,
                      left: false,
                      right: false,
                      child: child,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// 顶部语速胶囊：视觉轻量，触控区域由 AppButton 保障。
class AppLessonPill extends StatelessWidget {
  const AppLessonPill({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: ShapeDecoration(
      color: context.colors.surface,
      shape: const StadiumBorder(),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.l,
        vertical: AppSpacing.s,
      ),
      child: child,
    ),
  );
}

/// 双页的轻微书脊阴影，避免把题目和解析做成两张独立卡片。
class AppLessonSeam extends StatelessWidget {
  const AppLessonSeam({super.key, this.vertical = true});
  final bool vertical;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: vertical ? 1 : null,
    height: vertical ? null : 1,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: context.colors.outlineVariant.withValues(alpha: 0.3),
        boxShadow: [
          BoxShadow(
            color: context.colors.onSurface.withValues(alpha: 0.04),
            blurRadius: 12,
          ),
        ],
      ),
    ),
  );
}

/// 板书讲解底部的字幕区（explain.md「页面」「字幕」）：纸面上的一个块（嵌入层底色、超椭圆圆角），
/// 上面是正在讲的这句话（[caption]，至少留两行正文的高度，字号放大跟着放大，一句超过两行就长高），
/// 下面是播放控制（[controls]）。固定在纸面底部，不随两栏滚动；和两栏靠留白和底色分开，不画线。
class AppLessonDock extends StatefulWidget {
  const AppLessonDock({
    super.key,
    required this.caption,
    required this.controls,
    this.maxCaptionHeight,
    this.captionProgress = 0,
  });

  final Widget caption;
  final Widget controls;

  /// 这句话最多占多高（窄窗、特大字号时由页面按可用高度给）；超出就在字幕区里滚动。
  /// 不会小于两行正文的高度。
  final double? maxCaptionHeight;

  /// 这句话讲到哪了（0～1）：放不下时字幕区跟着滚，讲到的地方一直看得见。
  final double captionProgress;

  @override
  State<AppLessonDock> createState() => _AppLessonDockState();
}

class _AppLessonDockState extends State<AppLessonDock> {
  final _scroll = ScrollController();

  @override
  void didUpdateWidget(AppLessonDock old) {
    super.didUpdateWidget(old);
    if (old.captionProgress == widget.captionProgress) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final position = _scroll.position;
      if (position.maxScrollExtent <= 0) return;
      final target =
          position.maxScrollExtent * widget.captionProgress.clamp(0.0, 1.0);
      final duration = context.motion(AppMotion.fast);
      if (duration == Duration.zero) {
        position.jumpTo(target);
      } else {
        unawaited(
          position.animateTo(
            target,
            duration: duration,
            curve: AppMotion.standard,
          ),
        );
      }
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final caption = widget.caption;
    final controls = widget.controls;
    final maxCaptionHeight = widget.maxCaptionHeight;
    final style = context.textStyles.bodyLarge;
    final fontSize = style?.fontSize ?? AppFontSizes.readingBody;
    final lineHeight =
        MediaQuery.textScalerOf(context).scale(fontSize) * (style?.height ?? 1);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.l,
        AppSpacing.s,
        AppSpacing.l,
        AppSpacing.l,
      ),
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: context.nestedFill,
          shape: AppShapes.card,
        ),
        child: AppSurfaceScope(
          level: context.nestedSurface,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.xl,
              AppSpacing.l,
              AppSpacing.l,
              AppSpacing.s,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: lineHeight * 2,
                    maxHeight: math.max(
                      lineHeight * 2,
                      maxCaptionHeight ?? double.infinity,
                    ),
                  ),
                  child: SingleChildScrollView(
                    controller: _scroll,
                    child: Align(
                      alignment: AlignmentDirectional.topStart,
                      child: caption,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.s),
                controls,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 字幕的一句话：讲到 [spokenUpTo]（[text] 的 UTF-16 下标）之前的是正文色，后面的是次要文字色，
/// 像卡拉 OK（explain.md「字幕」）。文字和行内公式的排法同 [MathText]；公式整个算一边（调用方
/// 保证切分点不落在公式里面）。只改颜色，不改排版，所以讲到哪里变色时这一句不会跳动换行。
class AppLessonCaption extends StatelessWidget {
  const AppLessonCaption({
    super.key,
    required this.text,
    required this.spokenUpTo,
    this.style,
  });

  final String text;
  final int spokenUpTo;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final base = DefaultTextStyle.of(context).style.merge(style);
    final spoken = base.copyWith(color: context.colors.onSurface);
    final upcoming = base.copyWith(color: context.colors.onSurfaceVariant);
    final children = <InlineSpan>[];
    for (final segment in parseRichText(text, withOffsets: true)) {
      switch (segment) {
        case TextSegment(:final text, :final bold, :final sourceIndex?):
          final cut = sourceIndex.where((i) => i < spokenUpTo).length;
          for (final (part, style) in [
            (text.substring(0, cut), spoken),
            (text.substring(cut), upcoming),
          ]) {
            if (part.isEmpty) continue;
            children.add(
              MathText.segmentSpan(TextSegment(part, bold: bold), style),
            );
          }
        case MathSegment(:final sourceStart):
          children.add(
            MathText.segmentSpan(
              segment,
              sourceStart < spokenUpTo ? spoken : upcoming,
            ),
          );
        default:
          children.add(MathText.segmentSpan(segment, upcoming));
      }
    }
    return Text.rich(TextSpan(children: children));
  }
}
