import 'package:flutter/widgets.dart';

import '../../design_system/design_system.dart';
import '../domain/problem.dart';
import 'problem_view.dart';

class ProblemSnippet extends StatelessWidget {
  const ProblemSnippet({
    super.key,
    required this.problem,
    required this.maxLines,
  });

  final Problem problem;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final line =
            MediaQuery.textScalerOf(context).scale(AppFontSizes.bodyMedium) *
            1.55;
        var lines = maxLines;
        if (constraints.maxHeight.isFinite) {
          if (constraints.maxHeight < line) return const SizedBox.shrink();
          lines = (constraints.maxHeight / line).floor().clamp(1, maxLines);
        }
        return ClipRect(
          child: OverflowBox(
            alignment: AlignmentDirectional.topStart,
            maxHeight: double.infinity,
            child: ProblemView(
              problem: problem,
              maxLines: lines,
              style: context.textStyles.bodyMedium?.copyWith(
                color: context.hubBlockSecondary,
              ),
            ),
          ),
        );
      },
    );
  }
}
