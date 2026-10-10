import 'package:flutter/widgets.dart';

import '../app_colors.dart';
import '../app_tone.dart';
import '../feedback/app_feedback.dart';
import '../motion/draw_check.dart';
import '../motion/press_depth.dart';
import '../motion/shake.dart';
import '../motion/spring.dart';
import '../tokens.dart';

/// 选项块所处的状态。
enum OptionVisual {
  /// 还没选。
  idle,

  /// 选中了，还没提交。
  selected,

  /// 判完了：这一项是对的（不管学生有没有选它）。
  correct,

  /// 判完了：学生选了它，但不对。用珊瑚橙，不用红，不打叉。
  wrong,

  /// 判完了：和结果无关的其他选项，退到后面。
  dimmed,
}

/// 选择题的选项块：整块可点，有分量（底边 + 按压下沉）；
/// 判分后对的弹一下、错的抖一下，颜色之外还有图标（对错不只靠颜色）。
class AppOptionTile extends StatefulWidget {
  const AppOptionTile({
    super.key,
    required this.letter,
    required this.content,
    required this.visual,
    required this.onTap,
    required this.semanticsLabel,
  });

  /// 选项字母（A、B、C、D）。
  final String letter;
  final Widget content;
  final OptionVisual visual;

  /// null 表示不可点（判分后）。
  final VoidCallback? onTap;

  /// 读屏时读什么（字母 + 选项文字）。
  final String semanticsLabel;

  @override
  State<AppOptionTile> createState() => _AppOptionTileState();
}

class _AppOptionTileState extends State<AppOptionTile>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 360),
  );
  int _shake = 0;

  static final _popScale = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.06), weight: 30),
    TweenSequenceItem(tween: Tween(begin: 1.06, end: 0.98), weight: 35),
    TweenSequenceItem(tween: Tween(begin: 0.98, end: 1.0), weight: 35),
  ]);

  void _tap() {
    context.feedback.fire(FeedbackEvent.select);
    widget.onTap?.call();
  }

  @override
  void didUpdateWidget(AppOptionTile old) {
    super.didUpdateWidget(old);
    if (widget.visual == old.visual || context.reduceMotion) return;
    if (widget.visual == OptionVisual.correct) _pop.forward(from: 0);
    if (widget.visual == OptionVisual.wrong) _shake++;
  }

  @override
  void dispose() {
    _pop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final visual = widget.visual;
    final success = context.tone(AppTone.success);
    final corrective = context.tone(AppTone.corrective);

    final (Color fill, Color border, Color text) = switch (visual) {
      OptionVisual.idle || OptionVisual.dimmed => (
        scheme.surfaceContainerLowest,
        scheme.outlineVariant,
        scheme.onSurface,
      ),
      OptionVisual.selected => (
        scheme.primaryContainer,
        scheme.primary,
        scheme.onPrimaryContainer,
      ),
      OptionVisual.correct => (
        success.container,
        success.accent,
        success.onContainer,
      ),
      OptionVisual.wrong => (
        corrective.container,
        corrective.accent,
        corrective.onContainer,
      ),
    };
    final interactive =
        widget.onTap != null &&
        (visual == OptionVisual.idle || visual == OptionVisual.selected);

    Widget badge() {
      final Widget inner;
      if (visual == OptionVisual.correct) {
        inner = DrawCheck(color: scheme.surface, size: AppIconSizes.s);
      } else if (visual == OptionVisual.wrong) {
        inner = Icon(
          AppIcons.corrective,
          size: AppIconSizes.s,
          color: scheme.surface,
        );
      } else {
        inner = Text(
          widget.letter,
          style: context.textStyles.titleSmall?.copyWith(
            color: visual == OptionVisual.selected
                ? scheme.onPrimary
                : scheme.onSurfaceVariant,
          ),
        );
      }
      final badgeFill = switch (visual) {
        OptionVisual.correct => success.accent,
        OptionVisual.wrong => corrective.accent,
        OptionVisual.selected => scheme.primary,
        _ => scheme.surfaceContainerHigh,
      };
      return AnimatedContainer(
        duration: context.motion(AppMotion.fast),
        curve: AppMotion.standard,
        width: AppSizes.optionBadge,
        height: AppSizes.optionBadge,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: badgeFill, shape: BoxShape.circle),
        child: inner,
      );
    }

    final body = AnimatedContainer(
      duration: context.motion(AppMotion.fast),
      curve: AppMotion.standard,
      constraints: const BoxConstraints(minHeight: AppSizes.buttonLarge),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.m,
        vertical: AppSpacing.s,
      ),
      decoration: ShapeDecoration(
        color: fill,
        shape: AppShapes.of(
          AppRadii.control,
          side: BorderSide(color: border, width: AppSizes.borderStrong),
        ),
      ),
      child: Row(
        children: [
          badge(),
          const SizedBox(width: AppSpacing.m),
          Expanded(
            child: DefaultTextStyle.merge(
              style: context.textStyles.bodyLarge?.copyWith(color: text),
              child: widget.content,
            ),
          ),
        ],
      ),
    );

    final tile = AnimatedBuilder(
      animation: _pop,
      builder: (context, child) =>
          Transform.scale(scale: _popScale.evaluate(_pop), child: child),
      child: Shake(
        trigger: _shake,
        child: PressDepth(
          enabled: interactive,
          edgeColor: edgeOf(border),
          child: body,
        ),
      ),
    );

    return Semantics(
      button: true,
      enabled: interactive,
      selected:
          visual == OptionVisual.selected || visual == OptionVisual.correct,
      label: widget.semanticsLabel,
      onTap: interactive ? _tap : null,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: interactive ? _tap : null,
        child: Opacity(
          opacity: visual == OptionVisual.dimmed ? 0.55 : 1,
          child: tile,
        ),
      ),
    );
  }
}
