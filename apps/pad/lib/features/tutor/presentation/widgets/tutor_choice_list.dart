import 'package:flutter/widgets.dart';

import '../../../../design_system/design_system.dart';
import '../../../../shared/domain/problem_text.dart';
import '../../domain/tutor_protocol.dart';

/// 选项：和练习里一样的选项块（字母徽章 + 内容，有底边、按下去会下沉）。
/// 都很短（一个数、简单的式子）就排成一排等宽的块，放不下的换行；只要有一个长的
/// （整句话、长公式），就改成一行一个整行的块：文字能换行，不会冲出屏幕（真题的选项常常是一整句话）。
/// 选项很长、很多时，选项区最多占窗口高度的一部分，在里面滚动，留出对话区。
class TutorChoiceList extends StatelessWidget {
  const TutorChoiceList({
    super.key,
    required this.choices,
    required this.onChoose,
  });

  final List<InputChoice> choices;
  final ValueChanged<InputChoice> onChoose;

  /// 选项的大致宽度（以一个汉字的宽度为 1）不超过这么多，才排成一排等宽的块。
  static const _compactWidth = 8.0;

  Widget _tile(InputChoice choice) => AppOptionTile(
    tutor: true,
    letter: choice.key.toUpperCase(),
    content: MathText(choice.text),
    visual: OptionVisual.idle,
    onTap: () => onChoose(choice),
    semanticsLabel:
        '${choice.key.toUpperCase()}，${choice.text.replaceAll(r'$', '')}',
  );

  @override
  Widget build(BuildContext context) {
    final compact = choices.every(
      (c) => estimateTextWidth(c.text) <= _compactWidth,
    );
    if (compact) {
      return LayoutBuilder(
        builder: (context, constraints) {
          // 一排放几块：每块不窄于 optionTileMinWidth，块数不超过选项数
          final fit =
              (constraints.maxWidth + AppSpacing.xl) ~/
              (context.scaled(AppSizes.optionTileMinWidth) + AppSpacing.xl);
          final fitted = fit.clamp(1, choices.length);
          // Four choices use a balanced two-by-two grid instead of an orphan row.
          final columns = choices.length == 4 && fitted == 3 ? 2 : fitted;
          final width =
              (constraints.maxWidth - AppSpacing.xl * (columns - 1)) / columns;
          return Wrap(
            spacing: AppSpacing.xl,
            runSpacing: AppSpacing.xl,
            children: [
              for (final choice in choices)
                SizedBox(width: width, child: _tile(choice)),
            ],
          );
        },
      );
    }
    // The existing action area owns scrolling for the AI-provided choices.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final choice in choices) ...[
          _tile(choice),
          const SizedBox(height: AppSpacing.s),
        ],
      ],
    );
  }
}
