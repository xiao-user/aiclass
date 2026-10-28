import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';
import '../../../../shared/ink/ink_canvas.dart';
import '../../data/mistake_providers.dart';

/// 「你当时的草稿」：讲题时学生在草稿纸上写的笔迹，缩略图、只读、纯本地读取和绘制
/// （docs/product/features/mistakes.md「当时的草稿」）。
///
/// 没有来源讲题会话、没写过、读不到（学生删了这次讲题）时什么都不显示，连上面的间隔也不留，
/// 所以调用方不用自己判断有没有。草稿里可能写着答案，调用方要等答案揭开以后才放它。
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
            // 笔迹是图，读屏读不出内容：只告诉他有多少笔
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
