import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';

import '../generated/classroom_v1.dart';
import 'join_link.dart';

abstract interface class HubLink {
  Stream<HubFrame> get frames;

  Stream<void> get closed;

  bool get isOpen;

  Future<String> connect();

  void send(ClientFrame frame);

  Future<void> dispose();
}

final class HubConnection implements HubLink {
  HubConnection(this.link, {Duration? connectTimeout})
    : connectTimeout =
          connectTimeout ?? Duration(seconds: link.publicTls ? 10 : 3);

  final JoinLink link;

  final Duration connectTimeout;
  WebSocket? _socket;
  final _frames = StreamController<HubFrame>.broadcast();
  final _closed = StreamController<void>.broadcast();

  static const _guid = '258EAFA5-E914-47DA-95CA-C5AB0DC85B11';

  @override
  Stream<HubFrame> get frames => _frames.stream;

  @override
  Stream<void> get closed => _closed.stream;

  @override
  bool get isOpen => _socket?.readyState == WebSocket.open;

  @override
  Future<String> connect() async {
    Object? lastError;
    for (final host in link.hosts) {
      try {
        final socket = await _handshake(host).timeout(connectTimeout);
        _attach(socket);
        return host;
      } on Object catch (error) {
        lastError = error;
      }
    }
    throw HubUnreachable(lastError);
  }

  bool _matches(X509Certificate certificate) =>
      base64Url
          .encode(sha256.convert(certificate.der).bytes)
          .replaceAll('=', '') ==
      link.fingerprint;

  Future<WebSocket> _handshake(String host) async {
    final client = HttpClient()..connectionTimeout = connectTimeout;
    if (!link.publicTls) {
      client.badCertificateCallback = (certificate, _, _) =>
          _matches(certificate);
    }
    try {
      final key = base64.encode(
        List<int>.generate(16, (_) => Random.secure().nextInt(256)),
      );
      final request = await client.openUrl(
        'GET',
        Uri(
          scheme: 'https',
          host: host,
          port: link.port,
          path: '/classroom/v1',
        ),
      );
      request.followRedirects = false;
      request.headers
        ..set(HttpHeaders.connectionHeader, 'Upgrade')
        ..set(HttpHeaders.upgradeHeader, 'websocket')
        ..set('Sec-WebSocket-Version', '13')
        ..set('Sec-WebSocket-Key', key);
      final response = await request.close();
      final certificate = response.certificate;
      if (!link.publicTls && (certificate == null || !_matches(certificate))) {
        throw const HandshakeException(
          'certificate does not match the fingerprint',
        );
      }
      final expectedAccept = base64.encode(
        sha1.convert(utf8.encode(key + _guid)).bytes,
      );
      if (response.statusCode != HttpStatus.switchingProtocols ||
          response.headers.value('Sec-WebSocket-Accept') != expectedAccept) {
        throw HttpException('upgrade failed: ${response.statusCode}');
      }
      final socket = await response.detachSocket();
      return WebSocket.fromUpgradedSocket(socket, serverSide: false)
        ..pingInterval = Duration(seconds: link.publicTls ? 15 : 2);
    } finally {
      client.close();
    }
  }

  void _attach(WebSocket socket) {
    _socket = socket;
    socket.listen(
      (data) {
        if (data is! String) return;
        try {
          final frame = HubFrame.fromJson(jsonDecode(data));
          if (frame != null && !_frames.isClosed) _frames.add(frame);
        } on FormatException {
          return;
        }
      },
      onDone: () {
        if (identical(_socket, socket)) _socket = null;
        if (!_closed.isClosed) _closed.add(null);
      },
      onError: (Object _) {},
      cancelOnError: true,
    );
  }

  @override
  void send(ClientFrame frame) {
    final socket = _socket;
    if (socket == null || socket.readyState != WebSocket.open) {
      throw StateError('not connected');
    }
    socket.add(jsonEncode(frame.toJson()));
  }

  Future<void> close() async {
    await _socket?.close();
    _socket = null;
  }

  @override
  Future<void> dispose() async {
    await close();
    await _frames.close();
    await _closed.close();
  }
}

final class HubUnreachable implements Exception {
  const HubUnreachable(this.cause);
  final Object? cause;

  @override
  String toString() => 'HubUnreachable($cause)';
}

String bindingProofFor(String bindingKey, String lessonId) {
  final mac = Hmac(
    sha256,
    decodeBase64UrlLenient(bindingKey),
  ).convert(utf8.encode(lessonId));
  return base64Url.encode(mac.bytes).replaceAll('=', '');
}

const _base64Url =
    'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_';

List<int> decodeBase64UrlLenient(String text) {
  final bytes = <int>[];
  var buffer = 0;
  var bits = 0;
  for (final char in text.replaceAll('=', '').split('')) {
    final value = _base64Url.indexOf(char);
    if (value < 0) throw FormatException('not base64url', text);
    buffer = (buffer << 6) | value;
    bits += 6;
    if (bits >= 8) {
      bits -= 8;
      bytes.add((buffer >> bits) & 0xff);
    }
  }
  return bytes;
}
