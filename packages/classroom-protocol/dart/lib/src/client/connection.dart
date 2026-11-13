import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';

import '../generated/classroom_v1.dart';
import 'join_link.dart';

/// 学生端到中枢的一条连接。[HubConnection] 是真的；App 的 widget 测试换成内存里的假连接，不连网。
abstract interface class HubLink {
  /// 中枢发来的帧。
  Stream<HubFrame> get frames;

  /// 连接断了。
  Stream<void> get closed;

  bool get isOpen;

  /// 连上，返回连上的地址；连不上抛 [HubUnreachable]。
  Future<String> connect();

  /// 没连上时抛 [StateError]。
  void send(ClientFrame frame);

  Future<void> dispose();
}

/// 连到大屏中枢的 wss 连接：只认二维码里的证书指纹（ADR-5），依次试大屏的每个地址。
///
/// 握手自己做（HttpClient 发升级请求、核对证书、再把套接字交给 WebSocket），
/// 这样无论证书是自签的还是"合法"的，都必须和指纹一致才连。
final class HubConnection implements HubLink {
  HubConnection(this.link, {this.connectTimeout = const Duration(seconds: 3)});

  final JoinLink link;

  /// 每个地址的连接超时。
  final Duration connectTimeout;
  WebSocket? _socket;
  final _frames = StreamController<HubFrame>.broadcast();
  final _closed = StreamController<void>.broadcast();

  static const _guid = '258EAFA5-E914-47DA-95CA-C5AB0DC85B11';

  /// 中枢发来的帧（不认识的 type 已经丢掉，F 第 5 节）。
  @override
  Stream<HubFrame> get frames => _frames.stream;

  /// 连接断了（之后可以再 [connect]）。
  @override
  Stream<void> get closed => _closed.stream;

  @override
  bool get isOpen => _socket?.readyState == WebSocket.open;

  /// 依次试每个地址，返回连上的那个；全都连不上抛 [HubUnreachable]。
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
      base64Url.encode(sha256.convert(certificate.der).bytes).replaceAll('=', '') == link.fingerprint;

  Future<WebSocket> _handshake(String host) async {
    final client = HttpClient()
      ..connectionTimeout = connectTimeout
      ..badCertificateCallback = (certificate, _, _) => _matches(certificate);
    try {
      final key = base64.encode(List<int>.generate(16, (_) => Random.secure().nextInt(256)));
      final request = await client.openUrl('GET', Uri(scheme: 'https', host: host, port: link.port, path: '/classroom/v1'));
      request.headers
        ..set(HttpHeaders.connectionHeader, 'Upgrade')
        ..set(HttpHeaders.upgradeHeader, 'websocket')
        ..set('Sec-WebSocket-Version', '13')
        ..set('Sec-WebSocket-Key', key);
      final response = await request.close();
      final certificate = response.certificate;
      if (certificate == null || !_matches(certificate)) {
        throw const HandshakeException('certificate does not match the fingerprint');
      }
      final expectedAccept = base64.encode(sha1.convert(utf8.encode(key + _guid)).bytes);
      if (response.statusCode != HttpStatus.switchingProtocols ||
          response.headers.value('Sec-WebSocket-Accept') != expectedAccept) {
        throw HttpException('upgrade failed: ${response.statusCode}');
      }
      final socket = await response.detachSocket();
      return WebSocket.fromUpgradedSocket(socket, serverSide: false)..pingInterval = const Duration(seconds: 2);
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
          // 结构不对的帧丢掉；中枢发出前已经自检过，这里只是兜底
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
    if (socket == null || socket.readyState != WebSocket.open) throw StateError('not connected');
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

/// 大屏的每个地址都连不上。
final class HubUnreachable implements Exception {
  const HubUnreachable(this.cause);
  final Object? cause;

  @override
  String toString() => 'HubUnreachable($cause)';
}

/// 加入时用的身份证明：HMAC-SHA256(bindingKey, lessonId)，base64url（F 第 2 节）。
String bindingProofFor(String bindingKey, String lessonId) {
  final mac = Hmac(sha256, decodeBase64UrlLenient(bindingKey)).convert(utf8.encode(lessonId));
  return base64Url.encode(mac.bytes).replaceAll('=', '');
}

const _base64Url = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_';

/// 和大屏端 Node 的 `Buffer.from(s, 'base64url')` 一样宽松：最后一个字符里用不到的低位不管是不是 0。
/// （dart:convert 的解码器要求这些位是 0，同一个密钥两端会算出不同结果。）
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
