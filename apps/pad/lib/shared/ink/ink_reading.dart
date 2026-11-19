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

final inkReaderProvider = Provider<InkReader>(
  (ref) => InkReader(ref.watch(selectionReaderProvider)),
);

class InkReader {
  const InkReader(this._reader);

  static const source = '草稿纸';

  final SelectionReader _reader;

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

void putText(TextEditingController controller, String text) {
  controller.value = TextEditingValue(
    text: text,
    selection: TextSelection.collapsed(offset: text.length),
  );
}

void readIntoInput(
  BuildContext context,
  TextEditingController input,
  InkReading reading,
) {
  putText(input, reading.steps);
  showAppToast(context, context.l10n.inkReadToInput, icon: AppIcons.handwrite);
}

class InkReading {
  InkReading(this.text);

  final String text;

  late final List<String> lines = [
    for (final raw in text.split('\n'))
      if (mathToPlain(raw) case final line when line.isNotEmpty) line,
  ];

  bool get isEmpty => result.isEmpty;

  String get result =>
      lines.isEmpty ? '' : lines.last.replaceAll(_trailingPunctuation, '');

  String get steps => lines.join('；');

  static final _trailingPunctuation = RegExp(r'[。．.，,；;、\s]+$');
}
