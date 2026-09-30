import 'package:flutter/material.dart';

import '../../design_system/design_system.dart';
import '../../l10n/l10n.dart';
import 'ink_controller.dart';
import 'ink_surface.dart';
import 'ink_toolbar.dart';

/// 草稿纸卡片：标题 + 工具栏 + 画布。讲题和复习共用。
class ScratchpadCard extends StatelessWidget {
  const ScratchpadCard({super.key, required this.controller, this.onClose});

  final InkController controller;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.l,
              AppSpacing.s,
              AppSpacing.s,
              AppSpacing.xs,
            ),
            child: Row(
              children: [
                Text(
                  context.l10n.tutorScratchpad,
                  style: context.textStyles.titleSmall,
                ),
                const SizedBox(width: AppSpacing.s),
                Expanded(child: InkToolbar(controller: controller)),
                if (onClose != null)
                  AppIconButton(
                    tooltip: context.l10n.commonClose,
                    onPressed: onClose,
                    icon: Icons.close_rounded,
                  ),
              ],
            ),
          ),
          const Divider(),
          Expanded(child: InkSurface(controller: controller)),
        ],
      ),
    );
  }
}
