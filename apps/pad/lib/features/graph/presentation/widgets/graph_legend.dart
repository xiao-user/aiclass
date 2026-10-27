import 'package:flutter/widgets.dart';

import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';
import '../../../learning/learning.dart';

/// 固定在画布坐标系的状态图例，不随地图移动，也不占画布的布局高度。
class GraphLegend extends StatelessWidget {
  const GraphLegend({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return DecoratedBox(
      decoration: const ShapeDecoration(
        color: HubPalette.panelFill,
        shape: AppShapes.card,
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.s),
        child: Wrap(
          children: [
            for (final status in KpStatus.values)
              HubGraphLegendItem(
                label: l10n.kpStatusLabel(status),
                icon: AppIcons.filled(status.icon),
                hue: status == KpStatus.notStarted ? null : status.hue,
              ),
          ],
        ),
      ),
    );
  }
}
