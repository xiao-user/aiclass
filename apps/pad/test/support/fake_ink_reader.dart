// 草稿纸识别的替身：不真的渲染和上传（渲染由 ink_reading_test 覆盖），记下每次请求，
// 结果由测试给，也可以先挂起再放行。
import 'dart:async';

import 'package:aiclass_pad/shared/data/selection_reader.dart';
import 'package:aiclass_pad/shared/ink/ink_models.dart';
import 'package:aiclass_pad/shared/ink/ink_reading.dart';
import 'package:dio/dio.dart';

class FakeInkReader extends InkReader {
  FakeInkReader({String? text = r'$x=2$'})
    : answer = text == null ? null : InkReading(text),
      super(SelectionReader(Dio(), mock: true));

  /// 下一次的结果；空 = 没认出来。
  InkReading? answer;

  /// 下一次抛的错。
  Object? error;

  /// 为真时请求先挂起，等 [release] 才返回（测识别中、取消）。
  bool hold = false;

  /// 每次请求的取消凭据和当时的笔迹。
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
