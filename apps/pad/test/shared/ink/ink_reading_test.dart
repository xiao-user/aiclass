import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:aiclass_pad/core/error/app_exception.dart';
import 'package:aiclass_pad/shared/data/selection_reader.dart';
import 'package:aiclass_pad/shared/ink/ink_canvas.dart';
import 'package:aiclass_pad/shared/ink/ink_models.dart';
import 'package:aiclass_pad/shared/ink/ink_reading.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

/// 草稿纸识别的读图通道：导出有笔迹的那一块、上传、取行
/// （docs/product/features/tutor.md「草稿纸识别」）。
class _FakeReader extends SelectionReader {
  _FakeReader({this.answer, this.error}) : super(Dio(), mock: false);

  String? answer;
  Object? error;
  final images = <Uint8List>[];
  final sources = <String>[];

  @override
  Future<String?> read(
    Uint8List image,
    String source,
    CancelToken cancel,
  ) async {
    images.add(image);
    sources.add(source);
    if (error != null) throw error!;
    return answer;
  }
}

InkStroke _line(
  double x1,
  double y1,
  double x2,
  double y2, {
  InkBrush brush = InkBrush.pen,
  InkColor color = InkColor.primary,
}) => InkStroke(
  id: '$x1,$y1',
  points: [InkPoint(x1, y1, 0.5), InkPoint(x2, y2, 0.5)],
  color: color,
  width: brush.width,
  brush: brush,
);

/// 从 PNG 里取出大小和像素（RGBA）。
Future<({int width, int height, ByteData rgba})> _decode(Uint8List png) async {
  final codec = await ui.instantiateImageCodec(png);
  final image = (await codec.getNextFrame()).image;
  final rgba = (await image.toByteData())!;
  final result = (width: image.width, height: image.height, rgba: rgba);
  image.dispose();
  return result;
}

int _red(({int width, int height, ByteData rgba}) image, int x, int y) =>
    image.rgba.getUint8((y * image.width + x) * 4);

void main() {
  group('InkReading：取行', () {
    test('每行化成键盘写法，去掉空行；练习取最后一行，讲题取全部行', () {
      final reading = InkReading(
        '\$2x+3=7\$\n\n\$2x=4\$\n\$x=\\frac{4}{2}\$\n',
      );
      expect(reading.lines, ['2x+3=7', '2x=4', 'x=4/2']);
      expect(reading.result, 'x=4/2');
      expect(reading.steps, '2x+3=7；2x=4；x=4/2');
      expect(reading.isEmpty, isFalse);
    });

    test('最后一行句末的标点不带进答案', () {
      expect(InkReading('x=2。').result, 'x=2');
      expect(InkReading('答：\$-5\$ .').result, '答：-5');
      expect(InkReading('3，').result, '3');
    });

    test('独立公式的定界符单独占行时不留空行', () {
      final reading = InkReading('\$\$\nx=2\n\$\$');
      expect(reading.lines, ['x=2']);
    });

    test('什么也没读出来：空', () {
      expect(InkReading('').isEmpty, isTrue);
      expect(InkReading(' \n \$\$ ').isEmpty, isTrue);
      expect(InkReading('。').isEmpty, isTrue, reason: '最后一行只剩标点');
    });
  });

  group('InkReadingFrame：交给识别的那一块', () {
    test('没有笔迹：没有这一块', () {
      expect(InkReadingFrame.of(const []), isNull);
      expect(
        InkReadingFrame.of([
          const InkStroke(
            id: 'x',
            points: [],
            color: InkColor.primary,
            width: 3,
          ),
        ]),
        isNull,
      );
    });

    test('外接矩形四周留边；小的一块撑到最小尺寸（以笔迹为中心）', () {
      final frame = InkReadingFrame.of([_line(100, 100, 300, 100)])!;
      // 笔迹 200 × 0 → 加边 248 × 48 → 高度撑到 96
      expect(frame.rect.width, 248);
      expect(frame.rect.height, 96);
      expect(frame.rect.center, const Offset(200, 100));
    });

    test('窄而高的一块（只写了竖着的一画）：宽度也撑到最小尺寸', () {
      final frame = InkReadingFrame.of([_line(100, 100, 100, 200)])!;
      // 笔迹 0 × 100 → 加边 48 × 148 → 宽度撑到 160，高度够了不动
      expect(frame.rect.width, 160);
      expect(frame.rect.height, 148);
      expect(frame.rect.center, const Offset(100, 150));
    });

    test('笔迹小就放大，最多 3 倍', () {
      final frame = InkReadingFrame.of([_line(100, 100, 300, 100)])!;
      expect(frame.scale, 3);
      expect(frame.pixels, (width: 744, height: 288));
    });

    test('大小适中：放大到长边约 1200 像素', () {
      // 加边后 724 × 96 → 1200 / 724
      final frame = InkReadingFrame.of([_line(0, 0, 676, 0)])!;
      expect(frame.scale, closeTo(1200 / 724, 1e-9));
      expect(frame.pixels.width, closeTo(1200, 1));
    });

    test('整块太大：不放大，超过 1600 像素就缩小，图在网关的大小上限以内', () {
      final frame = InkReadingFrame.of([_line(0, 0, 2000, 1200)])!;
      expect(frame.scale, closeTo(1600 / 2048, 1e-9));
      final pixels = frame.pixels;
      expect(pixels.width, lessThanOrEqualTo(1600));
      expect(pixels.width * pixels.height, lessThan(4000000));

      final big = InkReadingFrame.of([_line(0, 0, 1300, 700)])!;
      expect(big.scale, 1, reason: '1348 在 1200～1600 之间：不缩也不放');
    });
  });

  group('InkReader', () {
    testWidgets('只导出有笔迹的那一块：白底，笔迹是实色，铅笔和笔一样深', (tester) async {
      final reader = _FakeReader(answer: '\$x=2\$');
      final result = await tester.runAsync(
        () => InkReader(reader).read([
          _line(100, 100, 300, 100, brush: InkBrush.pencil),
        ], CancelToken()),
      );

      expect(result!.result, 'x=2');
      expect(reader.sources, [InkReader.source]);
      expect(InkReader.source, '草稿纸');
      final image = (await tester.runAsync(
        () => _decode(reader.images.single),
      ))!;
      expect(image.width, 744);
      expect(image.height, 288);
      // 笔迹中间是黑的（铅笔在识别图里不变浅），四个角是白的
      expect(_red(image, 372, 144), lessThan(10));
      expect(_red(image, 2, 2), 255);
      expect(_red(image, image.width - 3, image.height - 3), 255);
      // 笔迹旁边（上方 30 px）没有东西
      expect(_red(image, 372, 144 - 30 * 3), 255);
    });

    testWidgets('没有笔迹：不上传，没有结果', (tester) async {
      final reader = _FakeReader(answer: 'x');
      final result = await tester.runAsync(
        () => InkReader(reader).read(const [], CancelToken()),
      );
      expect(result, isNull);
      expect(reader.images, isEmpty);
    });

    testWidgets('看不清（网关没有返回文字）和只读出标点：没有结果', (tester) async {
      for (final answer in [null, '', '  ', '。']) {
        final reader = _FakeReader(answer: answer);
        final result = await tester.runAsync(
          () => InkReader(reader).read([_line(0, 0, 50, 0)], CancelToken()),
        );
        expect(result, isNull, reason: '返回 "$answer"');
      }
    });

    testWidgets('网络或服务出错：错误原样抛出，由界面提示', (tester) async {
      final reader = _FakeReader(error: const NetworkException('offline'));
      // runAsync 会把回调里的错误吞进测试框架的报错里：在回调里接住再比
      final error = await tester.runAsync(() async {
        try {
          await InkReader(reader).read([_line(0, 0, 50, 0)], CancelToken());
          return null;
        } on Object catch (e) {
          return e;
        }
      });
      expect(error, isA<NetworkException>());
    });
  });
}
