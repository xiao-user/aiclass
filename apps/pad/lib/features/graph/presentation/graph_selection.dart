import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 图谱里当前选中的知识点（地图、列表、详情面板共用）。
final graphSelectionProvider =
    NotifierProvider.autoDispose<GraphSelection, String?>(GraphSelection.new);

class GraphSelection extends Notifier<String?> {
  @override
  String? build() => null;

  void select(String? id) => state = id;
}
