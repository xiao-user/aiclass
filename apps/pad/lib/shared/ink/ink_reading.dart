import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../design_system/design_system.dart';
import '../../l10n/l10n.dart';
import '../data/selection_reader.dart';
import '../domain/math_plain.dart';
import 'ink_canvas.dart';
import 'ink_models.dart';

/// 草稿纸识别：把草稿读成文字（docs/product/features/tutor.md「草稿纸识别」）。
///
/// 只转写，不解题；没有新接口，和「圈选问 AI」共用网关的转写能力（[SelectionReader]）。
final inkReaderProvider = Provider<InkReader>(
  (ref) => InkReader(ref.watch(selectionReaderProvider)),
);

class InkReader {
  const InkReader(this._reader);

  /// 告诉网关这是草稿纸上的字（来源，不是指令）。
  static const source = '草稿纸';

  final SelectionReader _reader;

  /// 读 [strokes]：只导出有笔迹的那一块，上传，得到转写。
  /// 没有笔迹、看不清、不是学习内容时是 null；网络或服务出错抛 `AppException`。
  Future<InkReading?> read(List<InkStroke> strokes, CancelToken cancel) async {
    final image = await InkCanvas.renderForReading(strokes);
    if (image == null) return null;
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    if (data == null) return null;
    final text = await _reader.read(data.buffer.asUint8List(), source, cancel);
    final reading = text == null ? null : InkReading(text);
    return reading == null || reading.isEmpty ? null : reading;
  }
}

/// 把 [text] 放进输入框：替换原有的字，光标放在最后。
void putText(TextEditingController controller, String text) {
  controller.value = TextEditingValue(
    text: text,
    selection: TextSelection.collapsed(offset: text.length),
  );
}

/// 讲题、答疑的输入框收的是一句话：把草稿的全部行连成一行放进去，提示学生核对后再发
/// （不自动发送，docs/product/features/tutor.md「草稿纸识别」）。
void readIntoInput(
  BuildContext context,
  TextEditingController input,
  InkReading reading,
) {
  putText(input, reading.steps);
  showAppToast(context, context.l10n.inkReadToInput, icon: AppIcons.handwrite);
}

/// 一次识别的结果：网关转写的原文（LaTeX，一行一行），和页面要放进输入处的两种取法。
class InkReading {
  InkReading(this.text);

  /// 网关转写的原文。
  final String text;

  /// 每一行化成键盘上能打的写法（[mathToPlain]），去掉空行。
  late final List<String> lines = [
    for (final raw in text.split('\n'))
      if (mathToPlain(raw) case final line when line.isNotEmpty) line,
  ];

  /// 没读出东西（没有行，或最后一行只剩标点）。
  bool get isEmpty => result.isEmpty;

  /// 最后一行，去掉句末的标点：演算的最后一行就是结果（练习的作答框）。
  String get result =>
      lines.isEmpty ? '' : lines.last.replaceAll(_trailingPunctuation, '');

  /// 全部行，用「；」连成一行：学生写了几步就让 AI 看几步（讲题、答疑的输入框是单行）。
  String get steps => lines.join('；');

  static final _trailingPunctuation = RegExp(r'[。．.，,；;、\s]+$');
}
