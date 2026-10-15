import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../learning/learning.dart';

/// 从结果页带回的真实变化，独立于节点的选中与前后置导航。
final graphReturnFocusProvider =
    NotifierProvider<GraphReturnFocus, MasteryChange?>(GraphReturnFocus.new);

class GraphReturnFocus extends Notifier<MasteryChange?> {
  @override
  MasteryChange? build() => null;
  void focus(MasteryChange? change) {
    if (change != null) ref.read(graphSelectionProvider.notifier).select(null);
    state = change;
  }
}

/// 图谱里当前选中的知识点（地图、列表、详情面板共用）。
final graphSelectionProvider =
    NotifierProvider.autoDispose<GraphSelection, String?>(GraphSelection.new);

class GraphSelection extends Notifier<String?> {
  @override
  String? build() => null;

  void select(String? id) => state = id;
}
