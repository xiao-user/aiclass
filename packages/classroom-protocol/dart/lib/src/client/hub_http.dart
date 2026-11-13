import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// 中枢的 HTTPS 接口（F 第 2 节）：取配图、画布截图（`GET /files/…`），传主观题照片（`POST /upload`）。
/// 和 WebSocket 一样只认二维码里的证书指纹，带这条连接的 httpToken。
final class HubHttp {
  HubHttp({required this.hosts, required this.port, required this.fingerprint, required this.httpToken});

  /// 连得上的那个地址排第一（连接层连上时记下）。
  final List<String> hosts;
  final int port;
  final String fingerprint;
  final String httpToken;

  static const maxUploadBytes = 2 * 1024 * 1024;

  HttpClient _client() => HttpClient()
    ..connectionTimeout = const Duration(seconds: 5)
    ..badCertificateCallback = (certificate, _, _) => _matches(certificate);

  bool _matches(X509Certificate certificate) =>
      base64Url.encode(sha256.convert(certificate.der).bytes).replaceAll('=', '') == fingerprint;

  Future<T> _onAnyHost<T>(Future<T> Function(HttpClient client, String host) request) async {
    Object? lastError;
    for (final host in hosts) {
      final client = _client();
      try {
        return await request(client, host);
      } on Object catch (error) {
        lastError = error;
      } finally {
        client.close();
      }
    }
    throw HttpException('hub unreachable: $lastError');
  }

  void _checkCertificate(HttpClientResponse response) {
    final certificate = response.certificate;
    if (certificate == null || !_matches(certificate)) {
      throw const HandshakeException('certificate does not match the fingerprint');
    }
  }

  /// 取一个文件（`/files/<sha256>.<扩展名>`）。
  Future<Uint8List> fetch(String url) => _onAnyHost((client, host) async {
        final request = await client.getUrl(Uri(scheme: 'https', host: host, port: port, path: url));
        request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $httpToken');
        final response = await request.close();
        _checkCertificate(response);
        if (response.statusCode != HttpStatus.ok) throw HttpException('GET $url: ${response.statusCode}');
        final builder = BytesBuilder(copy: false);
        await for (final chunk in response) {
          builder.add(chunk);
        }
        return builder.takeBytes();
      });

  /// 传一张图（JPEG / PNG / WebP，≤ 2 MB），返回中枢上的地址，再用 answer.submit 提交。
  Future<String> upload(Uint8List bytes) {
    if (bytes.length > maxUploadBytes) throw ArgumentError('image larger than 2 MB');
    return _onAnyHost((client, host) async {
      final request = await client.postUrl(Uri(scheme: 'https', host: host, port: port, path: '/upload'));
      request.headers
        ..set(HttpHeaders.authorizationHeader, 'Bearer $httpToken')
        ..contentLength = bytes.length;
      request.add(bytes);
      final response = await request.close();
      _checkCertificate(response);
      final body = await utf8.decodeStream(response);
      if (response.statusCode != HttpStatus.created) throw HttpException('POST /upload: ${response.statusCode}');
      final url = (jsonDecode(body) as Map<String, Object?>)['url'];
      if (url is! String) throw const FormatException('upload response without url');
      return url;
    });
  }
}
