import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../app_colors.dart';
import '../app_tone.dart';
import '../tokens.dart';
import 'app_card.dart';
import 'board_writing.dart';
import 'math_text.dart';

/// 板书分组：一个小标题，下面是若干行（[AppBoardLine]）。
///
/// 默认以 [tone] 区分卡片，底色用语气的淡底（`subtle`，03 第 2.1 节「淡底」）；
/// [plain] 使用连续纸面，只保留标题与间距。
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

  /// 连续纸面分组：沿用标题、间距与数学组件，不再为每个语义种类填不同底色。
  final bool plain;

  /// 参考图的手写板书，仅在讲解纸面启用。
  final bool manuscript;

  /// 正在讲的这一组：连续纸面上标题用品牌色，一眼看出讲到第几步。
  final bool active;

  /// 点标题（板书讲解的「点步骤跳转」）；可点时标题行触控高至少 48。
  final VoidCallback? onTitleTap;

  /// 读屏念的点按说明（调用方传，设计系统不带文案）。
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
    return BoardTapTarget(onTap: onTap, hint: tapHint, label: title, child: text);
  }
}

/// 板书的一行：文字或公式。
///
/// - [highlighted]：正在讲的这一行；默认提示黄，[quiet] 使用局部品牌蓝；
/// - [spoken]：讲过了；默认浅底，[quiet] 退回纸面；
/// - [underlined]：下面一条线；[circled]：圈起来。
///
/// 新出现的行淡入并轻轻上移；"减少动态效果"时直接出现。[activeLabel] 是读屏时正在讲的这一行多念的那个词。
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

  /// 内容是 LaTeX（不带 `$`），按公式排；否则是文字，文字里可以夹 `$…$`。
  final bool formula;
  final bool highlighted;
  final bool spoken;
  final bool underlined;
  final bool circled;
  final String? activeLabel;

  /// 阅读样式：正文沿用 bodyLarge，公式用 titleLarge；高亮不改变字号，讲过的行退回纸面。
  final bool quiet;

  /// 连续书写样式：手写正文、稳定字号，以笔尖代替整行底色。
  final bool manuscript;

  /// 由播放器推进，不启动独立动画；非手写板书忽略此值。
  final double writingProgress;
  final bool showPen;
  final ValueListenable<BoardWriteProgress>? writing;

  /// 点这一行（板书讲解里从写这一行的那一句接着讲）；可点时触控高至少 48。
  final VoidCallback? onTap;

  /// 读屏念的点按说明（调用方传）。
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
    // 公式只比正文稍大，保持常规字重；高亮只改颜色，避免讲到某行时字号跳动。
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

  /// 马克笔的黄在卡片底色上的透明度：亮着的要看得出来，讲过的只留一点痕迹。
  /// 深色下浅色字压在黄底上，黄底要淡一点，文字对比度才够（`app_board_test` 检查四种卡片）。
  static double highlightAlphaFor(Brightness brightness) =>
      brightness == Brightness.dark ? 0.35 : 0.55;

  static const spokenAlpha = 0.14;

  /// 按下一行 / 一个组标题时铺的那层底（正文色的透明度）。
  static const pressedAlpha = 0.06;
}

/// 板书里能点的一块（组标题、一行）：整块可点，按下时淡淡地铺一层底；触控高至少 48；
/// 读屏念 [label]（和 [value]），是按钮。[onTap] 为空时只是读屏标签，不可点。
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
