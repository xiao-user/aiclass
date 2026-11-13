import 'dart:math';

import '../generated/classroom_v1.dart';
import 'ids.dart';

/// 学生端一节课的协议状态（纯逻辑，不碰网络）。平板 App 和命令行模拟学生端共用这一份。
///
/// - 收：按 rev 连续接收中枢的状态事件，跳号就要快照（[ResumeNeeded]）；每次（重新）加入都按快照对账
/// - 发：数据帧带 seq，没被确认的留在发件箱，重连后原样重发（id、seq 都不变，F 第 4 节）
/// - 揭晓的效果（写学情、错题本）每道题只交给 App 做一次（[RevealEffect]，记录 ID 固定，F 的 I7）
final class ClientSession {
  ClientSession({
    required this.lessonId,
    required this.installId,
    required this.appVersion,
    required this.platform,
    required this.focusCapability,
    DateTime Function()? clock,
    Random? random,
  })  : _clock = clock ?? DateTime.now,
        _random = random ?? Random.secure();

  final LessonId lessonId;
  final Uuid installId;
  final String appVersion;
  final DevicePlatform platform;
  final FocusCapability focusCapability;
  final DateTime Function() _clock;
  final Random _random;

  int _nextSeq = 1;
  final List<ClientFrame> _outbox = [];

  JoinPhase phase = JoinPhase.idle;
  JoinRejectReason? rejectReason;
  StudentRef? studentRef;
  String? httpToken;
  Seat? pendingSeat;

  /// 已连续收到的最大 rev。
  int rev = 0;

  /// 由连接层设置：断网时生成的作答标 createdOffline。
  bool connected = false;

  FocusSetting focus = const FocusSetting(mode: FocusMode.locked);
  TimerState? timer;
  final List<OpenItem> openItems = [];
  final Map<ItemId, ItemPublic> items = {};
  final Map<ItemId, ItemState> itemStates = {};
  final Map<ItemId, ItemRevealedBody> revealed = {};
  final Set<ItemId> _appliedReveals = {};
  BuzzState? buzz;
  ViewId? viewId;
  bool shared = false;
  bool sharedAnonymous = true;
  Scene? scene;

  bool get beingViewed => viewId != null;

  /// 还没被中枢确认的数据帧（重连后按顺序重发）。
  List<ClientFrame> get outbox => List.unmodifiable(_outbox);

  // ---------------------------------------------------------------------------
  // 发
  // ---------------------------------------------------------------------------

  String _id() => ulid(_clock(), _random);
  String _now() => _clock().toUtc().toIso8601String();
  int? get _ack => rev > 0 ? rev : null;

  /// 加入（控制帧，不进发件箱）。第一次给座号，之后给 bindingProof。
  JoinRequestFrame join({required String joinToken, Seat? seat, String? bindingProof}) {
    phase = JoinPhase.joining;
    rejectReason = null;
    return JoinRequestFrame(
      id: _id(),
      lessonId: lessonId,
      seq: _nextSeq++,
      ack: _ack,
      sentAt: _now(),
      body: JoinRequestBody(
        joinToken: joinToken,
        installId: installId,
        platform: platform,
        appVersion: appVersion,
        focus: focusCapability,
        protocols: const [protocolVersion],
        seat: seat,
        bindingProof: bindingProof,
      ),
    );
  }

  /// 跳号时要快照（控制帧）。
  ResumeFrame resume() => ResumeFrame(
        id: _id(),
        lessonId: lessonId,
        seq: _nextSeq++,
        ack: _ack,
        sentAt: _now(),
        body: ResumeBody(lastRev: rev),
      );

  T _queue<T extends ClientFrame>(T frame) {
    _outbox.add(frame);
    return frame;
  }

  /// 提交作答：生成新的 submissionId，重发时不变。
  AnswerSubmitFrame submit(ItemId itemId, Answer answer, {required int elapsedMs}) {
    final body = AnswerSubmitBody(
      itemId: itemId,
      submissionId: uuidV4(_random),
      answer: answer,
      elapsedMs: elapsedMs.clamp(0, 3600000),
      createdOffline: !connected,
    );
    final index = openItems.indexWhere((item) => item.opened.item.itemId == itemId);
    if (index >= 0) {
      openItems[index] = openItems[index].withMine(MySubmission(submissionId: body.submissionId, answer: answer));
    }
    return _queue(AnswerSubmitFrame(id: _id(), lessonId: lessonId, seq: _nextSeq++, ack: _ack, sentAt: _now(), body: body));
  }

  ItemShownFrame shown(ItemId itemId) => _queue(
        ItemShownFrame(id: _id(), lessonId: lessonId, seq: _nextSeq++, ack: _ack, sentAt: _now(), body: ItemRefBody(itemId: itemId)),
      );

  PresenceUpdateFrame presence(PresenceState state, PresencePage page) => _queue(
        PresenceUpdateFrame(
          id: _id(),
          lessonId: lessonId,
          seq: _nextSeq++,
          ack: _ack,
          sentAt: _now(),
          body: PresenceUpdateBody(state: state, page: page),
        ),
      );

  SignalSetFrame signal(SignalKind signal, {required bool on}) => _queue(
        SignalSetFrame(
          id: _id(),
          lessonId: lessonId,
          seq: _nextSeq++,
          ack: _ack,
          sentAt: _now(),
          body: SignalSetBody(signal: signal, on: on),
        ),
      );

  BuzzPressFrame buzzPress(BuzzId buzzId) => _queue(
        BuzzPressFrame(id: _id(), lessonId: lessonId, seq: _nextSeq++, ack: _ack, sentAt: _now(), body: BuzzRefBody(buzzId: buzzId)),
      );

  /// 被看作答时上报当前作答和笔迹（不进发件箱：丢了就丢了，下一帧会带最新的）。
  ViewFrameFrame? viewFrame({ItemId? itemId, Answer? draft, List<InkOp>? ink}) {
    final id = viewId;
    if (id == null) return null;
    return ViewFrameFrame(
      id: _id(),
      lessonId: lessonId,
      seq: _nextSeq++,
      ack: _ack,
      sentAt: _now(),
      body: ViewFrameBody(viewId: id, itemId: itemId, draft: draft, ink: ink),
    );
  }

  // ---------------------------------------------------------------------------
  // 收
  // ---------------------------------------------------------------------------

  /// 处理中枢的一帧，返回 App 要做的事。[nowMs] 是本机单调时钟（倒计时、抢答亮起都按它算）。
  List<SessionEffect> receive(HubFrame frame, {required int nowMs}) {
    final effects = <SessionEffect>[];
    final ack = frame.ack;
    if (ack != null) _outbox.removeWhere((pending) => pending.seq <= ack);
    switch (frame) {
      case HubEventFrame():
        if (phase != JoinPhase.joined || frame.rev <= rev) return effects;
        // 跳号，或者事件和当前状态对不上（比如没收卷就揭晓，F 的 I1）：不执行，要快照对账
        if (frame.rev != rev + 1 || _violates(frame)) {
          effects.add(ResumeNeeded(rev));
          return effects;
        }
        rev = frame.rev;
        _applyEvent(frame, nowMs, effects);
      case JoinAcceptedFrame(:final body):
        phase = JoinPhase.joined;
        studentRef = body.studentRef;
        httpToken = body.httpToken;
        pendingSeat = null;
        _applySnapshot(body.snapshot, nowMs, effects);
        effects.insert(0, JoinedEffect(studentRef: body.studentRef, bindingKey: body.bindingKey));
      case JoinPendingFrame(:final body):
        phase = JoinPhase.pending;
        pendingSeat = body.seat;
        effects.add(PendingEffect(body.seat));
      case JoinRejectedFrame(:final body):
        phase = JoinPhase.rejected;
        rejectReason = body.reason;
        effects.add(RejectedEffect(body.reason));
      case SnapshotFrame(:final body):
        if (phase == JoinPhase.joined) _applySnapshot(body, nowMs, effects);
      case AnswerAckFrame(:final body):
        _applyAck(body);
        effects.add(AnswerAckEffect(body));
      case ErrorFrame(:final body):
        effects.add(ProtocolErrorEffect(body.code, body.message));
    }
    return effects;
  }

  bool _violates(HubEventFrame frame) => switch (frame) {
        ItemRevealedFrame(:final body) => itemStates[body.itemId] == ItemState.open,
        ItemCorrectedFrame(:final body) => itemStates.containsKey(body.itemId) && itemStates[body.itemId] != ItemState.revealed,
        _ => false,
      };

  void _applyAck(AnswerAckBody ack) {
    final index = openItems.indexWhere((item) => item.opened.item.itemId == ack.itemId);
    if (index < 0) return;
    final mine = openItems[index].mine;
    if (mine == null || mine.submissionId != ack.submissionId) return;
    openItems[index] = openItems[index].withMine(mine.withStatus(ack.status));
  }

  void _applySnapshot(Snapshot snapshot, int nowMs, List<SessionEffect> effects) {
    rev = snapshot.rev;
    focus = snapshot.focus;
    final lessonTimer = snapshot.timer;
    timer = lessonTimer?.remainingMs == null ? null : TimerState(lessonTimer!.remainingMs!, nowMs, lessonTimer.label);
    openItems
      ..clear()
      ..addAll(snapshot.openItems.map((open) {
        items[open.opened.item.itemId] = open.opened.item;
        final yours = open.yours;
        final submissionId = yours?.submissionId;
        final answer = yours?.answer;
        return OpenItem(
          opened: open.opened,
          receivedAtMs: nowMs,
          mine: submissionId == null || answer == null
              ? null
              : MySubmission(submissionId: submissionId, answer: answer, status: AnswerAckStatus.accepted),
        );
      }));
    itemStates
      ..clear()
      ..addEntries(snapshot.items.map((item) => MapEntry(item.itemId, item.state)));
    for (final item in snapshot.items) {
      final body = item.revealed;
      if (body != null) _reveal(body, effects, corrected: false);
    }
    viewId = snapshot.beingViewed ? (viewId ?? 'view_snapshot') : null;
    shared = snapshot.shared;
    scene = snapshot.scene;
    final snapshotBuzz = snapshot.buzz;
    buzz = snapshotBuzz == null
        ? null
        : BuzzState(buzzId: snapshotBuzz.buzzId, armAtMs: nowMs + snapshotBuzz.armInMs, eligible: snapshotBuzz.eligible);
  }

  void _reveal(ItemRevealedBody body, List<SessionEffect> effects, {required bool corrected}) {
    final previous = revealed[body.itemId];
    revealed[body.itemId] = body;
    itemStates[body.itemId] = ItemState.revealed;
    openItems.removeWhere((item) => item.opened.item.itemId == body.itemId);
    if (!_appliedReveals.contains(body.itemId)) {
      _appliedReveals.add(body.itemId);
      effects.add(RevealEffect(body: body, item: items[body.itemId]));
    } else if (corrected || (previous != null && previous != body)) {
      effects.add(CorrectedEffect(body: body, item: items[body.itemId]));
    }
  }

  void _applyEvent(HubEventFrame frame, int nowMs, List<SessionEffect> effects) {
    switch (frame) {
      case FocusSetFrame(:final body):
        focus = body;
      case TimerSetFrame(:final body):
        timer = body.remainingMs == null ? null : TimerState(body.remainingMs!, nowMs, body.label);
      case ItemOpenedFrame(:final body):
        items[body.item.itemId] = body.item;
        itemStates[body.item.itemId] = ItemState.open;
        openItems
          ..removeWhere((item) => item.opened.item.itemId == body.item.itemId)
          ..add(OpenItem(opened: body, receivedAtMs: nowMs));
      case ItemClosedFrame(:final body):
        openItems.removeWhere((item) => item.opened.item.itemId == body.itemId);
        itemStates[body.itemId] = ItemState.closed;
      case ItemRevealedFrame(:final body):
        _reveal(body, effects, corrected: false);
      case ItemCorrectedFrame(:final body):
        _reveal(body, effects, corrected: true);
      case ItemVoidedFrame(:final body):
        // 作废的题不再保留结果；App 据 VoidedEffect 删掉错题本里那条（已计入的掌握度不回滚）
        openItems.removeWhere((item) => item.opened.item.itemId == body.itemId);
        itemStates[body.itemId] = ItemState.voided;
        revealed.remove(body.itemId);
        effects.add(VoidedEffect(body.itemId));
      case PickYouFrame():
        effects.add(const PickedEffect());
      case ViewStartedFrame(:final body):
        viewId = body.viewId;
      case ViewStoppedFrame():
        viewId = null;
      case ShareStartedFrame(:final body):
        shared = true;
        sharedAnonymous = body.anonymous;
      case ShareStoppedFrame():
        shared = false;
      case SceneChangedFrame(:final body):
        scene = body;
      case PracticeSuggestedFrame(:final body):
        effects.add(PracticeSuggestedEffect(body));
      case BuzzOpenedFrame(:final body):
        buzz = BuzzState(buzzId: body.buzzId, armAtMs: nowMs + body.armInMs, eligible: body.eligible);
      case BuzzClosedFrame(:final body):
        final current = buzz;
        buzz = current == null || current.buzzId != body.buzzId ? null : current.closed(body.result);
        effects.add(BuzzResultEffect(body.result));
      case LessonEndedFrame():
        phase = JoinPhase.ended;
        for (final item in openItems) {
          itemStates[item.opened.item.itemId] = ItemState.closed;
        }
        openItems.clear();
        viewId = null;
        shared = false;
        buzz = null;
        effects.add(const LessonEndedEffect());
      case InkOpsFrame():
        break;
    }
  }

  // ---------------------------------------------------------------------------
  // 存盘：App 被杀掉再打开，发件箱和已做过的揭晓都还在
  // ---------------------------------------------------------------------------

  Map<String, Object?> toJson() => {
        'lessonId': lessonId,
        'installId': installId,
        'nextSeq': _nextSeq,
        'outbox': [for (final frame in _outbox) frame.toJson()],
        'items': {for (final entry in items.entries) entry.key: entry.value.toJson()},
        'appliedReveals': _appliedReveals.toList(),
      };

  /// 从 [toJson] 的结果恢复（同一节课）。
  void restore(Map<String, Object?> json) {
    if (json['lessonId'] != lessonId || json['installId'] != installId) return;
    _nextSeq = (json['nextSeq'] as int?) ?? 1;
    _outbox
      ..clear()
      ..addAll(((json['outbox'] as List<Object?>?) ?? const []).map(ClientFrame.fromJson).whereType<ClientFrame>());
    final storedItems = (json['items'] as Map<Object?, Object?>?) ?? const {};
    for (final entry in storedItems.entries) {
      items[entry.key! as String] = ItemPublic.fromJson(entry.value);
    }
    _appliedReveals
      ..clear()
      ..addAll(((json['appliedReveals'] as List<Object?>?) ?? const []).whereType<String>());
  }
}

enum JoinPhase { idle, joining, pending, joined, rejected, ended }

/// 正在作答的一道题。
final class OpenItem {
  const OpenItem({required this.opened, required this.receivedAtMs, this.mine});

  final ItemOpenedBody opened;

  /// 收到时的本机单调时钟（倒计时按它往下数）。
  final int receivedAtMs;
  final MySubmission? mine;

  OpenItem withMine(MySubmission? value) => OpenItem(opened: opened, receivedAtMs: receivedAtMs, mine: value);

  /// 这道题倒计时还剩多少毫秒；没有倒计时返回 null。
  int? remainingMs(int nowMs) {
    final total = opened.timer?.remainingMs;
    return total == null ? null : max(0, total - (nowMs - receivedAtMs));
  }
}

/// 我交的作答：status 为 null 表示还没收到确认。
final class MySubmission {
  const MySubmission({required this.submissionId, required this.answer, this.status});

  final Uuid submissionId;
  final Answer answer;
  final AnswerAckStatus? status;

  bool get accepted => status == AnswerAckStatus.accepted || status == AnswerAckStatus.duplicate;

  MySubmission withStatus(AnswerAckStatus value) => MySubmission(submissionId: submissionId, answer: answer, status: value);
}

final class TimerState {
  const TimerState(this.remainingMs, this.receivedAtMs, this.label);

  final int remainingMs;
  final int receivedAtMs;
  final String? label;

  int remainingAt(int nowMs) => max(0, remainingMs - (nowMs - receivedAtMs));
}

final class BuzzState {
  const BuzzState({required this.buzzId, required this.armAtMs, required this.eligible, this.result});

  final BuzzId buzzId;

  /// 本机单调时钟到这个值才亮起「抢」按钮。
  final int armAtMs;
  final bool eligible;
  final BuzzResult? result;

  bool armed(int nowMs) => result == null && nowMs >= armAtMs;

  BuzzState closed(BuzzResult value) => BuzzState(buzzId: buzzId, armAtMs: armAtMs, eligible: eligible, result: value);
}

/// 收到一帧后 App 要做的事。
sealed class SessionEffect {
  const SessionEffect();
}

final class JoinedEffect extends SessionEffect {
  const JoinedEffect({required this.studentRef, this.bindingKey});

  final StudentRef studentRef;

  /// 第一次绑定时才有：存进钥匙串。
  final String? bindingKey;
}

final class PendingEffect extends SessionEffect {
  const PendingEffect(this.seat);
  final Seat seat;
}

final class RejectedEffect extends SessionEffect {
  const RejectedEffect(this.reason);
  final JoinRejectReason reason;
}

/// rev 跳号：发 [ClientSession.resume] 要快照。
final class ResumeNeeded extends SessionEffect {
  const ResumeNeeded(this.lastRev);
  final int lastRev;
}

/// 揭晓：写学情和错题本（记录 ID 固定为 `classroom:<lessonId>:<itemId>`，重复写只算一次）。
final class RevealEffect extends SessionEffect {
  const RevealEffect({required this.body, required this.item});

  final ItemRevealedBody body;

  /// 题目本身；学生没见过这道题（迟到）时为 null。
  final ItemPublic? item;
}

/// 揭晓后改判：改错题本和本节结果，不回滚已经计入的掌握度（D 第 6 节）。
final class CorrectedEffect extends SessionEffect {
  const CorrectedEffect({required this.body, required this.item});

  final ItemRevealedBody body;
  final ItemPublic? item;
}

final class VoidedEffect extends SessionEffect {
  const VoidedEffect(this.itemId);
  final ItemId itemId;
}

final class AnswerAckEffect extends SessionEffect {
  const AnswerAckEffect(this.ack);
  final AnswerAckBody ack;
}

final class PickedEffect extends SessionEffect {
  const PickedEffect();
}

final class BuzzResultEffect extends SessionEffect {
  const BuzzResultEffect(this.result);
  final BuzzResult result;
}

final class PracticeSuggestedEffect extends SessionEffect {
  const PracticeSuggestedEffect(this.body);
  final PracticeSuggestedBody body;
}

final class LessonEndedEffect extends SessionEffect {
  const LessonEndedEffect();
}

final class ProtocolErrorEffect extends SessionEffect {
  const ProtocolErrorEffect(this.code, this.message);

  final ErrorCode code;
  final String? message;
}
