import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';
import '../../../../shared/domain/problem.dart';
import '../../../../shared/widgets/problem_view.dart';
import '../../domain/tutor_protocol.dart';
import '../tutor_labels.dart';

/// 讲解前的全屏 AI 过程页盖在讲题页上面（docs/product/features/tutor.md「讲解前的全屏 AI 过程页」）。
///
/// [active] 为 true 时盖住整个讲题页；变成 false（第一段讲解到了、出错、被中断）时淡出并轻微放大，
/// 露出下面已经就位的讲题页，淡出期间不挡点击。"减少动态效果"时直接撤掉。
/// 不额外多等，也不按定时器演一段假的进度。
class TutorPreparingOverlay extends StatefulWidget {
  const TutorPreparingOverlay({
    super.key,
    required this.active,
    required this.problem,
    required this.activities,
    required this.onBack,
    this.statusText,
  });

  final bool active;
  final Problem problem;
  final List<TutorActivity> activities;
  final String? statusText;
  final VoidCallback onBack;

  @override
  State<TutorPreparingOverlay> createState() => _TutorPreparingOverlayState();
}

class _TutorPreparingOverlayState extends State<TutorPreparingOverlay>
    with SingleTickerProviderStateMixin {
  /// 淡出时放大到这个倍数。
  static const double _leaveScale = 1.04;

  /// 0：全屏页完整盖着；1：已经淡出。
  late final AnimationController _leave = AnimationController(
    vsync: this,
    duration: AppMotion.normal,
  );
  late final Animation<double> _fade = _leave.drive(
    Tween(begin: 1.0, end: 0.0).chain(CurveTween(curve: AppMotion.standard)),
  );
  late final Animation<double> _grow = _leave.drive(
    Tween(
      begin: 1.0,
      end: _leaveScale,
    ).chain(CurveTween(curve: AppMotion.standard)),
  );

  /// 全屏页还在屏幕上（含淡出的这一小段）。
  late bool _shown = widget.active;

  @override
  void initState() {
    super.initState();
    _leave.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        setState(() => _shown = false);
      }
    });
  }

  @override
  void didUpdateWidget(TutorPreparingOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active == oldWidget.active) return;
    if (widget.active) {
      // 重试之后又在等第一段讲解：重新盖上
      _leave.value = 0;
      _shown = true;
    } else if (_shown) {
      if (context.reduceMotion) {
        _shown = false;
      } else {
        unawaited(_leave.forward());
      }
    }
  }

  @override
  void dispose() {
    _leave.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_shown) return const SizedBox.shrink();
    return IgnorePointer(
      ignoring: !widget.active,
      child: FadeTransition(
        opacity: _fade,
        child: ScaleTransition(
          scale: _grow,
          child: TutorPreparingView(
            problem: widget.problem,
            activities: widget.activities,
            statusText: widget.statusText,
            onBack: widget.onBack,
          ),
        ),
      ),
    );
  }
}

/// 全屏过程页：上面是 AI 的星光和"正在理解你的问题"，中间是 AI 做到哪一步，下面是题目
/// （有原图用原图，没有就是题干、配图和选项）。内容居中，窄窗撑满，整页可滚动。
///
/// 步骤是真实的运行活动（和讲题页的思考行同一份 [TutorActivity]、同一套标签）；
/// 网关还没有发出任何活动时不编造步骤：有一句状态说明（"正在看题…"）就显示它，没有就只有标题。
class TutorPreparingView extends StatelessWidget {
  const TutorPreparingView({
    super.key,
    required this.problem,
    required this.activities,
    required this.onBack,
    this.statusText,
  });

  final Problem problem;
  final List<TutorActivity> activities;
  final String? statusText;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final styles = context.textStyles;
    final steps = [
      for (final item in activities)
        _Step(
          id: item.id,
          label: l10n.activityLine(item),
          running: item.state == 'running',
          clean: item.state != 'failed' && item.state != 'background',
        ),
      if (activities.isEmpty && (statusText?.isNotEmpty ?? false))
        _Step(id: 'status', label: statusText!, running: true, clean: true),
    ];
    final current = steps.where((step) => step.running).lastOrNull;
    // 盖在讲题页上面：整页都接住点击，点到空白处不会落到下面的讲题页上（`AppScaffold` 已经是这样，
    // 有测试守着）
    return AppScaffold(
      background: const ThinkingBackground(),
      leading: AppIconButton(
        tooltip: l10n.commonBack,
        icon: AppIcons.arrowBack,
        onPressed: onBack,
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.l),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppSizes.preparingMaxWidth,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  liveRegion: true,
                  excludeSemantics: true,
                  label: current == null
                      ? l10n.tutorPreparingTitle
                      : l10n.tutorPreparingAnnounce(current.label),
                  child: Column(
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
                          l10n.tutorPreparingTitle,
                          style: styles.headlineSmall,
                          textAlign: TextAlign.center,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.s),
                      Text(
                        l10n.tutorPreparingSubtitle,
                        textAlign: TextAlign.center,
                        style: styles.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                // 步骤是陆续到的：卡片第一次出现、多一行时让高度慢慢变过去，
                // 不要把题目卡一下子顶下去（看起来像两块 loading 在切换）
                AnimatedSize(
                  duration: context.motion(AppMotion.normal),
                  curve: AppMotion.standard,
                  alignment: Alignment.topCenter,
                  child: steps.isEmpty
                      ? const SizedBox(width: double.infinity)
                      : Padding(
                          padding: const EdgeInsets.only(top: AppSpacing.xl),
                          child: StaggerIn(
                            index: 0,
                            child: _Steps(
                              steps: steps,
                              style: styles.bodyMedium,
                            ),
                          ),
                        ),
                ),
                const SizedBox(height: AppSpacing.l),
                _ProblemCard(problem: problem),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 过程页里的一行。
class _Step {
  const _Step({
    required this.id,
    required this.label,
    required this.running,
    required this.clean,
  });

  final String id;
  final String label;
  final bool running;

  /// 没有失败，也没有转到后台继续：做完了打 ✓，失败、转到后台的换成别的图标。
  final bool clean;
}

/// AI 做到哪一步：做完的打 ✓，正在做的是星光 + 扫光文字，新来的一行从下方升起、逐字显示。
class _Steps extends StatelessWidget {
  const _Steps({required this.steps, required this.style});

  final List<_Step> steps;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: context.colors.surfaceContainerLowest.withValues(alpha: 0.7),
        shape: AppShapes.card,
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.l),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 按位置认一行，不按活动 id：网关把「正在看题…」换成第一条真实活动、
            // 或者同一步换了状态时，还是同一行文字在变（逐字显示），不重新升起一遍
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
                      style: style,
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

/// 题目：有原图用原图，没有就是题干结构（题干含公式和表格、配图、选项，排法和讲题页左边一样）。
/// 最高是窗口高度的一部分，放不下的往下渐隐：这页是"看"的，不是"读"的，不在里面滚动。
class _ProblemCard extends StatelessWidget {
  const _ProblemCard({required this.problem});

  final Problem problem;

  /// 题目卡最高占窗口高度的多少。
  static const double _maxShare = 0.38;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final limit = MediaQuery.sizeOf(context).height * _maxShare;
    final path = problem.imagePath;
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
            Text(
              context.l10n.tutorProblemTitle,
              style: context.textStyles.titleMedium,
            ),
            const SizedBox(height: AppSpacing.s),
            if (path != null)
              Center(
                child: ProblemImage(relativePath: path, maxHeight: limit),
              )
            else
              _FadedClip(
                maxHeight: limit,
                fade: colors.surfaceContainerLowest,
                child: ProblemView(problem: problem),
              ),
          ],
        ),
      ),
    );
  }
}

/// 内容超过 [maxHeight] 时裁掉多出来的，并在底边渐隐成 [fade] 色；没超过就原样显示。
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
