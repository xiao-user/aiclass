import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/analytics/analytics.dart';
import '../core/platform/display_info.dart';
import '../design_system/design_system.dart';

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
