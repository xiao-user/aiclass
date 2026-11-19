import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../learning/learning.dart';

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

final graphSelectionProvider =
    NotifierProvider.autoDispose<GraphSelection, String?>(GraphSelection.new);

class GraphSelection extends Notifier<String?> {
  @override
  String? build() => null;

  void select(String? id) => state = id;
}
