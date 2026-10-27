import 'package:flutter/widgets.dart';

import '../app_colors.dart';
import '../tokens.dart';

/// 掌握度概览的核心数值。调用方提供真实值及统计口径，不在组件里计算学情。
class HubMasteryValue extends StatelessWidget {
  const HubMasteryValue({
    super.key,
    required this.value,
    required this.label,
    this.unknown = false,
  });

  final String value;
  final String label;
  final bool unknown;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '$label，$value',
    excludeSemantics: true,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          textAlign: TextAlign.center,
          style: context.textStyles.displaySmall?.copyWith(
            fontSize: unknown
                ? AppFontSizes.headlineMedium
                : AppFontSizes.masteryValue,
            height: 1.1,
            fontWeight: FontWeight.w700,
            color: HubPalette.onHub,
          ),
        ),
        Text(
          label,
          textAlign: TextAlign.center,
          style: context.textStyles.titleMedium?.copyWith(
            color: HubPalette.onHub,
          ),
        ),
      ],
    ),
  );
}
