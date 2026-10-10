import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/design_system/forui/superellipse_input_border.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// 输入框的超椭圆边框（`design_system/forui/superellipse_input_border.dart`）：
/// 和 `OutlineInputBorder` 一样画一圈描边，圆角是连续曲率的超椭圆。
class _Painter extends CustomPainter {
  const _Painter(this.border);

  final SuperellipseInputBorder border;

  @override
  void paint(Canvas canvas, Size size) =>
      border.paint(canvas, Offset.zero & size);

  @override
  bool shouldRepaint(_Painter old) => old.border != border;
}

void main() {
  const rect = Rect.fromLTWH(0, 0, 200, 48);
  const side = BorderSide(width: 2, color: Color(0xFF123456));
  const border = SuperellipseInputBorder(borderSide: side);

  group('轮廓', () {
    test('外轮廓：填满矩形，四个角被超椭圆削掉', () {
      final outer = border.getOuterPath(rect);
      expect(outer.getBounds(), rect);
      expect(outer.contains(const Offset(100, 0.5)), isTrue, reason: '边的中点在里面');
      expect(outer.contains(const Offset(0.5, 0.5)), isFalse, reason: '角上被削掉');
      expect(outer.contains(const Offset(199.5, 47.5)), isFalse);
    });

    test('内轮廓：往里缩一个线宽（描边画在里面，不挤出矩形）', () {
      final inner = border.getInnerPath(rect);
      expect(inner.getBounds(), rect.deflate(2));
      expect(border.dimensions, const EdgeInsets.all(2));
    });

    test('用的半径是控件的 12', () {
      expect(border.borderRadius, AppRadii.control);
    });
  });

  group('值', () {
    test('相等看描边和半径；hashCode 一致', () {
      const same = SuperellipseInputBorder(borderSide: side);
      expect(border, same);
      expect(border.hashCode, same.hashCode);
      expect(border, isNot(border.copyWith(borderRadius: AppRadii.card)));
      expect(border, isNot(border.copyWith(borderSide: BorderSide.none)));
    });

    test('copyWith 只换传进去的；scale 描边和半径一起缩放', () {
      final wider = border.copyWith(borderSide: side.copyWith(width: 4));
      expect(wider.borderSide.width, 4);
      expect(wider.borderRadius, border.borderRadius);

      final half = border.scale(0.5);
      expect(half.borderSide.width, 1);
      expect(half.borderRadius, AppRadii.control * 0.5);
    });

    test('lerp：两个超椭圆之间按比例过渡；碰到别的形状交给父类', () {
      const other = SuperellipseInputBorder(
        borderSide: BorderSide(width: 4, color: Color(0xFF123456)),
        borderRadius: AppRadii.card,
      );
      final mid = border.lerpTo(other, 0.5)! as SuperellipseInputBorder;
      expect(mid.borderSide.width, 3);
      expect(
        mid.borderRadius,
        BorderRadius.lerp(AppRadii.control, AppRadii.card, 0.5),
      );
      final from = other.lerpFrom(border, 0.5)! as SuperellipseInputBorder;
      expect(from.borderSide.width, 3);

      // 对面不是同一种边框：父类处理（不抛错）
      expect(() => border.lerpTo(const CircleBorder(), 0.5), returnsNormally);
      expect(() => border.lerpFrom(const CircleBorder(), 0.5), returnsNormally);
    });
  });

  group('绘制', () {
    testWidgets('画一圈超椭圆描边：线宽 2、颜色取自描边', (tester) async {
      await tester.pumpWidget(
        const Directionality(
          textDirection: TextDirection.ltr,
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 200,
              height: 48,
              child: CustomPaint(painter: _Painter(border)),
            ),
          ),
        ),
      );
      expect(
        tester.renderObject(find.byType(CustomPaint).last),
        paints..rsuperellipse(color: side.color, strokeWidth: 2),
      );
    });

    testWidgets('没有描边（BorderStyle.none）：什么也不画', (tester) async {
      await tester.pumpWidget(
        const Directionality(
          textDirection: TextDirection.ltr,
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 200,
              height: 48,
              child: CustomPaint(
                painter: _Painter(
                  SuperellipseInputBorder(borderSide: BorderSide.none),
                ),
              ),
            ),
          ),
        ),
      );
      expect(tester.renderObject(find.byType(CustomPaint).last), paintsNothing);
    });
  });
}
