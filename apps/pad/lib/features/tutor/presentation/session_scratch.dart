import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../../shared/ink/ink_controller.dart';
import '../domain/tutor_repositories.dart';

/// 一次讲题的草稿纸：笔迹的读取和保存（落笔后 800 ms 存一次，离开时补存）。
///
/// 讲题页一页一张纸；拍题讲题页每道题一张纸，各有各的 [controller]。
class SessionScratch {
  SessionScratch(this._store, this.sessionId) {
    unawaited(_load());
  }

  static const _saveDelay = Duration(milliseconds: 800);

  final TutorSessionRepository _store;
  final String sessionId;
  final controller = InkController();

  /// 这次讲题输入框里还没发出去的字：草稿纸「识别」把文字放进这里
  /// （docs/product/features/tutor.md「草稿纸识别」）。拍题讲题页每道题各一个，切题时各题的输入保留。
  final draft = TextEditingController();
  Timer? _saveTimer;
  bool _disposed = false;

  Future<void> _load() async {
    final strokes = await _store.loadScratch(sessionId);
    if (_disposed) return;
    controller
      ..load(strokes)
      ..onCommitted = () {
        _saveTimer?.cancel();
        _saveTimer = Timer(_saveDelay, _save);
      };
  }

  void _save() => unawaited(_store.saveScratch(sessionId, controller.strokes));

  void dispose() {
    _disposed = true;
    if (_saveTimer?.isActive ?? false) _save();
    _saveTimer?.cancel();
    controller.dispose();
    draft.dispose();
  }
}
