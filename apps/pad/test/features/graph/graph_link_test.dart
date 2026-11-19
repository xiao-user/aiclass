import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/graph/presentation/widgets/graph_link.dart';
import 'package:aiclass_pad/features/learning/domain/graph_layout.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const straight = EdgeCurve(
    ui.Offset(10, 20),
    ui.Offset(35, 20),
    ui.Offset(65, 20),
    ui.Offset(90, 20),
  );
  Future<Uint8List> render({double width = 1, double progress = 1}) async {
    final recorder = ui.PictureRecorder();
    GraphLinkShape.of(straight)!.draw(
      ui.Canvas(recorder),
      HubPalette.graphLinkSelected,
      width: width,
      progress: progress,
    );
    final picture = recorder.endRecording();
    final image = await picture.toImage(100, 40);
    final data = await image.toByteData();
    image.dispose();
    picture.dispose();
    return data!.buffer.asUint8List();
  }

  int alpha(Uint8List data, int x, int y) => data[(y * 100 + x) * 4 + 3];

  test('箭头与线身分离，实体填充且尺寸不随选中线宽扩大', () async {
    final normal = await render();
    final selected = await render(width: AppSizes.graphLinkSelectedWidth);
    expect(alpha(normal, 80, 20), greaterThan(0));
    expect(alpha(normal, 84, 20), lessThan(16), reason: '线身与箭头留空隙，允许像素边缘抗锯齿');
    expect(alpha(normal, 86, 20), greaterThan(120), reason: '实体箭头中心有填充');
    expect(alpha(normal, 89, 20), greaterThan(0));
    for (var y = 16; y <= 24; y++) {
      for (var x = 85; x <= 92; x++) {
        expect(
          alpha(selected, x, y),
          alpha(normal, x, y),
          reason: '实体箭头保持自身尺寸，只有线身变粗',
        );
      }
    }
    expect(alpha(selected, 50, 19), greaterThan(alpha(normal, 50, 19)));
  });

  test('补学路径尚未绘完时不提前显示方向箭头', () async {
    final frame = await render(progress: .5);
    expect(alpha(frame, 30, 20), greaterThan(0));
    expect(alpha(frame, 80, 20), 0);
    expect(alpha(frame, 89, 20), 0);
  });
}
