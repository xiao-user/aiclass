import 'dart:convert';
import 'dart:ui';

import 'capture_models.dart';
import 'recognition_event.dart';

enum RecognitionStatus { reading, complete, failed }

/// 不可变领域快照。wire 始终由原始事件生成，不含下载路径、滤镜或学生编辑。
class RecognitionSnapshot {
  const RecognitionSnapshot({
    this.recognitionId,
    this.lastSeq = 0,
    this.pageRevision = 0,
    this.page,
    this.width = 0,
    this.height = 0,
    this.problems = const [],
    this.problemWire = const [],
    this.regions = const {},
    this.regionsReady = false,
    this.status = RecognitionStatus.reading,
    this.error,
    this.downloadedPage,
  });
  final String? recognitionId;
  final int lastSeq;
  final int pageRevision;
  final RecognitionPageRef? page;
  final int width;
  final int height;
  final List<RecognizedProblem> problems;
  final List<Map<String, dynamic>> problemWire;
  final Map<String, Rect?> regions;
  final bool regionsReady;
  final RecognitionStatus status;
  final Object? error;
  final RecognizedPage? downloadedPage;

  RecognitionResult toResult() => RecognitionResult(
    problems: [for (final p in problems) p.withRegion(regions[p.itemId])],
    page: downloadedPage,
  );
  Map<String, dynamic> get wire => {
    'problems': [for (var i = 0; i < problemWire.length; i++) _finalProblem(i)],
    if (page != null) 'page': page!.toJson(),
  };
  Map<String, dynamic> _finalProblem(int index) {
    final p =
        jsonDecode(jsonEncode(problemWire[index])) as Map<String, dynamic>;
    final region = regions[problems[index].itemId];
    if (region != null) {
      p['recognition'] = {
        ...?p['recognition'] as Map<String, dynamic>?,
        'region': regionWire(region),
      };
    }
    return p;
  }
}

/// 同步、无 I/O 的状态折叠。先验证整条事件，再原子提交新快照。
class RecognitionAssembler {
  RecognitionSnapshot _snapshot = const RecognitionSnapshot();
  RecognitionSnapshot get snapshot => _snapshot;
  final Map<int, String> _seen = {};

  RecognitionSnapshot apply(RecognitionEvent event) {
    final s = _snapshot;
    // 本地下载完成不属于 wire 终态；done 后仍允许其完成。
    if (event.local) {
      if (event is RecognitionPageImage &&
          event.recognitionId == s.recognitionId &&
          event.pageRevision == s.pageRevision) {
        _snapshot = _copy(s, downloadedPage: event.page);
      }
      return _snapshot;
    }
    if (s.status != RecognitionStatus.reading) return s;
    try {
      final fingerprint = jsonEncode(
        _canonical(
          event.source == null ? event.wire : jsonDecode(event.source!),
        ),
      );
      final seen = _seen[event.seq];
      if (seen != null) {
        _require(seen == fingerprint, 'conflicting duplicate seq');
        return s;
      }
      _require(event.seq == s.lastSeq + 1, 'non-contiguous seq');
      _require(
        s.recognitionId == null || event.recognitionId == s.recognitionId,
        'recognitionId changed',
      );
      var revision = s.pageRevision;
      var page = s.page;
      var width = s.width;
      var height = s.height;
      var problems = s.problems;
      var wires = s.problemWire;
      var regions = s.regions;
      var regionsReady = s.regionsReady;
      var status = s.status;
      Object? error;
      switch (event) {
        case RecognitionPage():
          _require(
            problems.isEmpty &&
                !regionsReady &&
                event.pageRevision == revision + 1,
            'page revision/order',
          );
          _require(
            event.width > 0 && event.height > 0,
            'invalid page dimensions',
          );
          revision = event.pageRevision;
          page = event.page;
          width = event.width;
          height = event.height;
          regions = const {};
        case RecognitionProblem():
          _require(
            revision > 0 && event.pageRevision == revision && !regionsReady,
            'problem revision/order',
          );
          _require(
            event.index == problems.length &&
                event.itemId == '${event.recognitionId}:${event.index}' &&
                !problems.any((p) => p.itemId == event.itemId),
            'invalid problem identity',
          );
          _require(event.problem.region == null, 'early region');
          problems = List.unmodifiable([
            ...problems,
            event.problem.withRegion(null, itemId: event.itemId),
          ]);
          wires = List.unmodifiable([...wires, event.problemWire]);
        case RecognitionRegions():
          _require(
            revision > 0 && event.pageRevision == revision && !regionsReady,
            'regions revision/order',
          );
          _require(event.items.length == problems.length, 'incomplete regions');
          final collected = <String, Rect?>{};
          for (final item in event.items) {
            _require(
              item.index >= 0 &&
                  item.index < problems.length &&
                  problems[item.index].itemId == item.itemId &&
                  !collected.containsKey(item.itemId),
              'invalid region identity',
            );
            collected[item.itemId] = item.region;
          }
          regions = Map.unmodifiable(collected);
          regionsReady = true;
        case RecognitionDone():
          _require(
            regionsReady && event.count == problems.length,
            'invalid done count/order',
          );
          status = RecognitionStatus.complete;
        case RecognitionError():
          _require(event.count == problems.length, 'invalid error count');
          status = RecognitionStatus.failed;
          error = event;
        case RecognitionUnknown():
          break;
        case RecognitionPageImage() || RecognitionPageImageFailed():
          break;
      }
      _seen[event.seq] = fingerprint;
      _snapshot = RecognitionSnapshot(
        recognitionId: event.recognitionId,
        lastSeq: event.seq,
        pageRevision: revision,
        page: page,
        width: width,
        height: height,
        problems: problems,
        problemWire: wires,
        regions: regions,
        regionsReady: regionsReady,
        status: status,
        error: error,
        downloadedPage: revision == s.pageRevision ? s.downloadedPage : null,
      );
      return _snapshot;
    } on RecognitionProtocolException catch (error) {
      _snapshot = _copy(s, error: error, status: RecognitionStatus.failed);
      rethrow;
    }
  }

  static void _require(bool condition, String message) {
    if (!condition) throw RecognitionProtocolException(message);
  }

  static RecognitionSnapshot _copy(
    RecognitionSnapshot s, {
    RecognizedPage? downloadedPage,
    Object? error,
    RecognitionStatus? status,
  }) => RecognitionSnapshot(
    recognitionId: s.recognitionId,
    lastSeq: s.lastSeq,
    pageRevision: s.pageRevision,
    page: s.page,
    width: s.width,
    height: s.height,
    problems: s.problems,
    problemWire: s.problemWire,
    regions: s.regions,
    regionsReady: s.regionsReady,
    status: status ?? s.status,
    error: error ?? s.error,
    downloadedPage: downloadedPage ?? s.downloadedPage,
  );
}

Object? _canonical(Object? value) {
  if (value is Map<String, dynamic>) {
    return {
      for (final key in value.keys.toList()..sort())
        key: _canonical(value[key]),
    };
  }
  if (value is List) return [for (final item in value) _canonical(item)];
  return value;
}
