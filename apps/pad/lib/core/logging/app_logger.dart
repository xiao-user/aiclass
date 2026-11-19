import 'dart:collection';
import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';

abstract final class AppLogger {
  static const int _bufferSize = 300;
  static final ListQueue<LogRecord> _recent = ListQueue<LogRecord>();
  static bool _configured = false;

  static void setup({required bool verbose}) {
    if (_configured) return;
    _configured = true;
    Logger.root.level = verbose ? Level.ALL : Level.INFO;
    Logger.root.onRecord.listen((record) {
      if (_recent.length >= _bufferSize) _recent.removeFirst();
      _recent.addLast(record);
      if (verbose) {
        debugPrint(
          '[${record.level.name}] ${record.loggerName}: ${record.message}'
          '${record.error == null ? '' : ' — ${record.error}'}',
        );
      }
      developer.log(
        record.message,
        time: record.time,
        level: record.level.value,
        name: record.loggerName,
        error: record.error,
        stackTrace: record.stackTrace,
      );
    });
  }

  static Logger get(String name) => Logger(name);

  static List<LogRecord> get recent => List.unmodifiable(_recent);
}
