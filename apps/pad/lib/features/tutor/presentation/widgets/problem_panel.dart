import 'package:flutter/widgets.dart';

import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';
import '../../../../shared/domain/problem.dart';
import '../../../../shared/ink/ink_controller.dart';
import '../../../../shared/ink/scratchpad_card.dart';
import '../../../../shared/widgets/problem_view.dart';

/// 题目卡。竖屏时可以折叠成一行，给对话区腾出空间。
///
/// 带配图的题、长题比较高：给了 [maxHeight] 就在这个高度内滚动（标题和"收起"固定在上面），
/// 不会把对话区和输入区挤没。
class ProblemCard extends StatelessWidget {
  const ProblemCard({
    super.key,
    required this.problem,
    this.collapsed = false,
    this.onToggle,
    this.maxHeight,
  });

  final Problem problem;
  final bool collapsed;
  final VoidCallback? onToggle;
  final double? maxHeight;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final view = ProblemView(
      problem: problem,
      showImage: !collapsed,
      maxLines: collapsed ? 1 : null,
    );
    final card = AppCard(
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
                  icon: collapsed ? AppIcons.expandMore : AppIcons.expandLess,
                  label: collapsed ? l10n.commonExpand : l10n.commonCollapse,
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.s),
          if (maxHeight == null)
            view
          else
            Flexible(child: SingleChildScrollView(child: view)),
        ],
      ),
    );
    final limit = maxHeight;
    return limit == null
        ? card
        : ConstrainedBox(
            constraints: BoxConstraints(maxHeight: limit),
            child: card,
          );
  }
}

/// 横屏左栏：题目卡在上，草稿纸在下（常驻）。
///
/// 题目卡按内容高度，最多占左栏的 [_cardShare]（带配图的题很高，超出的在卡片里滚动）；
/// 草稿纸拿走剩下的全部：短题给它更多地方写。
class ProblemPanel extends StatelessWidget {
  const ProblemPanel({super.key, required this.problem, required this.scratch});

  final Problem problem;
  final InkController scratch;

  static const _cardShare = 0.62;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.l),
      child: LayoutBuilder(
        builder: (context, constraints) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ProblemCard(
              problem: problem,
              maxHeight: constraints.maxHeight * _cardShare,
            ),
            const SizedBox(height: AppSpacing.m),
            Expanded(child: ScratchpadCard(controller: scratch)),
          ],
        ),
      ),
    );
  }
}
