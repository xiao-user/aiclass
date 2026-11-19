import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';
import '../../../../shared/domain/problem.dart';
import '../../../../shared/widgets/problem_view.dart';
import '../../domain/tutor_protocol.dart';
import '../tutor_labels.dart';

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
  static const double _leaveScale = 1.04;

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
