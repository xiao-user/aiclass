import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';

import '../error/app_exception.dart';

class SseEvent {
  const SseEvent({
    required this.event,
    required this.data,
    this.id,
    this.retry,
  });

  final String event;
  final String data;
  final String? id;
  final int? retry;

  Map<String, dynamic> get json => jsonDecode(data) as Map<String, dynamic>;

  @override
  String toString() => 'SseEvent($event, $data)';
}

class SseEventTransformer extends StreamTransformerBase<String, SseEvent> {
  const SseEventTransformer();

  @override
  Stream<SseEvent> bind(Stream<String> lines) async* {
    String? event;
    String? id;
    int? retry;
    final data = StringBuffer();
    var hasData = false;

    SseEvent build() => SseEvent(
      event: event ?? 'message',
      data: data.toString(),
      id: id,
      retry: retry,
    );

    await for (final rawLine in lines) {
      final line = rawLine.endsWith('\r')
          ? rawLine.substring(0, rawLine.length - 1)
          : rawLine;

      if (line.isEmpty) {
        if (hasData) yield build();
        event = null;
        retry = null;
        data.clear();
        hasData = false;
        continue;
      }
      if (line.startsWith(':')) continue;

      final colon = line.indexOf(':');
      final field = colon == -1 ? line : line.substring(0, colon);
      var value = colon == -1 ? '' : line.substring(colon + 1);
      if (value.startsWith(' ')) value = value.substring(1);

      switch (field) {
        case 'event':
          event = value;
        case 'data':
          if (hasData) data.write('\n');
          data.write(value);
          hasData = true;
        case 'id':
          id = value;
        case 'retry':
          retry = int.tryParse(value);
      }
    }
    if (hasData) yield build();
  }
}

class SseClient {
  SseClient(this._dio);

  final Dio _dio;

  Stream<SseEvent> post(
    String path, {
    Object? body,
    Map<String, dynamic>? headers,
    CancelToken? cancelToken,
  }) async* {
    final Response<ResponseBody> response;
    try {
      response = await _dio.post<ResponseBody>(
        path,
        data: body,
        cancelToken: cancelToken,
        options: Options(
          responseType: ResponseType.stream,
          headers: {...?headers, 'Accept': 'text/event-stream'},
          receiveTimeout: const Duration(seconds: 45),
        ),
      );
    } catch (error) {
      throw AppException.from(error);
    }

    final stream = response.data?.stream;
    if (stream == null) {
      throw const ServerException('empty event stream');
    }
    try {
      yield* stream
          .cast<List<int>>()
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .transform(const SseEventTransformer());
    } catch (error) {
      throw AppException.from(error);
    }
  }
}
