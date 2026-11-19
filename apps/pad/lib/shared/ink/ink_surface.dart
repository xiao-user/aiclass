import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:native_ink/native_ink.dart';

import '../../core/config/app_config.dart';
import '../../core/logging/app_logger.dart';
import 'ink_canvas.dart';
import 'ink_controller.dart';
import 'native_ink_canvas.dart';

final nativeInkProvider = AsyncNotifierProvider<NativeInkSupport, bool>(
  NativeInkSupport.new,
);

class NativeInkSupport extends AsyncNotifier<bool> {
  static final _log = AppLogger.get('ink');

  @override
  Future<bool> build() async {
    if (!ref.watch(appConfigProvider).nativeInk) {
      _log.info('native ink off (NATIVE_INK=false)');
      return false;
    }
    final available = await NativeInkView.isAvailable();
    _log.info('native ink ${available ? 'on' : 'unavailable'}');
    return available;
  }

  void disable(Object error) {
    if (state.value == false) return;
    _log.warning('native ink failed, using Flutter canvas', error);
    state = const AsyncData(false);
  }
}

class InkSurface extends ConsumerWidget {
  const InkSurface({
    super.key,
    required this.controller,
    this.showGrid = true,
    this.showPaper = true,
  });

  final InkController controller;
  final bool showGrid;

  final bool showPaper;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final native = ref.watch(nativeInkProvider).value ?? false;
    return native
        ? NativeInkCanvas(
            controller: controller,
            showGrid: showGrid,
            showPaper: showPaper,
            onError: (error) =>
                ref.read(nativeInkProvider.notifier).disable(error),
          )
        : InkCanvas(
            controller: controller,
            showGrid: showGrid,
            showPaper: showPaper,
          );
  }
}
