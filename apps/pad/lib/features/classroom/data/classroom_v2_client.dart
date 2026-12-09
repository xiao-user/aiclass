import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

class LiveClassRoom {
  const LiveClassRoom({
    required this.roomId,
    required this.classId,
    required this.className,
    required this.title,
    required this.joinCode,
    required this.autoAdmit,
  });

  final String roomId;
  final String classId;
  final String className;
  final String title;
  final String joinCode;
  final bool autoAdmit;

  factory LiveClassRoom.fromJson(Map<String, Object?> json) => LiveClassRoom(
    roomId: json['roomId']! as String,
    classId: json['classId'] as String? ?? '',
    className: json['className'] as String? ?? '课堂',
    title: json['title'] as String? ?? '',
    joinCode: json['joinCode'] as String? ?? '',
    autoAdmit: json['autoAdmit'] as bool? ?? true,
  );
}

class TrtcJoinToken {
  const TrtcJoinToken({
    required this.enabled,
    this.sdkAppId,
    this.strRoomId,
    this.userId,
    this.userSig,
    this.role,
  });

  final bool enabled;
  final int? sdkAppId;
  final String? strRoomId;
  final String? userId;
  final String? userSig;
  final String? role;

  factory TrtcJoinToken.fromJson(Map<String, Object?> json) => TrtcJoinToken(
    enabled: json['enabled'] as bool? ?? false,
    sdkAppId: (json['sdkAppId'] as num?)?.toInt(),
    strRoomId: json['strRoomId'] as String?,
    userId: json['userId'] as String?,
    userSig: json['userSig'] as String?,
    role: json['role'] as String?,
  );
}

class ClassroomV2Client {
  ClassroomV2Client({
    required String origin,
    this.accessToken,
    this.refreshToken,
    HttpClient? httpClient,
  }) : _origin = origin.replaceFirst(RegExp(r'/+$'), ''),
       _http = httpClient ?? HttpClient();

  final String _origin;
  final HttpClient _http;
  String? accessToken;
  String? refreshToken;
  WebSocket? _ws;
  final _frames = StreamController<Map<String, Object?>>.broadcast();
  int _lastSeq = 0;

  Stream<Map<String, Object?>> get frames => _frames.stream;
  int get lastSeq => _lastSeq;

  Future<Map<String, Object?>> login({
    required String username,
    required String password,
  }) async {
    final data = await _requestJson(
      'POST',
      '/v2/auth/login',
      body: {'username': username, 'password': password},
      auth: false,
    );
    accessToken = data['accessToken'] as String?;
    refreshToken = data['refreshToken'] as String?;
    return data;
  }

  Future<void> refreshSession() async {
    final rt = refreshToken;
    if (rt == null || rt.isEmpty) throw StateError('missing_refresh_token');
    final data = await _requestJson(
      'POST',
      '/v2/auth/refresh',
      body: {'refreshToken': rt},
      auth: false,
    );
    accessToken = data['accessToken'] as String?;
    refreshToken = data['refreshToken'] as String?;
  }

  Future<List<LiveClassRoom>> listLiveClasses() async {
    final data = await _requestJson('GET', '/v2/classes/live');
    final rooms = (data['rooms'] as List<Object?>? ?? const [])
        .cast<Map<String, Object?>>();
    return [for (final r in rooms) LiveClassRoom.fromJson(r)];
  }

  Future<LiveClassRoom> joinByCode(String code) async {
    final clean = code.replaceAll(RegExp(r'\s+'), '');
    final data = await _requestJson(
      'POST',
      '/v2/rooms/join-by-code',
      body: {'code': clean},
    );
    return LiveClassRoom.fromJson(data);
  }

  Future<TrtcJoinToken> requestTrtcToken(String roomId) async {
    final data = await _requestJson(
      'POST',
      '/v2/rooms/${Uri.encodeComponent(roomId)}/rtc-token',
      body: const <String, Object?>{},
    );
    return TrtcJoinToken.fromJson(data);
  }

  Future<String> uploadSubmissionPhoto(
    Uint8List bytes, {
    String mime = 'image/jpeg',
  }) async {
    final presign = await _requestJson(
      'POST',
      '/v2/media/presign-upload',
      body: {'scope': 'submissions', 'mime': mime},
    );
    final uploadUrl = Uri.parse(presign['uploadUrl']! as String);
    final req = await _http.putUrl(uploadUrl);
    req.headers.set(HttpHeaders.contentTypeHeader, mime);
    if (presign['mode'] == 'local' && accessToken != null) {
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $accessToken');
    }
    req.add(bytes);
    final res = await req.close();
    await res.drain<void>();
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw HttpException('media_upload_failed:${res.statusCode}');
    }
    return presign['readUrl']! as String;
  }

  Future<void> connectRoom(String roomId, {String? seat}) async {
    final token = accessToken;
    if (token == null || token.isEmpty) throw StateError('not_authenticated');
    await _ws?.close();
    final wsOrigin = _origin.replaceFirst(RegExp(r'^http'), 'ws');
    final ws = await WebSocket.connect('$wsOrigin/v2/ws');
    _ws = ws;
    ws.listen(
      (raw) {
        if (raw is! String) return;
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, Object?>) {
          final seq = (decoded['seq'] as num?)?.toInt();
          if (seq != null && seq > _lastSeq) _lastSeq = seq;
          if (!_frames.isClosed) _frames.add(decoded);
        }
      },
      onDone: () {
        if (_ws == ws) _ws = null;
      },
    );
    ws.add(
      jsonEncode({
        'type': 'auth',
        'token': token,
        'roomId': roomId,
        if (_lastSeq > 0) 'afterSeq': _lastSeq,
        if (seat != null && seat.isNotEmpty) 'seat': seat,
      }),
    );
  }

  void submitAnswer({
    required String itemId,
    required String clientMsgId,
    required Map<String, Object?> answer,
  }) {
    _send({
      'type': 'answer.submit',
      'itemId': itemId,
      'clientMsgId': clientMsgId,
      'answer': answer,
    });
  }

  void setSignal({bool? hand, bool? stuck}) {
    _send({
      'type': 'signal.set',
      'hand': ?hand,
      'stuck': ?stuck,
    });
  }

  void tapBuzz() => _send({'type': 'buzz.tap'});

  void sendWorkFrame({
    required String itemId,
    Map<String, Object?>? draft,
    List<Object?> ink = const [],
  }) {
    _send({
      'type': 'work.frame',
      'itemId': itemId,
      'draft': ?draft,
      'ink': ink,
    });
  }

  void _send(Map<String, Object?> frame) {
    final ws = _ws;
    if (ws == null || ws.readyState != WebSocket.open) {
      throw StateError('ws_not_connected');
    }
    ws.add(jsonEncode(frame));
  }

  Future<void> dispose() async {
    await _ws?.close();
    _ws = null;
    await _frames.close();
    _http.close(force: true);
  }

  Future<Map<String, Object?>> _requestJson(
    String method,
    String path, {
    Map<String, Object?>? body,
    bool auth = true,
  }) async {
    final uri = Uri.parse('$_origin$path');
    final req = await _http.openUrl(method, uri);
    req.headers.set(HttpHeaders.acceptHeader, 'application/json');
    if (auth && accessToken != null) {
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $accessToken');
    }
    if (body != null) {
      req.headers.set(HttpHeaders.contentTypeHeader, 'application/json');
      req.write(jsonEncode(body));
    }
    final res = await req.close();
    final text = await utf8.decodeStream(res);
    final decoded = text.isEmpty
        ? <String, Object?>{}
        : jsonDecode(text) as Map<String, Object?>;
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw HttpException(
        (decoded['error'] as String?) ?? 'http_${res.statusCode}',
      );
    }
    return decoded;
  }
}
