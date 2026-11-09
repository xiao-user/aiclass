import 'package:flutter/widgets.dart';

import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';
import '../../../../shared/domain/problem.dart';
import '../../../../shared/widgets/problem_view.dart';
import 'problem_explain_button.dart';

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

  /// 不自己画块：放在已经是块的面板里（[ProblemPanel]）用，免得块里套一块一样大的块。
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
    // 题目卡就是一个块（取所在层的下一层）；放进已经是块的面板里时不再自己画一层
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

/// 横屏左栏：题目卡在上。
///
/// 题目卡按内容高度，最高到左栏扣掉左下角「草稿纸」悬浮按钮的位置（[AppSizes.fabClearance]）：
/// 带配图的题很高，超出的在卡片里滚动，不会被按钮盖住。卡片下面是空的——草稿纸是悬浮按钮 + 弹层
/// （`ScratchpadLayer`），不常驻。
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
    // 整个左栏是一个块（学习面板里的嵌入层）；题目卡只是里面的内容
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
