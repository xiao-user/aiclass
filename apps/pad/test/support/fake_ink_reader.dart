import 'dart:async';

import 'package:aiclass_pad/shared/data/selection_reader.dart';
import 'package:aiclass_pad/shared/ink/ink_models.dart';
import 'package:aiclass_pad/shared/ink/ink_reading.dart';
import 'package:dio/dio.dart';

class FakeInkReader extends InkReader {
  FakeInkReader({String? text = r'$x=2$'})
    : answer = text == null ? null : InkReading(text),
      super(SelectionReader(Dio(), mock: true));

  InkReading? answer;

  Object? error;

  bool hold = false;

  final requests = <CancelToken>[];
  final strokes = <List<InkStroke>>[];
  final _gates = <Completer<void>>[];

  void release() {
    for (final gate in _gates) {
      if (!gate.isCompleted) gate.complete();
    }
  }

  @override
  Future<InkReading?> read(List<InkStroke> strokes, CancelToken cancel) async {
    requests.add(cancel);
    this.strokes.add(strokes);
    if (hold) {
      final gate = Completer<void>();
      _gates.add(gate);
      await gate.future;
    }
    if (error != null) throw error!;
    return answer;
  }
}
