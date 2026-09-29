import 'package:flutter/material.dart';

import '../../../design_system/design_system.dart';
import '../../../l10n/l10n.dart';

/// 知识诊断（M2）。M1 只展示功能说明，方案见 docs/product/features/diagnosis.md。
class DiagnosisPage extends StatelessWidget {
  const DiagnosisPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.diagnosisTitle)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppSizes.dialogWide),
          child: Padding(
            padding: AppInsets.cardRoomy,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.radar_rounded,
                  size: AppIconSizes.hero,
                  color: context.colors.primary,
                ),
                const SizedBox(height: AppSpacing.l),
                Text(l10n.comingSoon, style: context.textStyles.headlineSmall),
                const SizedBox(height: AppSpacing.l),
                for (final line in [
                  l10n.diagnosisPoint1,
                  l10n.diagnosisPoint2,
                  l10n.diagnosisPoint3,
                ])
                  ListTile(
                    leading: const Icon(Icons.check_rounded),
                    title: Text(line, style: context.textStyles.bodyLarge),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
