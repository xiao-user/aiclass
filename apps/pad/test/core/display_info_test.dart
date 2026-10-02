import 'package:aiclass_pad/core/platform/display_info.dart';
import 'package:flutter_test/flutter_test.dart';

/// 安卓原生层返回的显示信息（华为 BZT3-AL00 真机实测值）。
Map<Object?, Object?> huawei() => {
  'model': 'BZT3-AL00',
  'xdpi': 224.117,
  'ydpi': 224.778,
  'stableDensityDpi': 320,
  'systemDensityDpi': 320,
  'appliedDensityDpi': 272,
  'ratio': 0.85,
  'reason': 'applied',
};

void main() {
  group('NativeDisplayInfo.fromMap', () {
    test('解析原生层返回的数据', () {
      final info = NativeDisplayInfo.fromMap(huawei())!;

      expect(info.model, 'BZT3-AL00');
      expect(info.xdpi, 224.117);
      expect(info.ydpi, 224.778);
      expect(info.stableDensityDpi, 320);
      expect(info.systemDensityDpi, 320);
      expect(info.appliedDensityDpi, 272);
      expect(info.ratio, 0.85);
      expect(info.reason, 'applied');
    });

    test('整数和小数都接受（通道里的数字可能是 int）', () {
      final info = NativeDisplayInfo.fromMap({
        ...huawei(),
        'xdpi': 224,
        'ydpi': 224,
        'ratio': 1,
      })!;

      expect(info.xdpi, 224.0);
      expect(info.ratio, 1.0);
    });

    test('没有数据、缺字段、类型不对都返回 null，不抛错', () {
      expect(NativeDisplayInfo.fromMap(null), isNull);
      expect(NativeDisplayInfo.fromMap(const {}), isNull);

      for (final key in huawei().keys) {
        final missing = huawei()..remove(key);
        expect(NativeDisplayInfo.fromMap(missing), isNull, reason: '缺 $key');

        // 文字字段塞数字、数字字段塞文字
        final isText = key == 'model' || key == 'reason';
        final wrongType = huawei()..[key] = isText ? 1 : 'x';
        expect(
          NativeDisplayInfo.fromMap(wrongType),
          isNull,
          reason: '$key 类型不对',
        );
      }
    });
  });

  test('toProperties：snake_case 字段，数字取整到有意义的精度', () {
    final props = NativeDisplayInfo.fromMap(huawei())!.toProperties();

    expect(props, {
      'model': 'BZT3-AL00',
      'xdpi': 224.1,
      'ydpi': 224.8,
      'stable_density_dpi': 320,
      'system_density_dpi': 320,
      'applied_density_dpi': 272,
      'density_ratio': 0.85,
      'density_reason': 'applied',
    });
  });

  test('roundTo 四舍五入到指定位数', () {
    expect(roundTo(1176.4705882, 1), 1176.5);
    expect(roundTo(705.88235, 1), 705.9);
    expect(roundTo(1.7, 3), 1.7);
    expect(roundTo(0.8501, 3), 0.85);
  });
}
