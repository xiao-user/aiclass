import 'package:flutter/widgets.dart';

import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';
import '../../../../shared/domain/problem.dart';
import '../../../../shared/widgets/problem_view.dart';
import 'problem_explain_button.dart';

class ProblemCard extends StatelessWidget {
  const ProblemCard({
    super.key,
    required this.problem,
    this.collapsed = false,
    this.onToggle,
    this.maxHeight,
    this.sessionId,
    this.explainEnabled = true,
    this.bare = false,
  });

  final Problem problem;
  final bool collapsed;
  final VoidCallback? onToggle;
  final double? maxHeight;
  final String? sessionId;
  final bool explainEnabled;

  final bool bare;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scrollWhole =
        maxHeight != null &&
        maxHeight! <
            context.scaled(AppSizes.minTouchTarget * 2) +
                AppInsets.card.vertical +
                AppSpacing.s * 2 +
                AppSizes.pressDepth;
    final view = ProblemView(
      problem: problem,
      showImage: !collapsed,
      maxLines: collapsed ? 1 : null,
    );
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Text(l10n.tutorProblemTitle, style: context.textStyles.titleMedium),
            const Spacer(),
            if (onToggle != null)
              AppButton.text(
                onPressed: onToggle,
                size: AppButtonSize.small,
                icon: collapsed ? AppIcons.expandMore : AppIcons.expandLess,
                label: collapsed ? l10n.commonExpand : l10n.commonCollapse,
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.s),
        if (maxHeight == null || scrollWhole)
          view
        else
          Flexible(child: SingleChildScrollView(child: view)),
        const SizedBox(height: AppSpacing.s),
        ProblemExplainButton(
          problem: problem,
          sessionId: sessionId,
          enabled: explainEnabled,
        ),
      ],
    );
    final card = bare
        ? Padding(padding: AppInsets.card, child: content)
        : AppCard(child: content);
    final limit = maxHeight;
    return limit == null
        ? card
        : ConstrainedBox(
            constraints: BoxConstraints(maxHeight: limit),
            child: scrollWhole ? SingleChildScrollView(child: card) : card,
          );
  }
}

class ProblemPanel extends StatelessWidget {
  const ProblemPanel({
    super.key,
    required this.problem,
    this.sessionId,
    this.explainEnabled = true,
  });

  final Problem problem;
  final String? sessionId;
  final bool explainEnabled;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.only(bottom: AppSizes.fabClearance),
      child: LayoutBuilder(
        builder: (context, constraints) => Align(
          alignment: Alignment.topCenter,
          child: ProblemCard(
            problem: problem,
            sessionId: sessionId,
            explainEnabled: explainEnabled,
            maxHeight: constraints.maxHeight,
            bare: true,
          ),
        ),
      ),
    );
  }
}
