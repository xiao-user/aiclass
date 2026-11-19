import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';
import '../../../../shared/ink/ink_canvas.dart';
import '../../data/mistake_providers.dart';

class MistakeDraftCard extends ConsumerWidget {
  const MistakeDraftCard({super.key, required this.sessionId});

  final String? sessionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = sessionId;
    if (id == null) return const SizedBox.shrink();
    final strokes = ref.watch(mistakeDraftProvider(id)).value;
    if (strokes == null || strokes.isEmpty) return const SizedBox.shrink();
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.m),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.mistakesDraftTitle, style: context.textStyles.titleSmall),
            const SizedBox(height: AppSpacing.s),
            Semantics(
              label: l10n.mistakesDraftSemantics(strokes.length),
              image: true,
              excludeSemantics: true,
              child: InkThumbnail(strokes: strokes),
            ),
          ],
        ),
      ),
    );
  }
}
