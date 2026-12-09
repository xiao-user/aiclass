import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:classroom_protocol/classroom_protocol.dart' as cp;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/clock.dart';
import '../../../shared/domain/problem.dart';
import '../../learning/learning.dart';
import '../../mistakes/mistakes.dart';
import '../../review/review.dart';
import '../../tutor/tutor.dart';
import '../data/classroom_storage.dart';
import '../data/classroom_v2_client.dart';
import '../domain/classroom_outcome.dart';

enum ClassroomPhase {
  scanning,
  connecting,
  needSeat,
  joining,
  pending,
  joined,
  rejected,
  unreachable,
  ended,
}

sealed class ClassroomNotice {
  const ClassroomNotice(this.id);
  final int id;
}

final class PickedNotice extends ClassroomNotice {
  const PickedNotice(super.id);
}

final class BuzzNotice extends ClassroomNotice {
  const BuzzNotice(super.id, this.result);
  final cp.BuzzResult result;
}

final class SubmitNotice extends ClassroomNotice {
  const SubmitNotice(super.id, this.status);
  final cp.AnswerAckStatus status;
}

final class PhotoFailedNotice extends ClassroomNotice {
  const PhotoFailedNotice(super.id);
}

@immutable
final class ClassroomState {
  const ClassroomState({
    required this.phase,
    this.link,
    this.reason,
    this.reconnecting = false,
    this.aiLocked = false,
    this.suggestion,
    this.notice,
    this.version = 0,
  });

  final ClassroomPhase phase;
  final cp.JoinLink? link;
  final cp.JoinRejectReason? reason;

  final bool reconnecting;

  final bool aiLocked;

  final String? suggestion;
  final ClassroomNotice? notice;

  final int version;

  ClassroomState copyWith({
    ClassroomPhase? phase,
    cp.JoinLink? link,
    cp.JoinRejectReason? reason,
    bool? reconnecting,
    bool? aiLocked,
    String? suggestion,
    ClassroomNotice? notice,
  }) => ClassroomState(
    phase: phase ?? this.phase,
    link: link ?? this.link,
    reason: reason ?? this.reason,
    reconnecting: reconnecting ?? this.reconnecting,
    aiLocked: aiLocked ?? this.aiLocked,
    suggestion: suggestion ?? this.suggestion,
    notice: notice ?? this.notice,
    version: version + 1,
  );

  @override
  bool operator ==(Object other) =>
      other is ClassroomState &&
      other.version == version &&
      other.phase == phase;

  @override
  int get hashCode => Object.hash(version, phase);
}

class ClassroomController extends Notifier<ClassroomState> {
  late ClassroomStorage _storage;
  late Clock _clock;
  late MistakeRepository _mistakes;
  late HubConnector _connector;
  final _random = Random.secure();
  final _monotonic = Stopwatch()..start();

  cp.ClientSession? _session;
  cp.HubLink? _connection;
  cp.HubHttp? _http;
  StreamSubscription<cp.HubFrame>? _frames;
  StreamSubscription<void>? _closed;
  Timer? _retry;
  String? _autoSeat;
  cp.HubLink Function()? _v2Factory;
  int _attempt = 0;
  int _noticeId = 0;
  bool _closing = false;
  final Map<String, int> _elapsed = {};
  final Map<String, String> _files = {};
  final Set<String> _shown = {};
  final Set<cp.SignalKind> _signals = {};
  final List<String> _batch = [];
  (cp.PresenceState, cp.PresencePage)? _presence;

  Future<void> _effects = Future.value();

  cp.ClientSession? get session => _session;

  List<String> get batch => List.unmodifiable(_batch);

  bool signalOn(cp.SignalKind signal) => _signals.contains(signal);

  int get nowMs => _monotonic.elapsedMilliseconds;

  bool sendWork({
    required cp.ItemId itemId,
    required cp.Answer? draft,
    required List<cp.InkOp> ink,
  }) {
    final session = _session;
    final connection = _connection;
    if (session == null ||
        connection == null ||
        !connection.isOpen ||
        state.reconnecting) {
      return false;
    }
    final frame = session.viewFrame(itemId: itemId, draft: draft, ink: ink);
    if (frame == null) return false;
    try {
      connection.send(frame);
      return true;
    } on Object {
      return false;
    }
  }

  @override
  ClassroomState build() {
    _storage = ref.read(classroomStorageProvider);
    _clock = ref.read(clockProvider);
    _mistakes = ref.read(mistakeRepositoryProvider);
    _connector = ref.read(hubConnectorProvider);
    ref.onDispose(() {
      _retry?.cancel();
      unawaited(_connection?.dispose());
    });
    return const ClassroomState(phase: ClassroomPhase.scanning);
  }

  void _changed([ClassroomState Function(ClassroomState)? update]) {
    if (!ref.mounted) return;
    final next = update == null ? state.copyWith() : update(state);
    final session = _session;
    final locked =
        session != null &&
        next.phase == ClassroomPhase.joined &&
        (session.openItems.isNotEmpty ||
            session.focus.mode != cp.FocusMode.free);
    state = next.copyWith(aiLocked: locked);
  }

  int _nextNotice() => ++_noticeId;

  Future<void> startV2({
    required String wsUrl,
    required String accessToken,
    required String roomId,
    String? seat,
  }) async {
    final cleanId = roomId
        .replaceAll(RegExp('[^A-Za-z0-9]'), '')
        .padRight(14, '0');
    final protocolLessonId =
        'les_${cleanId.substring(0, cleanId.length > 20 ? 20 : cleanId.length)}';
    final syntheticLink = cp.JoinLink.parse(
      'aiclass-room://join?v=2&o=https://classroom.aiclass.local'
      '&l=$protocolLessonId&t=V2CloudRoomJoinToken0001',
    )!;
    final resolvedSeat = (seat != null && seat.trim().isNotEmpty)
        ? seat.trim()
        : '1';
    _v2Factory = () => V2ProtocolHubLink(
      wsUrl: wsUrl,
      accessToken: accessToken,
      roomId: roomId,
      protocolLessonId: protocolLessonId,
      seat: resolvedSeat,
    );
    await start(syntheticLink, seat: resolvedSeat, keepV2Factory: true);
  }

  Future<void> start(
    cp.JoinLink link, {
    String? seat,
    bool keepV2Factory = false,
  }) async {
    if (!keepV2Factory) _v2Factory = null;
    _autoSeat = seat;
    _closing = false;
    await _teardownConnection();
    final storage = _storage;
    final installId = await storage.installId(_random);
    final session = cp.ClientSession(
      lessonId: link.lessonId,
      installId: installId,
      appVersion: '1.0.0',
      platform: defaultTargetPlatform == TargetPlatform.iOS
          ? cp.DevicePlatform.ios
          : cp.DevicePlatform.android,
      focusCapability: cp.FocusCapability.none,
      random: _random,
    );
    final stored = await storage.loadSession();
    if (stored != null && stored['lessonId'] == link.lessonId) {
      session.restore(
        (stored['session'] as Map<Object?, Object?>?)
                ?.cast<String, Object?>() ??
            const {},
      );
    }
    if (!ref.mounted) return;
    _session = session;
    _attempt = 0;
    _shown.clear();
    _signals.clear();
    _batch.clear();
    _trackBatch(session);
    _changed(
      (s) => ClassroomState(
        phase: ClassroomPhase.connecting,
        link: link,
        version: s.version,
      ),
    );
    await _open();
  }

  Future<void> _open() async {
    final link = state.link;
    final session = _session;
    if (link == null || session == null) return;
    final connection = _v2Factory?.call() ?? _connector(link);
    try {
      final host = await connection.connect();
      if (!ref.mounted) return;
      _connection = connection;
      _http = cp.HubHttp(
        hosts: [host, ...link.hosts.where((h) => h != host)],
        port: link.port,
        fingerprint: link.fingerprint,
        publicTls: link.publicTls,
        httpToken: _http?.httpToken ?? '',
      );
      session.connected = true;
      _frames = connection.frames.listen(_onFrame);
      _closed = connection.closed.listen((_) => _onClosed());
      final key = await _storage.bindingKey(link.bindingScope);
      if (!ref.mounted) return;
      if (key != null) {
        connection.send(
          session.join(
            joinToken: link.joinToken,
            bindingProof: cp.bindingProofFor(key, link.lessonId),
          ),
        );
        _changed(
          (s) => s.copyWith(
            phase: s.phase == ClassroomPhase.joined
                ? ClassroomPhase.joined
                : ClassroomPhase.joining,
          ),
        );
      } else if (_autoSeat != null) {
        connection.send(
          session.join(joinToken: link.joinToken, seat: _autoSeat),
        );
        _changed((s) => s.copyWith(phase: ClassroomPhase.joining));
      } else {
        _changed((s) => s.copyWith(phase: ClassroomPhase.needSeat));
      }
    } on Object {
      await connection.dispose();
      if (!ref.mounted) return;
      if (state.phase == ClassroomPhase.joined) {
        _scheduleRetry();
      } else {
        _changed((s) => s.copyWith(phase: ClassroomPhase.unreachable));
      }
    }
  }

  void joinWithSeat(String seat) {
    final link = state.link;
    final session = _session;
    final connection = _connection;
    if (link == null ||
        session == null ||
        connection == null ||
        !connection.isOpen) {
      return;
    }
    connection.send(session.join(joinToken: link.joinToken, seat: seat));
    _changed((s) => s.copyWith(phase: ClassroomPhase.joining));
  }

  Future<void> retry() async {
    if (state.link == null) return;
    _changed((s) => s.copyWith(phase: ClassroomPhase.connecting));
    await _open();
  }

  void _scheduleRetry() {
    _retry?.cancel();
    final delays = [500, 1000, 2000, 3000];
    final delay = delays[min(_attempt, delays.length - 1)];
    _attempt++;
    _changed((s) => s.copyWith(reconnecting: true));
    _retry = Timer(Duration(milliseconds: delay), () => unawaited(_open()));
  }

  void _onClosed() {
    _session?.connected = false;
    unawaited(_frames?.cancel());
    unawaited(_closed?.cancel());
    _connection = null;
    if (_closing || !ref.mounted) return;
    switch (state.phase) {
      case ClassroomPhase.joined:
        _scheduleRetry();
      case ClassroomPhase.needSeat ||
          ClassroomPhase.joining ||
          ClassroomPhase.pending:
        _changed((s) => s.copyWith(phase: ClassroomPhase.unreachable));
      case _:
        break;
    }
  }

  void _send(cp.ClientFrame? frame) {
    final connection = _connection;
    if (frame == null || connection == null || !connection.isOpen) return;
    try {
      connection.send(frame);
    } on Object {
      // The frame remains queued until the connection is restored.
    }
  }

  void _onFrame(cp.HubFrame frame) {
    final session = _session;
    if (session == null) return;
    final effects = session.receive(frame, nowMs: nowMs);
    _trackBatch(session);
    for (final effect in effects) {
      _effects = _effects.then((_) => _apply(effect)).catchError((Object _) {});
    }
    _changed();
    unawaited(_persist());
  }

  void _trackBatch(cp.ClientSession session) {
    _batch.removeWhere((id) => session.itemStates[id] == cp.ItemState.voided);
    for (final open in session.openItems) {
      final id = open.opened.item.itemId;
      if (_batch.contains(id)) continue;
      if (!_batch.any((b) => session.itemStates[b] == cp.ItemState.open)) {
        _batch.clear();
      }
      _batch.add(id);
    }
  }

  Future<void> _apply(cp.SessionEffect effect) async {
    final session = _session;
    final link = state.link;
    if (!ref.mounted || session == null || link == null) return;
    switch (effect) {
      case cp.JoinedEffect(:final bindingKey):
        if (bindingKey != null) {
          await _storage.saveBindingKey(link.bindingScope, bindingKey);
        }
        _http = cp.HubHttp(
          hosts: _http?.hosts ?? link.hosts,
          port: link.port,
          fingerprint: link.fingerprint,
          publicTls: link.publicTls,
          httpToken: session.httpToken ?? '',
        );
        _attempt = 0;
        _changed(
          (s) => s.copyWith(phase: ClassroomPhase.joined, reconnecting: false),
        );
        for (final pending in session.outbox) {
          _send(pending);
        }
        _presence = null;
        presence(cp.PresenceState.active, cp.PresencePage.waiting);
      case cp.PendingEffect():
        _changed((s) => s.copyWith(phase: ClassroomPhase.pending));
      case cp.RejectedEffect(:final reason):
        if (reason == cp.JoinRejectReason.seatUnknown) {
          await _storage.forgetBindingKey(link.bindingScope);
        }
        _changed(
          (s) => s.copyWith(phase: ClassroomPhase.rejected, reason: reason),
        );
      case cp.ResumeNeeded():
        _send(session.resume());
      case cp.RevealEffect(:final body, :final item):
        await _reveal(body, item, corrected: false);
      case cp.CorrectedEffect(:final body, :final item):
        await _reveal(body, item, corrected: true);
      case cp.VoidedEffect(:final itemId):
        await _mistakes.delete(classroomRecordId(session.lessonId, itemId));
      case cp.AnswerAckEffect(:final ack):
        if (ack.status != cp.AnswerAckStatus.accepted &&
            ack.status != cp.AnswerAckStatus.duplicate) {
          _changed(
            (s) => s.copyWith(notice: SubmitNotice(_nextNotice(), ack.status)),
          );
        }
      case cp.PickedEffect():
        _changed((s) => s.copyWith(notice: PickedNotice(_nextNotice())));
      case cp.BuzzResultEffect(:final result):
        _changed((s) => s.copyWith(notice: BuzzNotice(_nextNotice(), result)));
      case cp.PracticeSuggestedEffect(:final body):
        _changed((s) => s.copyWith(suggestion: body.kp));
      case cp.LessonEndedEffect():
        _closing = true;
        await _storage.clearSession();
        _changed((s) => s.copyWith(phase: ClassroomPhase.ended));
        await _teardownConnection();
      case cp.ProtocolErrorEffect():
        break;
    }
  }

  Future<void> _reveal(
    cp.ItemRevealedBody body,
    cp.ItemPublic? item, {
    required bool corrected,
  }) async {
    final session = _session;
    if (session == null || !ref.mounted) return;
    final outcome = classroomOutcome(
      lessonId: session.lessonId,
      revealed: body,
      item: item,
      elapsedMs: _elapsed[body.itemId] ?? 0,
      at: _clock.now(),
    );
    final record = outcome.record;
    if (record != null && !corrected) {
      final learning = await ref.read(learningServiceProvider.future);
      await learning.record(record);
    }
    final mistakeId = classroomRecordId(session.lessonId, body.itemId);
    if (outcome.addMistake && item != null) {
      final problem = await problemOf(item);
      await _mistakes.save(
        MistakeEntry(
          id: mistakeId,
          problem: problem,
          source: MistakeSource.classroom,
          knowledgePointIds: List.of(item.kp),
          finalAnswer: body.key.answerLabel.isEmpty
              ? null
              : body.key.answerLabel,
          methodPoints: [
            for (final line in (body.solution ?? '').split('\n'))
              if (line.trim().isNotEmpty) line.trim(),
          ].take(6).toList(),
          createdAt: _clock.now(),
          review: const ReviewScheduler().initial(_clock.now()),
        ),
      );
    } else if (corrected) {
      await _mistakes.delete(mistakeId);
    }
  }

  Future<Problem> problemOf(cp.ItemPublic item) async {
    final figures = <ProblemFigure>[];
    for (final figure in item.problem.figures) {
      final path = await figurePath(figure.url);
      figures.add(
        ProblemFigure(id: figure.id, localPath: path, caption: figure.caption),
      );
    }
    return problemFromItem(item, figures: figures);
  }

  Future<String?> figurePath(String url) async {
    final cached = _files[url];
    if (cached != null) return cached;
    final http = _http;
    if (http == null || http.httpToken.isEmpty) return null;
    try {
      final path = await _storage.saveFile(url, await http.fetch(url));
      if (path != null) _files[url] = path;
      return path;
    } on Object {
      return null;
    }
  }

  Future<Uint8List?> screenImage(String url) async {
    final http = _http;
    if (http == null || http.httpToken.isEmpty) return null;
    try {
      return await http.fetch(
        url,
        maxBytes: 8 * 1024 * 1024,
        timeout: const Duration(seconds: 18),
      );
    } on Object {
      return null;
    }
  }

  Future<void> _persist() async {
    final session = _session;
    final link = state.link;
    if (session == null ||
        link == null ||
        state.phase == ClassroomPhase.ended) {
      return;
    }
    try {
      await _storage.saveSession({
        'lessonId': link.lessonId,
        'session': session.toJson(),
      });
    } on Object {
      // An active connection can still send the frame from memory.
    }
  }

  void shown(String itemId) {
    if (_shown.add(itemId)) _send(_session?.shown(itemId));
  }

  void submit(String itemId, cp.Answer answer, {required int elapsedMs}) {
    final session = _session;
    if (session == null) return;
    _elapsed[itemId] = elapsedMs;
    _send(session.submit(itemId, answer, elapsedMs: elapsedMs));
    _changed();
    unawaited(_persist());
  }

  Future<void> submitPhoto(
    String itemId,
    Uint8List bytes, {
    required int elapsedMs,
  }) async {
    final http = _http;
    try {
      if (http == null || http.httpToken.isEmpty) {
        throw const SocketException('not joined');
      }
      final url = await http.upload(bytes);
      if (!ref.mounted) return;
      submit(itemId, cp.AnswerPhoto(url: url), elapsedMs: elapsedMs);
    } on Object {
      if (ref.mounted) {
        _changed((s) => s.copyWith(notice: PhotoFailedNotice(_nextNotice())));
      }
    }
  }

  void setSignal(cp.SignalKind signal, {required bool on}) {
    if (on ? !_signals.add(signal) : !_signals.remove(signal)) return;
    _send(_session?.signal(signal, on: on));
    _changed();
  }

  void presence(cp.PresenceState presence, cp.PresencePage page) {
    if (_presence == (presence, page)) return;
    _presence = (presence, page);
    _send(_session?.presence(presence, page));
  }

  void buzz() {
    final buzz = _session?.buzz;
    if (buzz == null || !buzz.armed(nowMs)) return;
    _send(_session?.buzzPress(buzz.buzzId));
  }

  Future<void> reenterSeat() async {
    final connection = _connection;
    if (connection != null && connection.isOpen) {
      _changed((s) => s.copyWith(phase: ClassroomPhase.needSeat));
    } else {
      await retry();
    }
  }

  Future<String?> startCorrection(String itemId) async {
    final session = _session;
    final body = session?.revealed[itemId];
    if (session == null || body == null) return null;
    final sessions = ref.read(tutorSessionRepositoryProvider);
    final buildContext = ref.read(tutorContextProvider);
    final mistakeId = classroomRecordId(session.lessonId, itemId);
    final entry = await _mistakes.getById(mistakeId);
    if (entry == null) return null;
    final teaching = await buildContext(entry.problem);
    final created = await sessions.create(entry.problem);
    final attempt = correctionAttemptOf(body.yours.answer);
    await sessions.save(
      created.copyWith(
        mistakeId: mistakeId,
        context: attempt == null
            ? teaching
            : teaching.copyWith(initialAttempt: attempt),
      ),
    );
    return created.id;
  }

  Future<void> exit() async {
    if (state.phase == ClassroomPhase.joined) {
      presence(cp.PresenceState.leftApp, cp.PresencePage.other);
    }
    await _teardownConnection();
  }

  Future<void> rescan() async {
    await _teardownConnection();
    _session = null;
    if (ref.mounted) {
      state = const ClassroomState(phase: ClassroomPhase.scanning);
    }
  }

  Future<void> _teardownConnection() async {
    _closing = true;
    _retry?.cancel();
    await _frames?.cancel();
    await _closed?.cancel();
    await _connection?.dispose();
    _connection = null;
    _closing = false;
  }
}

TutorInitialAttempt? correctionAttemptOf(cp.Answer? answer) => switch (answer) {
  cp.AnswerChoice(:final option) => TutorInitialAttempt(
    kind: 'choice',
    value: option,
    reportedCorrect: false,
  ),
  cp.AnswerNumber(:final text) => TutorInitialAttempt(
    kind: 'number',
    value: text,
    reportedCorrect: false,
  ),
  cp.AnswerExpression(:final text) => TutorInitialAttempt(
    kind: 'expression',
    value: text,
    reportedCorrect: false,
  ),
  _ => null,
};

final classroomControllerProvider =
    NotifierProvider.autoDispose<ClassroomController, ClassroomState>(
      ClassroomController.new,
    );
