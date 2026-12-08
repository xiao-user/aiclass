import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

final class HubHttp {
  HubHttp({
    required this.hosts,
    required this.port,
    required this.fingerprint,
    required this.httpToken,
    this.publicTls = false,
  });

  final List<String> hosts;
  final int port;
  final String fingerprint;
  final String httpToken;
  final bool publicTls;

  static const maxUploadBytes = 2 * 1024 * 1024;

  HttpClient _client() {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
    if (!publicTls) {
      client.badCertificateCallback = (certificate, _, _) =>
          _matches(certificate);
    }
    return client;
  }

  bool _matches(X509Certificate certificate) =>
      base64Url
          .encode(sha256.convert(certificate.der).bytes)
          .replaceAll('=', '') ==
      fingerprint;

  Future<T> _onAnyHost<T>(
    Future<T> Function(HttpClient client, String host) request, {
    Duration? timeout,
  }) async {
    Object? lastError;
    for (final host in hosts) {
      final client = _client();
      try {
        final pending = request(client, host);
        return await (timeout == null ? pending : pending.timeout(timeout));
      } on Object catch (error) {
        lastError = error;
      } finally {
        client.close(force: true);
      }
    }
    throw HttpException('hub unreachable: $lastError');
  }

  void _checkCertificate(HttpClientResponse response) {
    if (publicTls) return;
    final certificate = response.certificate;
    if (certificate == null || !_matches(certificate)) {
      throw const HandshakeException(
        'certificate does not match the fingerprint',
      );
    }
  }

  Future<Uint8List> fetch(String url, {int? maxBytes, Duration? timeout}) =>
      _onAnyHost((client, host) async {
        final request = await client.getUrl(
          Uri(scheme: 'https', host: host, port: port, path: url),
        );
        request.followRedirects = false;
        request.headers.set(
          HttpHeaders.authorizationHeader,
          'Bearer $httpToken',
        );
        final response = await request.close();
        _checkCertificate(response);
        if (response.statusCode != HttpStatus.ok) {
          throw HttpException('GET $url: ${response.statusCode}');
        }
        final builder = BytesBuilder(copy: false);
        await for (final chunk in response) {
          if (maxBytes != null && builder.length + chunk.length > maxBytes) {
            throw const HttpException('image too large');
          }
          builder.add(chunk);
        }
        return builder.takeBytes();
      }, timeout: timeout);

  Future<String> upload(Uint8List bytes) {
    if (bytes.length > maxUploadBytes) {
      throw ArgumentError('image larger than 2 MB');
    }
    return _onAnyHost((client, host) async {
      final request = await client.postUrl(
        Uri(scheme: 'https', host: host, port: port, path: '/upload'),
      );
      request.followRedirects = false;
      request.headers
        ..set(HttpHeaders.authorizationHeader, 'Bearer $httpToken')
        ..contentLength = bytes.length;
      request.add(bytes);
      final response = await request.close();
      _checkCertificate(response);
      final body = await utf8.decodeStream(response);
      if (response.statusCode != HttpStatus.created) {
        throw HttpException('POST /upload: ${response.statusCode}');
      }
      final url = (jsonDecode(body) as Map<String, Object?>)['url'];
      if (url is! String) {
        throw const FormatException('upload response without url');
      }
      return url;
    });
  }
}
