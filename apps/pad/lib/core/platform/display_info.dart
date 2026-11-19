import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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

  final double xdpi;
  final double ydpi;

  final int stableDensityDpi;

  final int systemDensityDpi;

  final int appliedDensityDpi;

  final double ratio;

  final String reason;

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

double roundTo(double value, int digits) =>
    double.parse(value.toStringAsFixed(digits));

abstract interface class DisplayInfoSource {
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
