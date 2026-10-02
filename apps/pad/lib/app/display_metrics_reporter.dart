import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/analytics/analytics.dart';
import '../core/platform/display_info.dart';
import '../design_system/design_system.dart';

/// 启动后上报一次 `display_metrics`：机型、真实 ppi、系统与实际应用的 density，
/// 以及 Flutter 看到的逻辑尺寸、像素比、窗口分级。
///
/// 用各机型的真实数据核对、校准安卓的密度归一规则（docs/product/02-pad-experience.md 第 3.3 节）。
/// 不含个人信息；读不到原生信息（iPad 等）时只上报 Flutter 这一侧的数据。
class DisplayMetricsReporter extends ConsumerStatefulWidget {
  const DisplayMetricsReporter({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<DisplayMetricsReporter> createState() =>
      _DisplayMetricsReporterState();
}

class _DisplayMetricsReporterState
    extends ConsumerState<DisplayMetricsReporter> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _report());
  }

  Future<void> _report() async {
    if (!mounted) return;
    // 所有要用 context / ref 的值都在 await 之前取好
    final media = MediaQuery.of(context);
    final windowSize = context.windowSize;
    final analytics = ref.read(analyticsProvider);
    final source = ref.read(displayInfoSourceProvider);

    final native = await source.read();
    analytics.track('display_metrics', {
      'platform': defaultTargetPlatform.name,
      'logical_width': roundTo(media.size.width, 1),
      'logical_height': roundTo(media.size.height, 1),
      'pixel_ratio': roundTo(media.devicePixelRatio, 3),
      'window_size': windowSize.name,
      ...?native?.toProperties(),
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
