import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:classroom_protocol/classroom_protocol.dart' as cp;

class LiveClassRoom {
  const LiveClassRoom({
    required this.roomId,
    required this.classId,
    required this.className,
    required this.title,
    required this.joinCode,
    required this.autoAdmit,
    this.wsUrl,
    this.accessToken,
  });

  final String roomId;
  final String classId;
  final String className;
  final String title;
  final String joinCode;
  final bool autoAdmit;
  final String? wsUrl;
  final String? accessToken;

  factory LiveClassRoom.fromJson(Map<String, Object?> json) => LiveClassRoom(
    roomId: json['roomId']! as String,
    classId: json['classId'] as String? ?? '',
    className: json['className'] as String? ?? '课堂',
    title: json['title'] as String? ?? '',
    joinCode: json['joinCode'] as String? ?? '',
    autoAdmit: json['autoAdmit'] as bool? ?? true,
    wsUrl: json['wsUrl'] as String?,
    accessToken: json['accessToken'] as String?,
  );
}

class V2ProtocolHubLink implements cp.HubLink {
  V2ProtocolHubLink({
    required this.wsUrl,
    required this.accessToken,
    required this.roomId,
    required this.protocolLessonId,
    this.seat,
  });

  final String wsUrl;
  final String accessToken;
  final String roomId;
  final String protocolLessonId;
  final String? seat;

  final _frames = StreamController<cp.HubFrame>.broadcast();
  final _closed = StreamController<void>.broadcast();
  final _knownItemStatus = <String, String>{};
  final _submittedByItem = <String, (String, Map<String, Object?>)>{};
  WebSocket? _ws;
  bool _open = false;
  bool _acceptedSent = false;
  int _rev = 0;
  int _lastClientSeq = 1;
  int _frameCounter = 0;

  @override
  Stream<cp.HubFrame> get frames => _frames.stream;

  @override
  Stream<void> get closed => _closed.stream;

  @override
  bool get isOpen => _open;

  @override
  Future<String> connect() async {
    final uri = Uri.parse(wsUrl);
    final ws = await WebSocket.connect(wsUrl);
    _ws = ws;
    _open = true;
    ws.listen(
      (raw) {
        if (raw is! String) return;
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, Object?>) {
          _onServerFrame(decoded);
        }
      },
      onDone: () {
        _open = false;
        if (!_closed.isClosed) _closed.add(null);
      },
      onError: (_) {
        _open = false;
        if (!_closed.isClosed) _closed.add(null);
      },
    );
    return uri.host;
  }

  @override
  void send(cp.ClientFrame frame) {
    final ws = _ws;
    if (!_open || ws == null) throw StateError('closed');
    _lastClientSeq = frame.seq;
    switch (frame) {
      case cp.JoinRequestFrame(:final body):
        ws.add(
          jsonEncode({
            'type': 'auth',
            'token': accessToken,
            'roomId': roomId,
            'seat': ?(body.seat ?? seat),
          }),
        );
        return;
      case cp.AnswerSubmitFrame(:final body):
        final ansJson = body.answer.toJson();
        _submittedByItem[body.itemId] = (body.submissionId, ansJson);
        ws.add(
          jsonEncode({
            'type': 'answer.submit',
            'itemId': body.itemId,
            'clientMsgId': body.submissionId,
            'answer': ansJson,
          }),
        );
      case cp.SignalSetFrame(:final body):
        ws.add(
          jsonEncode({
            'type': 'signal.set',
            body.signal == cp.SignalKind.hand ? 'hand' : 'stuck': body.on,
          }),
        );
      case cp.PresenceUpdateFrame(:final body):
        ws.add(
          jsonEncode({
            'type': 'presence.set',
            'state': body.state == cp.PresenceState.background
                ? 'background'
                : 'active',
          }),
        );
      case cp.BuzzPressFrame():
        ws.add(jsonEncode({'type': 'buzz.tap'}));
      case cp.ViewFrameFrame(:final body):
        ws.add(
          jsonEncode({
            'type': 'work.frame',
            'itemId': body.itemId,
            'draft': body.draft?.toJson(),
            'ink': [for (final op in body.ink ?? const <cp.InkOp>[]) op.toJson()],
          }),
        );
      case _:
        break;
    }
  }

  void _onServerFrame(Map<String, Object?> frame) {
    final type = frame['type'] as String? ?? '';
    final nowIso = DateTime.now().toUtc().toIso8601String();

    if (type == 'admission.pending') {
      _emit({
        'v': 1,
        'type': 'join.pending',
        'id': _nextId(),
        'lessonId': protocolLessonId,
        'ack': _lastClientSeq,
        'sentAt': nowIso,
        'body': {'seat': (frame['seat'] as String?) ?? seat ?? '1'},
      });
      return;
    }

    if (type == 'room.snapshot') {
      final snap = frame['snapshot'] as Map<String, Object?>?;
      if (snap == null) return;
      final room = (snap['room'] as Map<String, Object?>?) ?? const {};
      final focusMode = (room['focusMode'] as String?) ?? 'free';
      final items = (snap['items'] as List<Object?>? ?? const [])
          .cast<Map<String, Object?>>();

      if (!_acceptedSent) {
        _acceptedSent = true;
        final startedMs =
            (room['startedAt'] as num?)?.toInt() ??
            DateTime.now().millisecondsSinceEpoch;
        _emit({
          'v': 1,
          'type': 'join.accepted',
          'id': _nextId(),
          'lessonId': protocolLessonId,
          'ack': _lastClientSeq,
          'sentAt': nowIso,
          'body': {
            'studentRef': 'stu_v20001',
            'binding': 'existing',
            'snapshot': {
              'rev': _rev,
              'lesson': {
                'startedAt': DateTime.fromMillisecondsSinceEpoch(
                  startedMs,
                  isUtc: true,
                ).toIso8601String(),
              },
              'focus': {'mode': focusMode},
              'openItems': <Object?>[],
              'items': <Object?>[],
              'beingViewed': snap['viewingStudentId'] != null,
              'shared': false,
            },
          },
        });
      }

      _emit({
        'v': 1,
        'type': 'focus.set',
        'id': _nextId(),
        'lessonId': protocolLessonId,
        'rev': ++_rev,
        'sentAt': nowIso,
        'body': {'mode': focusMode},
      });

      for (final item in items) {
        final itemId = item['id'] as String? ?? '';
        final status = item['status'] as String? ?? 'open';
        if (itemId.isEmpty) continue;
        final prev = _knownItemStatus[itemId];
        if (prev == null) {
          _knownItemStatus[itemId] = 'open';
          _emit({
            'v': 1,
            'type': 'item.opened',
            'id': _nextId(),
            'lessonId': protocolLessonId,
            'rev': ++_rev,
            'sentAt': nowIso,
            'body': {
              'item': _toProtocolItem(item),
              'allowChange': item['allowChange'] as bool? ?? true,
            },
          });
        }
        if (status == 'closed' && _knownItemStatus[itemId] == 'open') {
          _knownItemStatus[itemId] = 'closed';
          _emit({
            'v': 1,
            'type': 'item.closed',
            'id': _nextId(),
            'lessonId': protocolLessonId,
            'rev': ++_rev,
            'sentAt': nowIso,
            'body': {'itemId': itemId, 'closedAt': nowIso},
          });
        }
        if (status == 'revealed' && _knownItemStatus[itemId] != 'revealed') {
          if (_knownItemStatus[itemId] == 'open') {
            _emit({
              'v': 1,
              'type': 'item.closed',
              'id': _nextId(),
              'lessonId': protocolLessonId,
              'rev': ++_rev,
              'sentAt': nowIso,
              'body': {'itemId': itemId, 'closedAt': nowIso},
            });
          }
          _knownItemStatus[itemId] = 'revealed';
          final rawKey = (item['key'] as Map<String, Object?>?) ?? const {'kind': 'none'};
          final sub = _submittedByItem[itemId];
          _emit({
            'v': 1,
            'type': 'item.revealed',
            'id': _nextId(),
            'lessonId': protocolLessonId,
            'rev': ++_rev,
            'sentAt': nowIso,
            'body': {
              'itemId': itemId,
              'key': {
                ...rawKey,
                'answerLabel': (rawKey['answerLabel'] as String?) ?? '',
                'keyStatus': 'teacher_confirmed',
              },
              if (sub != null)
                'yours': {
                  'submissionId': sub.$1,
                  'answer': sub.$2,
                  'correct': (item['mySubmission'] as Map<String, Object?>?)?['isCorrect'],
                },
              'evidence': rawKey['kind'] == 'none' ? 'distribution' : 'objective',
            },
          });
        }
      }
      return;
    }

    if (type == 'answer.ack') {
      final statusRaw = frame['status'] as String? ?? 'accepted';
      final mappedStatus = switch (statusRaw) {
        'accepted' || 'duplicate' => 'accepted',
        'accepted_late' => 'accepted',
        _ => 'rejected_locked',
      };
      _emit({
        'v': 1,
        'type': 'answer.ack',
        'id': _nextId(),
        'lessonId': protocolLessonId,
        'ack': _lastClientSeq,
        'sentAt': nowIso,
        'body': {
          'itemId': frame['itemId'],
          'submissionId': frame['clientMsgId'],
          'status': mappedStatus,
          'lateAfterClose': statusRaw == 'accepted_late',
        },
      });
      return;
    }

    if (type == 'work.watch') {
      final active = frame['active'] as bool? ?? false;
      _emit({
        'v': 1,
        'type': active ? 'view.started' : 'view.stopped',
        'id': _nextId(),
        'lessonId': protocolLessonId,
        'rev': ++_rev,
        'sentAt': nowIso,
        'body': {'viewId': 'view_v201'},
      });
      return;
    }

    if (type == 'room.event') {
      final ev = (frame['event'] as Map<String, Object?>?) ?? const {};
      final evType = ev['type'] as String? ?? '';
      if (evType == 'student.picked') {
        _emit({
          'v': 1,
          'type': 'student.picked',
          'id': _nextId(),
          'lessonId': protocolLessonId,
          'rev': ++_rev,
          'sentAt': nowIso,
          'body': <String, Object?>{},
        });
      } else if (evType == 'room.ended') {
        _emit({
          'v': 1,
          'type': 'lesson.ended',
          'id': _nextId(),
          'lessonId': protocolLessonId,
          'rev': ++_rev,
          'sentAt': nowIso,
          'body': {'endedAt': nowIso},
        });
      }
    }
  }

  Map<String, Object?> _toProtocolItem(Map<String, Object?> raw) {
    final kind = raw['kind'] as String? ?? 'choice';
    final problemType = switch (kind) {
      'choice' || 'multi_choice' || 'true_false' => 'choice',
      'number' || 'expression' => 'fill',
      _ => 'solve',
    };
    final figures = (raw['figureUrls'] as List<Object?>? ?? const []).cast<String>();
    return {
      'itemId': raw['id'],
      'kind': kind,
      'source': 'teacher',
      'problem': {
        'id': raw['id'],
        'type': problemType,
        'stem': raw['stem'] ?? '',
        'options': raw['options'] ?? const <Object?>[],
        'figures': [
          for (var i = 0; i < figures.length; i++)
            {'id': 'fig${i + 1}', 'url': figures[i]},
        ],
      },
      'kp': const <String>[],
      'difficulty': 1,
      'aiGenerated': false,
    };
  }

  String _nextId() {
    _frameCounter += 1;
    return '01JD3Q7Z${_frameCounter.toString().padLeft(18, '0')}';
  }

  void _emit(Map<String, Object?> json) {
    if (_frames.isClosed) return;
    final parsed = cp.HubFrame.fromJson(json);
    if (parsed != null) _frames.add(parsed);
  }

  @override
  Future<void> dispose() async {
    _open = false;
    await _ws?.close();
    _ws = null;
    await _frames.close();
    await _closed.close();
  }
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

  Future<List<LiveClassRoom>> listLiveClasses() async {
    final data = await _requestJson('GET', '/v2/classes/live');
    final rooms = (data['rooms'] as List<Object?>? ?? const [])
        .cast<Map<String, Object?>>();
    return [for (final r in rooms) LiveClassRoom.fromJson(r)];
  }

  Future<void> dispose() async {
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
