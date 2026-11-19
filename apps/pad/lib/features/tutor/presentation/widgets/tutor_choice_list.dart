import 'package:flutter/widgets.dart';

import '../../../../design_system/design_system.dart';
import '../../../../shared/domain/problem_text.dart';
import '../../domain/tutor_protocol.dart';

class TutorChoiceList extends StatelessWidget {
  const TutorChoiceList({
    super.key,
    required this.choices,
    required this.onChoose,
  });

  final List<InputChoice> choices;
  final ValueChanged<InputChoice> onChoose;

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
          final fit =
              (constraints.maxWidth + AppSpacing.xl) ~/
              (context.scaled(AppSizes.optionTileMinWidth) + AppSpacing.xl);
          final fitted = fit.clamp(1, choices.length);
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
