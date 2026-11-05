import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router/app_routes.dart';
import '../../../../core/utils/ids.dart';
import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';
import '../../../../shared/domain/problem.dart';

class ProblemExplanationRequest {
  const ProblemExplanationRequest({
    required this.problem,
    required this.direct,
    this.onShown,
  });

  final Problem problem;
  final bool direct;
  final VoidCallback? onShown;
}

/// 题目旁的统一入口。独立观看不创建本地一对一记录；已有会话则沿用其帮助账本。
class ProblemExplainButton extends StatefulWidget {
  const ProblemExplainButton({
    super.key,
    required this.problem,
    this.sessionId,
    this.enabled = true,
    this.onShown,
    this.builder,
  });

  final Problem problem;
  final String? sessionId;
  final bool enabled;
  final VoidCallback? onShown;
  final Widget Function(BuildContext, VoidCallback?)? builder;

  @override
  State<ProblemExplainButton> createState() => _ProblemExplainButtonState();
}

class _ProblemExplainButtonState extends State<ProblemExplainButton> {
  String? _id;
  bool _opening = false;

  @override
  void didUpdateWidget(ProblemExplainButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.problem != widget.problem ||
        oldWidget.sessionId != widget.sessionId) {
      _id = null;
    }
  }

  Future<void> _open() async {
    if (_opening) return;
    setState(() => _opening = true);
    final id = widget.sessionId ?? (_id ??= newId());
    try {
      await context.push(
        AppRoutes.explain(id),
        extra: ProblemExplanationRequest(
          problem: widget.problem,
          direct: widget.sessionId == null,
          onShown: () {
            if (mounted) widget.onShown?.call();
          },
        ),
      );
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder?.call(
        context,
        widget.enabled && !_opening ? _open : null,
      ) ??
      AppButton.secondary(
        onPressed: widget.enabled && !_opening ? _open : null,
        size: AppButtonSize.small,
        icon: AppIcons.play,
        label: context.l10n.explainEntry,
      );
}
