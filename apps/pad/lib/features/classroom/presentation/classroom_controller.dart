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
import '../domain/classroom_outcome.dart';

/// 课堂模式的状态：协议细节都在 [cp.ClientSession] 里，这里只管连接、加入、和学情 / 错题本的对接。
/// docs/product/features/classroom.md；协议见 docs/classroom/F-protocol.md。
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

/// 只出现一次的提示（点名、抢答结果、作答被拒……），页面看到 [ClassroomNotice.id] 变了就弹一次。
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

  /// 断线后正在重连（作答先存在发件箱里）。
  final bool reconnecting;

  /// 课上 AI 全关：有题开着、或者老师没放开平板（D 的 US-4）。课堂页盖住整个 App、圈选问 AI 在这一页不出现，
  /// 页面里唯一的 AI 入口「AI 带我订正」据此决定出不出现。
  final bool aiLocked;

  /// 老师推荐的课后练（章级知识点 ID）。
  final String? suggestion;
  final ClassroomNotice? notice;

  /// 协议状态（[cp.ClientSession]）是可变对象，每次变化加一，界面据此重建。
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
  int _attempt = 0;
  int _noticeId = 0;
  bool _closing = false;
  final Map<String, int> _elapsed = {};
  final Map<String, String> _files = {};
  final Set<String> _shown = {};
  final Set<cp.SignalKind> _signals = {};
  final List<String> _batch = [];
  (cp.PresenceState, cp.PresencePage)? _presence;

  /// 收到的帧按顺序处理：揭晓（写学情、错题本）和随后的改判 / 作废不能交错执行。
  Future<void> _effects = Future.value();

  cp.ClientSession? get session => _session;

  /// 最近一次发出的那一道（或一组）题：页面据此决定显示作答、"已收卷"还是揭晓结果。
  List<String> get batch => List.unmodifiable(_batch);

  bool signalOn(cp.SignalKind signal) => _signals.contains(signal);

  /// 本机单调时钟（倒计时、抢答亮起按它算，不用设备的钟表时间）。
  int get nowMs => _monotonic.elapsedMilliseconds;

  @override
  ClassroomState build() {
    // 用 read 不用 watch：这些依赖变了也不能把正在上的课重置掉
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

  /// 扫到（或粘贴了）加入链接：连大屏；绑过这块大屏就直接加入，没绑过先问座号。
  Future<void> start(cp.JoinLink link) async {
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
    final connection = _connector(link);
    try {
      final host = await connection.connect();
      if (!ref.mounted) return;
      _connection = connection;
      _http = cp.HubHttp(
        hosts: [host, ...link.hosts.where((h) => h != host)],
        port: link.port,
        fingerprint: link.fingerprint,
        httpToken: _http?.httpToken ?? '',
      );
      session.connected = true;
      _frames = connection.frames.listen(_onFrame);
      _closed = connection.closed.listen((_) => _onClosed());
      final key = await _storage.bindingKey(link.fingerprint);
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

  /// 第一次加入：报座号，等老师在大屏上确认（家长确认在页面里先做）。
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
      // 断了：帧留在发件箱里，重连后再发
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

  /// 新发的题和上一批还开着的题算一批；上一批都收了再发题，就是新的一批。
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
          await _storage.saveBindingKey(link.fingerprint, bindingKey);
        }
        _http = cp.HubHttp(
          hosts: _http?.hosts ?? link.hosts,
          port: link.port,
          fingerprint: link.fingerprint,
          httpToken: session.httpToken ?? '',
        );
        _attempt = 0;
        _changed(
          (s) => s.copyWith(phase: ClassroomPhase.joined, reconnecting: false),
        );
        // 重连后把发件箱里没被确认的帧按原样重发（id、seq 都不变）
        for (final pending in session.outbox) {
          _send(pending);
        }
        _presence = null;
        presence(cp.PresenceState.active, cp.PresencePage.waiting);
      case cp.PendingEffect():
        _changed((s) => s.copyWith(phase: ClassroomPhase.pending));
      case cp.RejectedEffect(:final reason):
        // 绑定作废了（老师换了名册、换了大屏）：忘掉钥匙，重新报座号
        if (reason == cp.JoinRejectReason.seatUnknown) {
          await _storage.forgetBindingKey(link.fingerprint);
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
        // 作废：错题本里那条删掉；已经计入的掌握度不回滚（D 第 6 节）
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
    // 改判不重写学情：已经计入的掌握度不回滚（LearningService 按记录 ID 去重）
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

  /// 课上的题 → 平板的题目对象（配图先下载到本机，错题本离开课堂也能看）。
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

  /// 取一张中枢上的图，存到本机，返回路径（取不到返回 null，页面只显示文字）。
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
      // 存不下就算了：在线时帧照样发出去
    }
  }

  // ---------------------------------------------------------------------------
  // 学生的操作
  // ---------------------------------------------------------------------------

  /// 学生第一次看到这道题（老师的格子里显示"看到了"）：每道题只报一次。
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

  /// 主观题拍照：先传到大屏（POST /upload），再交地址。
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

  /// 在线状态和所在页（老师的格子里显示"在答题 / 在看结果 / 离开"）：和上一次一样就不发。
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

  /// 被拒后重新报座号（座号不对、老师没确认、绑定作废）：连接还在就直接回到输座号，断了先重连。
  Future<void> reenterSeat() async {
    final connection = _connection;
    if (connection != null && connection.isOpen) {
      _changed((s) => s.copyWith(phase: ClassroomPhase.needSeat));
    } else {
      await retry();
    }
  }

  /// 「AI 带我订正」：用错题本里那条（揭晓时存的）开一个讲题会话，带上学生课上的作答。
  /// 返回会话 ID；题目不在错题本里（答对了、不判分）返回 null。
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

  /// 退出课堂（学生自己退出、下课回首页）：大屏格子显示"离开"，断开。页面随后离开，状态不再用；
  /// 没下课的话发件箱还存着，重新扫码接着上。
  Future<void> exit() async {
    if (state.phase == ClassroomPhase.joined) {
      presence(cp.PresenceState.leftApp, cp.PresencePage.other);
    }
    await _teardownConnection();
  }

  /// 回到扫码（二维码过期、连不上换一块大屏）。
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

/// 课上的作答 → 讲题的 initialAttempt（ai-protocol 只认选择、数值、式子三种；其余不带）。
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

/// 跟着课堂页走：离开课堂页（退出、下课回首页）连接就断开。
final classroomControllerProvider =
    NotifierProvider.autoDispose<ClassroomController, ClassroomState>(
      ClassroomController.new,
    );
