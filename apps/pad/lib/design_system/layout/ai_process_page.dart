import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show MaterialLocalizations;

import '../app_colors.dart';
import '../motion/book_glow.dart';
import '../motion/grapheme_reveal.dart';
import '../motion/pop_in.dart';
import '../motion/shimmer.dart';
import '../tokens.dart';
import '../widgets/ai_status_line.dart';
import '../widgets/app_button.dart';
import '../widgets/thinking_background.dart';
import '../window_size.dart';
import 'app_scaffold.dart';

/// 过程页里的一步：AI 正在做、或者做完了的一件事。
@immutable
class AiProcessStep {
  const AiProcessStep({
    required this.label,
    this.running = false,
    this.clean = true,
  });

  final String label;

  /// 正在做：星光 + 扫光文字；做完了是 ✓（或者 [clean] 为 false 时的提示图标）。
  final bool running;

  /// 没有失败、也没有转到后台继续。
  final bool clean;
}

/// 全屏 AI 过程页：讲题前的「正在理解你的问题」、练习的「正在出题」都用它，样子相同、只是内容不同
/// （docs/tech/loading-components.md「全屏 AI 过程页」、03-design-system 第 3.4 节）。
///
/// - 背景固定是有颜色的雾面 [ThinkingBackground]；没有顶栏，返回是左上角悬浮的白底圆按钮
/// - 窗口宽 ≥ 840 左右排：左边书本动画、标题、[subtitle]；右边从上到下是 [steps] 的卡片和 [content]
///   （一般是 [AiProcessCard]），两张卡同一种样子；两栏上下居中，左边放不下时只滚左边
/// - 更窄时、或者没有 [content] 时上下排（书本、标题、步骤卡、[content] 依次往下），整页可以滚动
/// - [announce] 是读屏播报（标题和正在做的那一步），默认读 [title]
///
/// 盖在别的页面上面时（讲题），整页都接住点击，点到空白处不会落到下面的页面上。
class AiProcessPage extends StatelessWidget {
  const AiProcessPage({
    super.key,
    required this.title,
    required this.onBack,
    this.subtitle,
    this.steps = const [],
    this.content,
    this.announce,
  });

  final String title;
  final String? subtitle;
  final List<AiProcessStep> steps;
  final Widget? content;
  final String? announce;
  final VoidCallback onBack;

  /// 左右两栏的宽度比（左 : 右）。
  static const int _leftFlex = 5;
  static const int _rightFlex = 6;

  /// 返回按钮占的一条：按钮离边 [AppSpacing.l]，内容和它再隔 [AppSpacing.l]。
  static const double _backLane =
      AppSpacing.l + AppSizes.minTouchTarget + AppSpacing.l;

  @override
  Widget build(BuildContext context) {
    final header = Semantics(
      liveRegion: true,
      excludeSemantics: true,
      label: announce ?? title,
      child: _Header(title: title, subtitle: subtitle),
    );
    final right = content;
    final body = context.windowSize.atLeastExpanded && right != null
        ? _wide(
            header,
            _progress(context, const EdgeInsets.only(bottom: AppSpacing.l)),
            right,
          )
        : _narrow(
            header,
            _progress(context, const EdgeInsets.only(top: AppSpacing.xl)),
            right,
          );
    return AppScaffold(
      showHeader: false,
      background: const ThinkingBackground(),
      body: SafeArea(
        child: Stack(
          children: [
            Positioned.fill(child: body),
            Positioned(
              top: AppSpacing.l,
              left: AppSpacing.l,
              child: AppIconButton(
                kind: AppIconButtonKind.paper,
                icon: AppIcons.arrowBack,
                tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                onPressed: onBack,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 步骤卡：步骤是陆续到的，卡片第一次出现、多一行时让高度慢慢变过去，不把旁边或下面的内容一下子顶开。
  /// [padding] 是它和标题（上下排）或右边内容卡（左右排）之间的空隙，没有步骤时一起收起。
  Widget _progress(BuildContext context, EdgeInsets padding) => AnimatedSize(
    duration: context.motion(AppMotion.normal),
    curve: AppMotion.standard,
    alignment: Alignment.topCenter,
    child: steps.isEmpty
        ? const SizedBox(width: double.infinity)
        : Padding(
            padding: padding,
            child: StaggerIn(index: 0, child: _Steps(steps: steps)),
          ),
  );

  /// 左右排：左边书本和标题，右边步骤卡在上、内容卡在下（内容卡用右栏剩下的高度）；两栏都在返回按钮
  /// 那一条的右边开始（右边对称留同样宽），上下居中。
  Widget _wide(Widget header, Widget progress, Widget right) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppSizes.processMaxWidth),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: _backLane,
            vertical: AppSpacing.xxl,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: _leftFlex,
                child: _CenteredScroll(child: header),
              ),
              const SizedBox(width: AppSpacing.xxl),
              Expanded(
                flex: _rightFlex,
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      progress,
                      Flexible(child: right),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 上下排：内容在返回按钮下面开始，放得下时上下居中，放不下整页滚动。
  Widget _narrow(Widget header, Widget progress, Widget? below) {
    return _CenteredScroll(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.l,
        _backLane,
        AppSpacing.l,
        AppSpacing.xxl,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppSizes.preparingMaxWidth),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            header,
            progress,
            if (below != null) ...[const SizedBox(height: AppSpacing.l), below],
          ],
        ),
      ),
    );
  }
}

/// 书本动画 + 标题（扫光、逐字出现）+ 一行说明。
class _Header extends StatelessWidget {
  const _Header({required this.title, required this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final styles = context.textStyles;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: BookGlow(
            size: context.windowSize.isCompact
                ? AppSizes.preparingBookCompact
                : AppSizes.preparingBook,
          ),
        ),
        const SizedBox(height: AppSpacing.l),
        Shimmer(
          baseColor: colors.onSurface,
          highlightColor: colors.primary,
          child: GraphemeRevealText.text(
            title,
            style: styles.headlineSmall,
            textAlign: TextAlign.center,
          ),
        ),
        if (subtitle case final text?) ...[
          const SizedBox(height: AppSpacing.s),
          Text(
            text,
            textAlign: TextAlign.center,
            style: styles.bodyMedium?.copyWith(color: colors.onSurfaceVariant),
          ),
        ],
      ],
    );
  }
}

/// AI 做到哪一步：做完的打 ✓，正在做的是星光 + 扫光文字，新来的一行从下方升起、逐字显示。
/// 和 [AiProcessCard] 同一种卡片（块层底色、同样的形状和内边距），左右排时两张叠在右栏。
class _Steps extends StatelessWidget {
  const _Steps({required this.steps});

  final List<AiProcessStep> steps;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: context.colors.surfaceContainerLowest,
        shape: AppShapes.card,
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.l),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 按位置认一行：同一步换了说法或状态时，还是同一行文字在变（逐字显示），不重新升起一遍
            for (final (index, step) in steps.indexed)
              KeyedSubtree(
                key: ValueKey(index),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                  child: StaggerIn(
                    index: 0,
                    child: AiStatusLine(
                      label: step.label,
                      running: step.running,
                      style: context.textStyles.bodyMedium,
                      doneIcon: step.clean ? AppIcons.check : AppIcons.hint,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// 放得下时上下居中，放不下就滚动。
class _CenteredScroll extends StatelessWidget {
  const _CenteredScroll({required this.child, this.padding = EdgeInsets.zero});

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        padding: padding,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: (constraints.maxHeight - padding.vertical).clamp(
              0,
              double.infinity,
            ),
          ),
          child: Center(child: child),
        ),
      ),
    );
  }
}

/// 过程页右边（窄窗口在下面）的卡片：标题、一行真实数据（[meta]），下面是 [child]。
///
/// 内容太高时：[fade] 为 true 裁掉并在底边渐隐（这页是"看"的，不在里面滚动）；为 false 时整体缩小
/// 放进去（原题照片）。左右排时最高到右栏除去步骤卡剩下的高度，上下排时最高到窗口高的 38%。
class AiProcessCard extends StatelessWidget {
  const AiProcessCard({
    super.key,
    required this.title,
    required this.child,
    this.meta,
    this.fade = true,
  });

  final String title;
  final String? meta;
  final Widget child;
  final bool fade;

  /// 上下排时卡片内容最高占窗口高度的多少。
  static const double stackedShare = 0.38;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final styles = context.textStyles;
    return LayoutBuilder(
      builder: (context, constraints) {
        // 左右排时外面给了栏高：内容用剩下的高度；上下排在滚动视图里，高度不限，按窗口高度的一部分
        final bounded = constraints.hasBoundedHeight;
        final limit = bounded
            ? double.infinity
            : MediaQuery.sizeOf(context).height * stackedShare;
        final Widget body = fade
            ? _FadedClip(
                maxHeight: limit,
                fade: colors.surfaceContainerLowest,
                child: child,
              )
            : ConstrainedBox(
                constraints: BoxConstraints(maxHeight: limit),
                child: Center(heightFactor: 1, child: child),
              );
        return DecoratedBox(
          decoration: ShapeDecoration(
            color: colors.surfaceContainerLowest,
            shape: AppShapes.card,
          ),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.l),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(title, style: styles.titleMedium),
                if (meta case final text?) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    text,
                    style: styles.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.m),
                if (bounded) Flexible(child: body) else body,
              ],
            ),
          ),
        );
      },
    );
  }
}

/// 内容超过 [maxHeight]（或外面给的高度）时裁掉多出来的，并在底边渐隐成 [fade] 色；没超过就原样显示。
class _FadedClip extends StatefulWidget {
  const _FadedClip({
    required this.maxHeight,
    required this.fade,
    required this.child,
  });

  final double maxHeight;
  final Color fade;
  final Widget child;

  @override
  State<_FadedClip> createState() => _FadedClipState();
}

class _FadedClipState extends State<_FadedClip> {
  bool _overflows = false;

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (notification) {
        final overflows = notification.metrics.maxScrollExtent > 0;
        if (overflows != _overflows) setState(() => _overflows = overflows);
        return false;
      },
      child: Stack(
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: widget.maxHeight),
            child: SingleChildScrollView(
              physics: const NeverScrollableScrollPhysics(),
              child: widget.child,
            ),
          ),
          if (_overflows)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: AppSpacing.xxl,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [widget.fade.withValues(alpha: 0), widget.fade],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
