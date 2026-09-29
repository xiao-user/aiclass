import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../logging/app_logger.dart';

/// 埋点接口。事件名用 snake_case，与各功能文档中的"埋点"一节保持一致。
///
/// M1 先输出到日志；接入国内统计 SDK 时新增一个实现并替换 [analyticsProvider] 即可。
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
