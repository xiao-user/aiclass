import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../../shared/ink/ink_controller.dart';
import '../domain/tutor_repositories.dart';

class SessionScratch {
  SessionScratch(this._store, this.sessionId) {
    unawaited(_load());
  }

  static const _saveDelay = Duration(milliseconds: 800);

  final TutorSessionRepository _store;
  final String sessionId;
  final controller = InkController();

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
