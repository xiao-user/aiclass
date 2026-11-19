import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../design_system/design_system.dart';
import '../domain/problem_text.dart';

class ProblemTableView extends StatelessWidget {
  const ProblemTableView({super.key, required this.table, this.style});

  final ProblemTableBlock table;
  final TextStyle? style;

  static const _minWeight = 2.0;
  static const _maxWeight = 8.0;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final body = style ?? context.textStyles.bodyLarge;
    final header = body?.copyWith(fontWeight: FontWeight.w600);
    final weights = [
      for (var c = 0; c < table.columns; c++)
        math.min(
          _maxWeight,
          math.max(
            _minWeight,
            table.rows.fold<double>(
              0,
              (widest, row) => math.max(widest, estimateTextWidth(row[c])),
            ),
          ),
        ),
    ];
    final grid = Table(
      columnWidths: {
        for (var c = 0; c < weights.length; c++) c: FlexColumnWidth(weights[c]),
      },
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      border: TableBorder.all(color: colors.outlineVariant),
      children: [
        for (var r = 0; r < table.rows.length; r++)
          TableRow(
            decoration: r == 0
                ? BoxDecoration(color: colors.surfaceContainer)
                : null,
            children: [
              for (var c = 0; c < table.columns; c++)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.s,
                    vertical: AppSpacing.s,
                  ),
                  child: MathText(
                    table.rows[r][c],
                    style: r == 0 ? header : body,
                    textAlign: switch (table.aligns[c]) {
                      ProblemColumnAlign.left => TextAlign.start,
                      ProblemColumnAlign.center => TextAlign.center,
                      ProblemColumnAlign.right => TextAlign.end,
                    },
                  ),
                ),
            ],
          ),
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final needed =
            table.columns * context.scaled(AppSizes.tableColumnMinWidth);
        if (needed <= constraints.maxWidth) return grid;
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(width: needed, child: grid),
        );
      },
    );
  }
}
