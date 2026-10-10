import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:native_ink/native_ink.dart';

import '../../core/config/app_config.dart';
import '../../core/logging/app_logger.dart';
import 'ink_canvas.dart';
import 'ink_controller.dart';
import 'native_ink_canvas.dart';

/// 这次运行用不用原生手写组件（docs/tech/native-ink.md「降级」）。
///
/// iPad（iOS 14 以上）和安卓平板用原生的；其他平台、测试环境、启动参数 `NATIVE_INK=false`
/// 时用 Flutter 版；原生画布出错后，本次运行都改用 Flutter 版。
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

  /// 原生画布出错：记录日志，本次运行改用 Flutter 版。
  void disable(Object error) {
    if (state.value == false) return;
    _log.warning('native ink failed, using Flutter canvas', error);
    state = const AsyncData(false);
  }
}

/// 手写画布（草稿纸、手写提问）：能用原生低延迟组件就用原生的，否则用 Flutter 绘制的 [InkCanvas]。
///
/// 两种实现共用同一个 [InkController]，业务代码不需要关心底下是哪一种；原生画布出错时
/// 当场换成 Flutter 版，已写的笔迹都在控制器里，不会丢（docs/tech/native-ink.md）。
class InkSurface extends ConsumerWidget {
  const InkSurface({
    super.key,
    required this.controller,
    this.showGrid = true,
    this.showPaper = true,
  });

  final InkController controller;
  final bool showGrid;

  /// 是否铺一层不透明的纸；false 时只画网格，底色由外面的容器给（半透明的草稿纸弹层）。
  final bool showPaper;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 还没确认完（只有第一次，几毫秒）时先用 Flutter 版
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
