import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../domain/mistake_filter.dart';
import 'mistake_book_controller.dart';

void openMistakesFor(BuildContext context, WidgetRef ref, String kpId) {
  ref
      .read(mistakeFilterProvider.notifier)
      .update((_) => MistakeFilter(knowledgePointId: kpId));
  ref.read(selectedMistakeIdProvider.notifier).select(null);
  context.push(AppRoutes.mistakeList);
}
