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

/// 全屏过程页（共用的 [AiProcessPage]，和练习的「正在出题」同一套样子）：左边（窄窗在上面）是书本动画、
/// "正在理解你的问题"和 AI 做到哪一步，右边（窄窗在下面）是题目（有原图用原图，没有就是题干、配图和选项）。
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
    final steps = [
      for (final item in activities)
        AiProcessStep(
          label: l10n.activityLine(item),
          running: item.state == 'running',
          clean: item.state != 'failed' && item.state != 'background',
        ),
      if (activities.isEmpty && (statusText?.isNotEmpty ?? false))
        AiProcessStep(label: statusText!, running: true),
    ];
    final current = steps.where((step) => step.running).lastOrNull;
    final path = problem.imagePath;
    return AiProcessPage(
      title: l10n.tutorPreparingTitle,
      subtitle: l10n.tutorPreparingSubtitle,
      announce: current == null
          ? l10n.tutorPreparingTitle
          : l10n.tutorPreparingAnnounce(current.label),
      steps: steps,
      onBack: onBack,
      // 题目：这页是"看"的，不是"读"的——原图整张缩进来，题干放不下的往下渐隐
      content: AiProcessCard(
        title: l10n.tutorProblemTitle,
        fade: path == null,
        child: path != null
            ? ProblemImage(relativePath: path)
            : ProblemView(problem: problem),
      ),
    );
  }
}
