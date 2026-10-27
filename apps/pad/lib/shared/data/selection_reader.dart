import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/app_config.dart';
import '../../core/error/app_exception.dart';
import '../../core/network/api_client.dart';

/// 把一张图转写成文字（只转写，不解题）：圈选问 AI 和草稿纸识别共用
/// （`POST /v1/ask/selections/read`，docs/tech/ai-protocol.md「全局圈选」）。
final selectionReaderProvider = Provider<SelectionReader>(
  (ref) => SelectionReader(
    ref.watch(dioProvider),
    mock: ref.watch(serviceModeProvider) == ServiceMode.mock,
  ),
);

class SelectionReader {
  SelectionReader(this.dio, {required this.mock});
  final Dio dio;
  final bool mock;
  Future<String?> read(
    Uint8List image,
    String source,
    CancelToken cancel,
  ) async {
    if (mock) return '（演示识别）这里是一段数学学习内容。';
    try {
      final response = await dio.post<Map<String, dynamic>>(
        '/v1/ask/selections/read',
        data: {'imageBase64': base64Encode(image), 'source': source},
        cancelToken: cancel,
      );
      final data = response.data!;
      return data['readable'] == true ? data['text'] as String? : null;
    } on Object catch (error) {
      throw AppException.from(error);
    }
  }
}
