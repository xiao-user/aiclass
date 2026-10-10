import 'dart:typed_data';
import 'dart:ui';

import 'package:aiclass_pad/features/capture/domain/capture_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Quad rect(double l, double t, double r, double b) =>
      Quad(Offset(l, t), Offset(r, t), Offset(r, b), Offset(l, b));

  group('Quad', () {
    test('面积：鞋带公式，占整个画面的比例，和顶点顺时针还是逆时针无关', () {
      expect(rect(0, 0, 1, 1).area, closeTo(1, 1e-9));
      expect(rect(0.25, 0.25, 0.75, 0.75).area, closeTo(0.25, 1e-9));
      // 斜的四边形：底 0.5、高 0.5 的平行四边形
      const slanted = Quad(
        Offset(0.1, 0.1),
        Offset(0.6, 0.1),
        Offset(0.7, 0.6),
        Offset(0.2, 0.6),
      );
      expect(slanted.area, closeTo(0.25, 1e-9));
      const reversed = Quad(
        Offset(0.2, 0.6),
        Offset(0.7, 0.6),
        Offset(0.6, 0.1),
        Offset(0.1, 0.1),
      );
      expect(reversed.area, closeTo(0.25, 1e-9));
    });

    test('挪得最远的那个角：横、竖取大的', () {
      final a = rect(0.2, 0.2, 0.8, 0.8);
      expect(a.farthestFrom(a), 0);
      final moved = a.withCorner(2, const Offset(0.83, 0.79)); // 右下角横着挪 0.03
      expect(a.farthestFrom(moved), closeTo(0.03, 1e-9));
      final other = a.withCorner(0, const Offset(0.2, 0.3)); // 左上角竖着挪 0.1
      expect(a.farthestFrom(other), closeTo(0.1, 1e-9));
      // 对称：谁比谁都一样
      expect(other.farthestFrom(a), closeTo(0.1, 1e-9));
    });
  });

  group('LiveDocument 拍没拍全', () {
    LiveDocument paper(Quad quad) => LiveDocument(quad, aspectRatio: 16 / 9);

    test('四个角都在画面里：拍全了', () {
      expect(paper(rect(0.3, 0.1, 0.7, 0.9)).complete, isTrue);
    });

    test('有的角贴着画面边缘（画面外的角被夹在边上）：没拍全', () {
      expect(paper(rect(0.3, 0.1, 0.7, 1)).complete, isFalse);
      expect(paper(rect(0, 0.1, 0.7, 0.9)).complete, isFalse);
      expect(paper(rect(0.3, 0, 0.7, 0.9)).complete, isFalse);
      expect(paper(rect(0.3, 0.1, 1, 0.9)).complete, isFalse);
    });

    test('只算看得见的那一块：落在被裁掉的一条里的角不算拍全', () {
      // 预览铺满屏幕后，左右两边各裁掉约 9.5%（coverVisible）
      const visible = Rect.fromLTRB(0.095, 0, 0.905, 1);
      final inside = paper(rect(0.3, 0.1, 0.7, 0.9));
      expect(inside.completeWithin(visible), isTrue);
      // 整帧里是全的，但左边的角在被裁掉的那一条里，学生看不见
      final cutOff = paper(rect(0.05, 0.1, 0.7, 0.9));
      expect(cutOff.complete, isTrue);
      expect(cutOff.completeWithin(visible), isFalse);
      // 贴着看得见那一块的边缘也不算
      expect(paper(rect(0.1, 0.1, 0.7, 0.9)).completeWithin(visible), isFalse);
    });
  });

  test('RawPixels 的宽高比', () {
    final pixels = RawPixels(rgba: Uint8List(0), width: 300, height: 200);
    expect(pixels.aspectRatio, 1.5);
  });
}
