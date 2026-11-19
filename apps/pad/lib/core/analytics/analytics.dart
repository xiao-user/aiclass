import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../logging/app_logger.dart';

abstract interface class Analytics {
  void track(String event, [Map<String, Object?> properties = const {}]);
}

class LoggingAnalytics implements Analytics {
  final _log = AppLogger.get('analytics');

  @override
  void track(String event, [Map<String, Object?> properties = const {}]) {
    _log.info('$event $properties');
  }
}

final analyticsProvider = Provider<Analytics>((ref) => LoggingAnalytics());
