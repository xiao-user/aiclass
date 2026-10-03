import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../design_system/design_system.dart';
import '../domain/problem_text.dart';

/// 题干里的数据表（统计题、函数题常见）：表头有底色，格子里的公式照常排版。
///
/// 列宽按内容的多少分（汉字多的列宽一些，数字的列窄一些），铺满卡片，格子里的文字换行；
/// 列太多、每列不到 [AppSizes.tableColumnMinWidth] 时，表格改成横向滑动。
/// （不用 `IntrinsicColumnWidth`：它要每个格子报告"自然宽度"，而公式组件里有些写法
/// `\left(\frac{1}{3}\right)^{-1}` 做不到，整张表会布局失败。）
class ProblemTableView extends StatelessWidget {
  const ProblemTableView({super.key, required this.table, this.style});

  final ProblemTableBlock table;
  final TextStyle? style;

  /// 每列分到的份额：这一列里最宽的格子（估算）占几个汉字宽，最少 [_minWeight]（窄数字也要放得下
  /// "−2" 这样的带符号数，不能折行）、最多 [_maxWeight]。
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
