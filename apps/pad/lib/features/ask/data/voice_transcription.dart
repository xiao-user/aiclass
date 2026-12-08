import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:record/record.dart';

import '../../../core/network/api_client.dart';

final voiceRecorderProvider = Provider<AudioRecorder Function()>(
  (ref) => AudioRecorder.new,
);

final voiceTranscriptionProvider = Provider<VoiceTranscription>(
  (ref) => VoiceTranscription(ref.watch(dioProvider)),
);

class VoiceTranscription {
  VoiceTranscription(this._dio);

  static const sampleRate = 16000;
  static const _maxSeconds = 120;
  static const maxDuration = Duration(seconds: _maxSeconds);
  static const maxPcmBytes = sampleRate * 2 * _maxSeconds;

  final Dio _dio;

  Future<String> transcribe(Uint8List pcm, CancelToken cancelToken) async {
    final header = ByteData(44)
      ..setUint32(0, 0x52494646)
      ..setUint32(4, 36 + pcm.length, Endian.little)
      ..setUint32(8, 0x57415645)
      ..setUint32(12, 0x666d7420)
      ..setUint32(16, 16, Endian.little)
      ..setUint16(20, 1, Endian.little)
      ..setUint16(22, 1, Endian.little)
      ..setUint32(24, sampleRate, Endian.little)
      ..setUint32(28, sampleRate * 2, Endian.little)
      ..setUint16(32, 2, Endian.little)
      ..setUint16(34, 16, Endian.little)
      ..setUint32(36, 0x64617461)
      ..setUint32(40, pcm.length, Endian.little);
    final wav = Uint8List(44 + pcm.length)
      ..setAll(0, header.buffer.asUint8List())
      ..setAll(44, pcm);
    final response = await _dio.post<Map<String, dynamic>>(
      '/v1/voice/transcriptions',
      queryParameters: {'language': 'auto'},
      data: wav,
      cancelToken: cancelToken,
      options: Options(
        contentType: 'audio/wav',
        receiveTimeout: const Duration(seconds: 45),
      ),
    );
    final text = response.data?['text'];
    if (text is! String) throw const FormatException('Missing transcription');
    return text.trim();
  }
}
