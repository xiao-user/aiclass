import 'package:flutter/material.dart';

import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';
import '../../../../shared/domain/problem.dart';
import '../../../../shared/ink/ink_controller.dart';
import '../../../../shared/ink/scratchpad_card.dart';
import '../../../../shared/widgets/problem_view.dart';

/// 题目卡。竖屏时可以折叠成一行，给对话区腾出空间。
class ProblemCard extends StatelessWidget {
  const ProblemCard({
    super.key,
    required this.problem,
    this.collapsed = false,
    this.onToggle,
  });

  final Problem problem;
  final bool collapsed;
  final VoidCallback? onToggle;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Text(
                l10n.tutorProblemTitle,
                style: context.textStyles.titleMedium,
              ),
              const Spacer(),
              if (onToggle != null)
                AppButton.text(
                  onPressed: onToggle,
                  size: AppButtonSize.small,
                  icon: collapsed
                      ? Icons.expand_more_rounded
                      : Icons.expand_less_rounded,
                  label: collapsed ? l10n.commonExpand : l10n.commonCollapse,
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.s),
          ProblemView(
            problem: problem,
            showImage: !collapsed,
            maxLines: collapsed ? 1 : null,
          ),
        ],
      ),
    );
  }
}

/// 横屏左栏：题目卡在上，草稿纸在下（常驻）。
class ProblemPanel extends StatelessWidget {
  const ProblemPanel({super.key, required this.problem, required this.scratch});

  final Problem problem;
  final InkController scratch;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.l),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: SingleChildScrollView(child: ProblemCard(problem: problem)),
          ),
          const SizedBox(height: AppSpacing.m),
          Expanded(child: ScratchpadCard(controller: scratch)),
        ],
      ),
    );
  }
}
