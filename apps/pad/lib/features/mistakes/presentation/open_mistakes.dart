import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../domain/mistake_filter.dart';
import 'mistake_book_controller.dart';

/// 打开错题列表，只看一个知识点的错题。答疑的「下一步」卡片用它（docs/product/features/ask.md）。
///
/// 筛选设在进入之前：错题列表页打开时就按这个知识点过滤。
void openMistakesFor(BuildContext context, WidgetRef ref, String kpId) {
  ref
      .read(mistakeFilterProvider.notifier)
      .update((_) => MistakeFilter(knowledgePointId: kpId));
  ref.read(selectedMistakeIdProvider.notifier).select(null);
  context.push(AppRoutes.mistakeList);
}
