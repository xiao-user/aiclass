import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../app_colors.dart';
import '../app_tone.dart';
import '../tokens.dart';
import 'app_card.dart';
import 'board_writing.dart';
import 'math_text.dart';

class AppBoardCard extends StatelessWidget {
  const AppBoardCard({
    super.key,
    required this.tone,
    required this.children,
    this.title,
    this.plain = false,
    this.manuscript = false,
    this.active = false,
    this.onTitleTap,
    this.tapHint,
  });

  final AppTone tone;
  final String? title;
  final List<Widget> children;

  final bool plain;

  final bool manuscript;

  final bool active;

  final VoidCallback? onTitleTap;

  final String? tapHint;

  @override
  Widget build(BuildContext context) {
    final colors = context.tone(tone);
    final title = this.title;
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null && title.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.s,
              0,
              AppSpacing.s,
              AppSpacing.s,
            ),
            child: _title(context, colors, title),
          ),
        for (final child in children)
          Padding(
            padding: EdgeInsets.only(top: manuscript ? 0 : AppSpacing.s),
            child: child,
          ),
      ],
    );
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: onTitleTap == null ? title : null,
      child: plain
          ? content
          : AppCard(
              tone: tone,
              subtle: true,
              padding: const EdgeInsets.all(AppSpacing.m),
              child: content,
            ),
    );
  }
}

extension on AppBoardCard {
  Widget _title(BuildContext context, AppToneColors colors, String title) {
    final text = ExcludeSemantics(
      child: Text(
        title,
        style: plain
            ? context.textStyles.titleMedium?.copyWith(
                fontFamily: manuscript ? AppTypography.lessonFontFamily : null,
                color: active ? context.tone(AppTone.brand).accent : null,
              )
            : context.textStyles.labelLarge?.copyWith(color: colors.accent),
      ),
    );
    final onTap = onTitleTap;
    if (onTap == null) return text;
    return BoardTapTarget(
      onTap: onTap,
      hint: tapHint,
      label: title,
      child: text,
    );
  }
}

class AppBoardLine extends StatelessWidget {
  const AppBoardLine({
    super.key,
    required this.content,
    this.formula = false,
    this.highlighted = false,
    this.spoken = false,
    this.underlined = false,
    this.circled = false,
    this.activeLabel,
    this.quiet = false,
    this.manuscript = false,
    this.writingProgress = 1,
    this.showPen = false,
    this.writing,
    this.onTap,
    this.tapHint,
  });

  final String content;

  final bool formula;
  final bool highlighted;
  final bool spoken;
  final bool underlined;
  final bool circled;
  final String? activeLabel;

  final bool quiet;

  final bool manuscript;

  final double writingProgress;
  final bool showPen;
  final ValueListenable<BoardWriteProgress>? writing;

  final VoidCallback? onTap;

  final String? tapHint;

  @override
  Widget build(BuildContext context) {
    final accent = context.tone(AppTone.brand).accent;
    final marker = quiet ? accent : context.tone(AppTone.hint).marker;
    final fill = manuscript
        ? marker.withValues(alpha: 0)
        : highlighted
        ? marker.withValues(
            alpha: quiet ? 0.08 : highlightAlphaFor(context.colors.brightness),
          )
        : spoken && !quiet
        ? marker.withValues(alpha: spokenAlpha)
        : marker.withValues(alpha: 0);
    final style = context.textStyles.bodyLarge?.copyWith(
      fontFamily: manuscript ? AppTypography.lessonFontFamily : null,
      height: manuscript ? 1.9 : null,
    );
    final formulaStyle = context.textStyles.bodyLarge?.copyWith(
      fontSize: quiet ? AppFontSizes.readingFormula : AppFontSizes.readingBody,
      fontWeight: FontWeight.w400,
    );
    final body = formula
        ? MathLine(content, style: formulaStyle)
        : MathText(content, style: style);
    final duration = context.motion(AppMotion.normal);

    return BoardTapTarget(
      onTap: onTap,
      hint: tapHint,
      label: content,
      value: highlighted ? activeLabel : null,
      child: ExcludeSemantics(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: duration,
          curve: AppMotion.enter,
          builder: (context, t, child) => Opacity(
            opacity: t,
            child: Transform.translate(
              offset: Offset(0, (1 - t) * AppSpacing.s),
              child: child,
            ),
          ),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: Stack(
              children: [
                AnimatedContainer(
                  duration: duration,
                  curve: AppMotion.standard,
                  padding: EdgeInsets.symmetric(
                    horizontal: manuscript
                        ? 0
                        : quiet
                        ? AppSpacing.l
                        : AppSpacing.s,
                    vertical: manuscript
                        ? AppSpacing.xs
                        : quiet
                        ? AppSpacing.s
                        : AppSpacing.xs,
                  ),
                  decoration: ShapeDecoration(
                    color: fill,
                    shape: AppShapes.of(
                      AppRadii.control,
                      side: circled
                          ? BorderSide(
                              color: accent,
                              width: AppSizes.borderStrong,
                            )
                          : BorderSide.none,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: quiet
                        ? CrossAxisAlignment.start
                        : CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (manuscript)
                        BoardWriting(
                          progress: MediaQuery.disableAnimationsOf(context)
                              ? 1
                              : writingProgress,
                          showPen: showPen,
                          writing: MediaQuery.disableAnimationsOf(context)
                              ? null
                              : writing,
                          formula:
                              formula && content.length <= MathLine.wrapAbove,
                          child: body,
                        )
                      else
                        body,
                    ],
                  ),
                ),
                if (quiet && highlighted && !manuscript)
                  PositionedDirectional(
                    start: 0,
                    top: AppSpacing.s,
                    bottom: AppSpacing.s,
                    child: SizedBox(
                      width: AppSizes.borderStrong,
                      child: DecoratedBox(
                        decoration: BoxDecoration(color: accent),
                      ),
                    ),
                  ),
                if (underlined)
                  PositionedDirectional(
                    start: AppSpacing.s,
                    end: AppSpacing.s,
                    bottom: 0,
                    child: SizedBox(
                      height: AppSizes.borderStrong,
                      child: DecoratedBox(
                        decoration: BoxDecoration(color: accent),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static double highlightAlphaFor(Brightness brightness) =>
      brightness == Brightness.dark ? 0.35 : 0.55;

  static const spokenAlpha = 0.14;

  static const pressedAlpha = 0.06;
}

class BoardTapTarget extends StatefulWidget {
  const BoardTapTarget({
    super.key,
    required this.child,
    required this.label,
    this.onTap,
    this.hint,
    this.value,
  });

  final Widget child;
  final String label;
  final String? value;
  final VoidCallback? onTap;
  final String? hint;

  @override
  State<BoardTapTarget> createState() => _BoardTapTargetState();
}

class _BoardTapTargetState extends State<BoardTapTarget> {
  bool _pressed = false;

  void _press(bool value) {
    if (_pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final onTap = widget.onTap;
    if (onTap == null) {
      return Semantics(
        label: widget.label,
        value: widget.value,
        child: widget.child,
      );
    }
    return Semantics(
      button: true,
      label: widget.label,
      value: widget.value,
      onTapHint: widget.hint,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        onTapDown: (_) => _press(true),
        onTapUp: (_) => _press(false),
        onTapCancel: () => _press(false),
        child: AnimatedContainer(
          duration: context.motion(AppMotion.instant),
          curve: AppMotion.standard,
          constraints: const BoxConstraints(minHeight: AppSizes.minTouchTarget),
          alignment: AlignmentDirectional.centerStart,
          decoration: ShapeDecoration(
            color: context.colors.onSurface.withValues(
              alpha: _pressed ? AppBoardLine.pressedAlpha : 0,
            ),
            shape: AppShapes.control,
          ),
          child: widget.child,
        ),
      ),
    );
  }
}
