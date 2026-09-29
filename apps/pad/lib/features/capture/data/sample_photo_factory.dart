import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../../../shared/domain/problem.dart';

/// 生成一张"拍歪了的练习册照片"，用于模拟器演示和测试框题流程（模拟器没有相机）。
abstract final class SamplePhotoFactory {
  static Future<Uint8List> render(
    Problem problem, {
    Size size = const Size(1600, 1200),
    int number = 5,
  }) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);

    // 桌面
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF7D6E5D),
    );

    canvas
      ..save()
      ..translate(size.width / 2, size.height / 2)
      ..rotate(-0.04);
    final paper = Rect.fromCenter(
      center: Offset.zero,
      width: size.width * 0.8,
      height: size.height * 0.78,
    );
    canvas
      ..drawRRect(
        RRect.fromRectAndRadius(
          paper.shift(const Offset(12, 16)),
          const Radius.circular(8),
        ),
        Paint()
          ..color = const Color(0x55000000)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14),
      )
      ..drawRRect(
        RRect.fromRectAndRadius(paper, const Radius.circular(8)),
        Paint()..color = const Color(0xFFFBF8F0),
      );

    const ink = Color(0xFF222222);
    final width = paper.width - 140;
    var y = paper.top + 60;
    y += _paragraph(
      canvas,
      '${number - 1}. ……（上一题，只拍到一半）',
      Offset(paper.left + 70, y),
      width,
      const Color(0xFF9A9A9A),
    );
    y += 40;
    y += _paragraph(
      canvas,
      '$number. ${plainText(problem.stem)}',
      Offset(paper.left + 70, y),
      width,
      ink,
    );
    for (final option in problem.options) {
      y += 10;
      y += _paragraph(
        canvas,
        '${option.key.toUpperCase()}. ${plainText(option.text)}',
        Offset(paper.left + 110, y),
        width,
        ink,
      );
    }
    // 作答区横线
    final line = Paint()
      ..color = const Color(0xFFD9D2C3)
      ..strokeWidth = 2;
    for (var i = 1; i <= 3; i++) {
      final ly = y + 50.0 * i;
      if (ly > paper.bottom - 30) break;
      canvas.drawLine(
        Offset(paper.left + 70, ly),
        Offset(paper.right - 70, ly),
        line,
      );
    }
    canvas.restore();

    final image = await recorder.endRecording().toImage(
      size.width.toInt(),
      size.height.toInt(),
    );
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  }

  static double _paragraph(
    Canvas canvas,
    String text,
    Offset at,
    double width,
    Color color,
  ) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(fontSize: 40, height: 1.6, color: color),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: math.max(width, 100));
    painter.paint(canvas, at);
    return painter.height;
  }

  /// 把题干里的 LaTeX 粗略转成可直接印刷的文字（只用于生成演示图片）。
  static String plainText(String source) {
    var s = source;
    const replacements = {
      r'\times': '×',
      r'\div': '÷',
      r'\angle': '∠',
      r'^\circ': '°',
      r'\cdot': '·',
      r'\pi': 'π',
      r'\leq': '≤',
      r'\geq': '≥',
      '^2': '²',
      '^3': '³',
      r'\%': '%',
      r'\,': ' ',
    };
    replacements.forEach((from, to) => s = s.replaceAll(from, to));
    s = s.replaceAllMapped(
      RegExp(r'\\frac\{([^}]*)\}\{([^}]*)\}'),
      (m) => '${m[1]}/${m[2]}',
    );
    return s.replaceAll(r'$', '').replaceAll(RegExp(r'\\[a-zA-Z]+'), '');
  }
}
