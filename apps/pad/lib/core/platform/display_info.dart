import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 安卓原生层给出的显示信息：面板的真实 ppi、出厂 / 系统 / 实际应用的 density，以及密度归一的决策。
///
/// 只有安卓有：iPad 的 1 pt 本来就是 1/132 英寸，不需要处理。
/// 规则见 docs/product/02-pad-experience.md 第 3.3 节。
@immutable
class NativeDisplayInfo {
  const NativeDisplayInfo({
    required this.model,
    required this.xdpi,
    required this.ydpi,
    required this.stableDensityDpi,
    required this.systemDensityDpi,
    required this.appliedDensityDpi,
    required this.ratio,
    required this.reason,
  });

  final String model;

  /// 面板横、竖方向的真实 ppi（设备自己报告的，个别设备不准）。
  final double xdpi;
  final double ydpi;

  /// 出厂密度，不受用户在系统里调"显示大小"的影响。
  final int stableDensityDpi;

  /// 启动时系统给的密度（用户可能调过"显示大小"）。
  final int systemDensityDpi;

  /// 现在实际生效的密度，Flutter 的像素比 = 这个值 ÷ 160。
  final int appliedDensityDpi;

  /// 应用的密度 ÷ 出厂密度，不调整时为 1。
  final double ratio;

  /// 决策原因：`applied`（已调整）、`not_needed`（本来就不比 iPad 大）、`untrusted`（ppi 不可信，保持原样）。
  final String reason;

  /// 解析原生层返回的数据；缺字段或类型不对时返回 null。
  /// 上报只是辅助，数据有问题不能影响启动。
  static NativeDisplayInfo? fromMap(Map<Object?, Object?>? raw) {
    if (raw == null) return null;
    final model = raw['model'];
    final reason = raw['reason'];
    final xdpi = raw['xdpi'];
    final ydpi = raw['ydpi'];
    final stable = raw['stableDensityDpi'];
    final system = raw['systemDensityDpi'];
    final applied = raw['appliedDensityDpi'];
    final ratio = raw['ratio'];
    if (model is! String ||
        reason is! String ||
        xdpi is! num ||
        ydpi is! num ||
        stable is! num ||
        system is! num ||
        applied is! num ||
        ratio is! num) {
      return null;
    }
    return NativeDisplayInfo(
      model: model,
      xdpi: xdpi.toDouble(),
      ydpi: ydpi.toDouble(),
      stableDensityDpi: stable.toInt(),
      systemDensityDpi: system.toInt(),
      appliedDensityDpi: applied.toInt(),
      ratio: ratio.toDouble(),
      reason: reason,
    );
  }

  /// 埋点属性（snake_case，数字取整到有意义的精度）。
  Map<String, Object?> toProperties() => {
    'model': model,
    'xdpi': roundTo(xdpi, 1),
    'ydpi': roundTo(ydpi, 1),
    'stable_density_dpi': stableDensityDpi,
    'system_density_dpi': systemDensityDpi,
    'applied_density_dpi': appliedDensityDpi,
    'density_ratio': roundTo(ratio, 3),
    'density_reason': reason,
  };
}

/// 四舍五入到指定小数位，埋点里的数字不带多余的位数。
double roundTo(double value, int digits) =>
    double.parse(value.toStringAsFixed(digits));

/// 读取原生层的显示信息。测试里换成假实现。
abstract interface class DisplayInfoSource {
  /// 非安卓、或原生层没有提供时返回 null。
  Future<NativeDisplayInfo?> read();
}

class ChannelDisplayInfoSource implements DisplayInfoSource {
  static const _channel = MethodChannel('aiclass/display');

  @override
  Future<NativeDisplayInfo?> read() async {
    if (defaultTargetPlatform != TargetPlatform.android) return null;
    try {
      return NativeDisplayInfo.fromMap(
        await _channel.invokeMapMethod<Object?, Object?>('info'),
      );
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }
}

final displayInfoSourceProvider = Provider<DisplayInfoSource>(
  (ref) => ChannelDisplayInfoSource(),
);
