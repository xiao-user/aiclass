import 'dart:convert';
import 'dart:ui';

import '../../../core/error/app_exception.dart';
import '../../../shared/domain/problem.dart';
import 'capture_models.dart';

/// 协议错误不携带学生内容。仓库负责将它转为 ServerException。
class RecognitionProtocolException implements Exception {
  const RecognitionProtocolException(this.message);
  final String message;
  @override
  String toString() => 'RecognitionProtocolException: $message';
}

class RecognitionPageRef {
  const RecognitionPageRef({
    required this.url,
    required this.width,
    required this.height,
  });
  final String url;
  final int width;
  final int height;
  Map<String, dynamic> toJson() => {
    'url': url,
    'width': width,
    'height': height,
  };
}

sealed class RecognitionEvent {
  const RecognitionEvent({
    required this.recognitionId,
    required this.seq,
    this.source,
  });
  final String recognitionId;
  final int seq;
  final String? source;
  bool get local =>
      this is RecognitionPageImage || this is RecognitionPageImageFailed;
  Map<String, dynamic> get wire;

  /// 未知事件仍返回信封，折叠器必须检查它占用的 seq。
  static RecognitionEvent parse(String name, String data) {
    try {
      final json = jsonDecode(data) as Map<String, dynamic>;
      final id = json['recognitionId'] as String;
      final seq = json['seq'] as int;
      if (id.isEmpty || seq < 1 || json['event'] != name) {
        throw const RecognitionProtocolException('invalid envelope');
      }
      int integer(String field) => json[field] as int;
      switch (name) {
        case 'page':
          final ref = json['page'] as Map<String, dynamic>?;
          final page = ref == null
              ? null
              : RecognitionPageRef(
                  url: ref['url'] as String,
                  width: ref['width'] as int,
                  height: ref['height'] as int,
                );
          final width = integer('width');
          final height = integer('height');
          if (width <= 0 ||
              height <= 0 ||
              (page != null &&
                  (page.url.isEmpty || page.width <= 0 || page.height <= 0))) {
            throw const RecognitionProtocolException('invalid page size');
          }
          return RecognitionPage(
            recognitionId: id,
            source: data,
            seq: seq,
            pageRevision: integer('pageRevision'),
            page: page,
            width: width,
            height: height,
          );
        case 'problem':
          final p = json['problem'] as Map<String, dynamic>;
          final problem = Problem.fromJson(p);
          final info = p['recognition'] as Map<String, dynamic>?;
          // region 只能由 regions 一次发齐。
          if (info?['region'] != null || problem.stem.trim().isEmpty) {
            throw const RecognitionProtocolException('invalid problem');
          }
          final recognized = RecognizedProblem(
            problem,
            itemId: json['itemId'] as String,
            label: info?['label'] as String?,
            section: info?['section'] as String?,
            confidence: (info?['confidence'] as num?)?.toDouble() ?? 1,
          );
          return RecognitionProblem(
            recognitionId: id,
            source: data,
            seq: seq,
            pageRevision: integer('pageRevision'),
            itemId: json['itemId'] as String,
            index: integer('index'),
            problem: recognized,
            rawProblem: p,
          );
        case 'regions':
          return RecognitionRegions(
            recognitionId: id,
            source: data,
            seq: seq,
            pageRevision: integer('pageRevision'),
            items: [
              for (final item
                  in (json['items'] as List<dynamic>)
                      .cast<Map<String, dynamic>>())
                RecognitionRegionItem(
                  itemId: item['itemId'] as String,
                  index: item['index'] as int,
                  region: _region(item['region'] as Map<String, dynamic>?),
                ),
            ],
          );
        case 'done':
          return RecognitionDone(
            recognitionId: id,
            source: data,
            seq: seq,
            count: integer('count'),
          );
        case 'error':
          final stage = json['stage'] as String;
          if (!const ['read', 'regions', 'internal'].contains(stage)) {
            throw const RecognitionProtocolException('invalid error stage');
          }
          return RecognitionError(
            recognitionId: id,
            source: data,
            seq: seq,
            code: json['code'] as String,
            message: json['message'] as String,
            retryable: json['retryable'] as bool,
            stage: stage,
            count: integer('count'),
          );
        default:
          return RecognitionUnknown(
            recognitionId: id,
            source: data,
            seq: seq,
            data: json,
          );
      }
    } on RecognitionProtocolException {
      rethrow;
    } catch (_) {
      throw const RecognitionProtocolException(
        'invalid recognition event payload',
      );
    }
  }

  Map<String, dynamic> envelope(String event) => {
    'recognitionId': recognitionId,
    'seq': seq,
    'event': event,
  };
}

final class RecognitionPage extends RecognitionEvent {
  const RecognitionPage({
    required super.recognitionId,
    required super.seq,
    super.source,
    required this.pageRevision,
    required this.width,
    required this.height,
    this.page,
  });
  final int pageRevision;
  final RecognitionPageRef? page;
  final int width;
  final int height;
  @override
  Map<String, dynamic> get wire => {
    ...envelope('page'),
    'pageRevision': pageRevision,
    'width': width,
    'height': height,
    if (page != null) 'page': page!.toJson(),
  };
}

final class RecognitionProblem extends RecognitionEvent {
  RecognitionProblem({
    required super.recognitionId,
    required super.seq,
    super.source,
    required this.pageRevision,
    required this.itemId,
    required this.index,
    required this.problem,
    Map<String, dynamic>? rawProblem,
  }) : _rawProblem = rawProblem == null ? null : jsonEncode(rawProblem);
  final int pageRevision;
  final String itemId;
  final int index;
  final RecognizedProblem problem;
  final String? _rawProblem;
  Map<String, dynamic> get problemWire => _rawProblem == null
      ? recognizedProblemWire(problem)
      : jsonDecode(_rawProblem) as Map<String, dynamic>;
  RecognitionProblem withProblem(RecognizedProblem value) => RecognitionProblem(
    recognitionId: recognitionId,
    seq: seq,
    source: source,
    pageRevision: pageRevision,
    itemId: itemId,
    index: index,
    problem: value,
    rawProblem: problemWire,
  );
  @override
  Map<String, dynamic> get wire => {
    ...envelope('problem'),
    'pageRevision': pageRevision,
    'itemId': itemId,
    'index': index,
    'problem': problemWire,
  };
}

class RecognitionRegionItem {
  const RecognitionRegionItem({
    required this.itemId,
    required this.index,
    this.region,
  });
  final String itemId;
  final int index;
  final Rect? region;
  Map<String, dynamic> toJson() => {
    'itemId': itemId,
    'index': index,
    if (region != null) 'region': regionWire(region!),
  };
}

final class RecognitionRegions extends RecognitionEvent {
  RecognitionRegions({
    required super.recognitionId,
    required super.seq,
    super.source,
    required this.pageRevision,
    required List<RecognitionRegionItem> items,
  }) : items = List.unmodifiable(items);
  final int pageRevision;
  final List<RecognitionRegionItem> items;
  @override
  Map<String, dynamic> get wire => {
    ...envelope('regions'),
    'pageRevision': pageRevision,
    'items': [for (final i in items) i.toJson()],
  };
}

final class RecognitionDone extends RecognitionEvent {
  const RecognitionDone({
    required super.recognitionId,
    required super.seq,
    super.source,
    required this.count,
  });
  final int count;
  @override
  Map<String, dynamic> get wire => {...envelope('done'), 'count': count};
}

final class RecognitionError extends RecognitionEvent {
  const RecognitionError({
    required super.recognitionId,
    required super.seq,
    super.source,
    required this.code,
    required this.message,
    required this.retryable,
    required this.stage,
    required this.count,
  });
  final String code;
  final String message;
  final bool retryable;
  final String stage;
  final int count;
  AppException get exception => switch (code) {
    'invalid_output' => ServerException(message, code: code, statusCode: 502),
    'engine_unavailable' => ServerException(
      message,
      code: code,
      statusCode: 503,
    ),
    'timeout' => RequestTimeoutException(message),
    'content_blocked' => ContentBlockedException(message),
    _ => RecognitionFailedException(message),
  };
  @override
  Map<String, dynamic> get wire => {
    ...envelope('error'),
    'code': code,
    'message': message,
    'retryable': retryable,
    'stage': stage,
    'count': count,
  };
}

final class RecognitionUnknown extends RecognitionEvent {
  RecognitionUnknown({
    required super.recognitionId,
    required super.seq,
    super.source,
    required Map<String, dynamic> data,
  }) : _data = jsonEncode(data);
  final String _data;
  @override
  Map<String, dynamic> get wire => jsonDecode(_data) as Map<String, dynamic>;
}

final class RecognitionPageImage extends RecognitionEvent {
  const RecognitionPageImage({
    required super.recognitionId,
    required this.pageRevision,
    required this.page,
  }) : super(seq: 0);
  final int pageRevision;
  final RecognizedPage page;
  @override
  Map<String, dynamic> get wire => const {};
}

final class RecognitionPageImageFailed extends RecognitionEvent {
  const RecognitionPageImageFailed({
    required super.recognitionId,
    required this.pageRevision,
  }) : super(seq: 0);
  final int pageRevision;
  @override
  Map<String, dynamic> get wire => const {};
}

Rect? _region(Map<String, dynamic>? r) {
  if (r == null) return null;
  final values = [
    for (final key in ['x', 'y', 'width', 'height']) (r[key] as num).toDouble(),
  ];
  if (values.any((v) => !v.isFinite || v < 0 || v > 1)) {
    throw const RecognitionProtocolException('invalid region');
  }
  return Rect.fromLTWH(values[0], values[1], values[2], values[3]);
}

Map<String, dynamic> regionWire(Rect r) => {
  'x': r.left,
  'y': r.top,
  'width': r.width,
  'height': r.height,
};
Map<String, dynamic> recognizedProblemWire(RecognizedProblem r) => {
  ..._omitNulls(r.problem.toJson()) as Map<String, dynamic>,
  'recognition': {
    if (r.label != null) 'label': r.label,
    if (r.section != null) 'section': r.section,
    if (r.region != null) 'region': regionWire(r.region!),
    'confidence': r.confidence,
  },
};
Object? _omitNulls(Object? value) {
  if (value is Map<String, dynamic>) {
    return {
      for (final entry in value.entries)
        if (entry.value != null) entry.key: _omitNulls(entry.value),
    };
  }
  if (value is List) return [for (final item in value) _omitNulls(item)];
  // Problem.toJson may contain nested generated models.
  if (value is ProblemOption) return _omitNulls(value.toJson());
  if (value is ProblemFigure) return _omitNulls(value.toJson());
  return value;
}
