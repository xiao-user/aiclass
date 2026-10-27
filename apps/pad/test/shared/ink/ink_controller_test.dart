import 'dart:typed_data';
import 'dart:ui';

import 'package:aiclass_pad/shared/ink/ink_canvas.dart';
import 'package:aiclass_pad/shared/ink/ink_controller.dart';
import 'package:aiclass_pad/shared/ink/ink_models.dart';
import 'package:flutter_test/flutter_test.dart';

/// 笔迹的笔触：笔、铅笔、橡皮（docs/product/features/tutor.md「手写工具托盘」）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  InkController written(InkTool tool, {InkColor color = InkColor.primary}) {
    final c = InkController()
      ..selectTool(tool)
      ..selectColor(color);
    return c;
  }

  void draw(InkController c, {double y = 10}) => c
    ..begin(Offset(10, y), 0.5)
    ..extend(Offset(60, y), 0.5)
    ..end();

  group('笔触常数', () {
    test('笔基础粗细 3、原色；铅笔基础粗细 2、颜色向纸色靠近', () {
      expect(InkBrush.pen.width, 3);
      expect(InkBrush.pen.softness, 0);
      expect(InkBrush.pencil.width, 2);
      expect(InkBrush.pencil.softness, greaterThan(0));
      expect(InkBrush.pencil.width, lessThan(InkBrush.pen.width));
    });

    test('工具和笔触互相对得上；橡皮不写字', () {
      expect(InkTool.pen.brush, InkBrush.pen);
      expect(InkTool.pencil.brush, InkBrush.pencil);
      expect(InkTool.eraser.brush, isNull);
      for (final brush in InkBrush.values) {
        expect(brush.tool.brush, brush);
      }
    });
  });

  group('控制器', () {
    test('一开始是笔、粗细 3', () {
      final c = InkController();
      expect(c.tool, InkTool.pen);
      expect(c.brush, InkBrush.pen);
      expect(c.width, 3);
    });

    test('选铅笔：写出来的一笔记着是铅笔、粗细 2；正在写的那一笔也是', () {
      final c = written(InkTool.pencil);
      expect(c.width, 2);
      c
        ..begin(const Offset(10, 10), 0.5)
        ..extend(const Offset(60, 10), 0.5);
      expect(c.activeStroke!.brush, InkBrush.pencil);
      expect(c.activeStroke!.width, 2);
      c.end();
      expect(c.strokes.single.brush, InkBrush.pencil);
      expect(c.strokes.single.width, 2);
    });

    test('原生画布写完的一笔（commitStroke）也按当前的笔触记', () {
      final c = written(InkTool.pencil, color: InkColor.blue);
      final stroke = c.commitStroke('n1', const [InkPoint(1, 1, 0.5)]);
      expect(stroke.brush, InkBrush.pencil);
      expect(stroke.width, 2);
      expect(stroke.color, InkColor.blue);
    });

    test('笔和铅笔混着写：每一笔各记各的', () {
      final c = InkController();
      draw(c);
      c.selectTool(InkTool.pencil);
      draw(c, y: 30);
      c.selectTool(InkTool.pen);
      draw(c, y: 50);
      expect(
        [for (final s in c.strokes) s.brush],
        [InkBrush.pen, InkBrush.pencil, InkBrush.pen],
      );
    });

    test('选着橡皮时没有写字的笔触变化；选笔色回到橡皮之前用的那支', () {
      final c = written(InkTool.pencil);
      c.selectTool(InkTool.eraser);
      expect(c.tool, InkTool.eraser);
      expect(c.brush, InkBrush.pencil, reason: '橡皮不改"最近用的笔"');
      c.selectColor(InkColor.red);
      expect(c.tool, InkTool.pencil);
      expect(c.color, InkColor.red);

      final pen = written(InkTool.pen)..selectTool(InkTool.eraser);
      pen.selectColor(InkColor.blue);
      expect(pen.tool, InkTool.pen);
    });

    test('擦掉一笔、再撤销：铅笔的笔触还在', () {
      final c = written(InkTool.pencil);
      draw(c);
      c.selectTool(InkTool.eraser);
      c.eraseAt(const Offset(12, 10));
      expect(c.strokes, isEmpty);
      c.undo();
      expect(c.strokes.single.brush, InkBrush.pencil);
    });
  });

  group('存档', () {
    test('笔的存档和以前一模一样（没有笔触字段）；铅笔多一个 b', () {
      final pen = written(InkTool.pen)
        ..commitStroke('p', const [InkPoint(1, 2, 0.5)]);
      final pencil = written(InkTool.pencil)
        ..commitStroke('q', const [InkPoint(1, 2, 0.5)]);
      expect(pen.toJson().single.containsKey('b'), isFalse);
      expect(pencil.toJson().single['b'], 'pencil');
    });

    test('存了再读：笔触、颜色、粗细、点都不变', () {
      final pencil = written(InkTool.pencil, color: InkColor.red)
        ..commitStroke('q', const [InkPoint(1, 2, 0.5), InkPoint(3, 4, 0.7)]);
      final back = InkController.strokesFromJson(pencil.toJson()).single;
      expect(back.brush, InkBrush.pencil);
      expect(back.color, InkColor.red);
      expect(back.width, 2);
      expect(back.points, hasLength(2));
    });

    test('旧存档没有笔触字段：按笔；不认识的笔触（以后新增的）也按笔', () {
      final legacy = {
        'id': 'old',
        'c': 'blue',
        'w': 3,
        'p': [1, 2, 0.5],
      };
      expect(InkStroke.fromJson(legacy).brush, InkBrush.pen);
      expect(
        InkStroke.fromJson({...legacy, 'b': 'marker'}).brush,
        InkBrush.pen,
      );
    });
  });

  group('颜色', () {
    const palette = InkPalette(
      primary: Color(0xFF4B4B4B),
      blue: Color(0xFF0070A0),
      red: Color(0xFFB92D35),
      paper: Color(0xFFFFFFFF),
    );

    test('笔是原色；铅笔向纸色靠近，是实色（不透明）', () {
      for (final color in InkColor.values) {
        final pen = palette.resolve(color);
        final pencil = palette.resolve(color, InkBrush.pencil);
        expect(pencil, isNot(pen));
        expect(pencil.a, 1, reason: '不用透明度：逐段画线时半透明的圆头会叠出一串深点');
        // 在白纸上，铅笔比笔更亮
        expect(pencil.computeLuminance(), greaterThan(pen.computeLuminance()));
      }
    });

    test('深色纸：铅笔向深色的纸靠近，比笔暗', () {
      const dark = InkPalette(
        primary: Color(0xFFF1F7FB),
        blue: Color(0xFF49C0F8),
        red: Color(0xFFFF9A9A),
        paper: Color(0xFF202F36),
      );
      final pen = dark.resolve(InkColor.primary);
      final pencil = dark.resolve(InkColor.primary, InkBrush.pencil);
      expect(pencil.computeLuminance(), lessThan(pen.computeLuminance()));
    });

    test('识别用的配色里铅笔和笔一样深（识别要高对比）', () {
      for (final color in InkColor.values) {
        expect(
          InkPalette.recognition.resolve(color, InkBrush.pencil),
          InkPalette.recognition.resolve(color),
        );
      }
    });
  });

  test('导出给识别的图：铅笔笔迹和同粗的笔迹一样黑', () async {
    Future<Color> centerPixel(InkBrush brush) async {
      final image = await InkCanvas.renderForRecognition([
        InkStroke(
          id: 's',
          points: const [InkPoint(10, 20, 0.5), InkPoint(90, 20, 0.5)],
          color: InkColor.primary,
          width: 6,
          brush: brush,
        ),
      ], size: const Size(100, 40));
      final data = (await image.toByteData())!; // 默认就是 rawRgba
      image.dispose();
      final bytes = Uint8List.sublistView(data);
      const i = (20 * 100 + 50) * 4;
      return Color.fromARGB(bytes[i + 3], bytes[i], bytes[i + 1], bytes[i + 2]);
    }

    expect(await centerPixel(InkBrush.pencil), await centerPixel(InkBrush.pen));
    expect(
      (await centerPixel(InkBrush.pencil)).computeLuminance(),
      lessThan(0.01),
    );
  });
}
