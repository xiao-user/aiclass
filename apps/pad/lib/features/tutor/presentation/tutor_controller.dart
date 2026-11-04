import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

import '../../../core/analytics/analytics.dart';
import '../../../core/error/app_exception.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/utils/clock.dart';
import '../../../core/utils/ids.dart';
import '../../../shared/data/profile_repository.dart';
import '../../../shared/data/settings_providers.dart';
import '../../../shared/domain/enums.dart';
import '../../learning/learning.dart';
import '../../mistakes/mistakes.dart';
import '../data/tutor_providers.dart';
import '../domain/turn_assembler.dart';
import '../domain/tutor_protocol.dart';
import '../domain/tutor_repositories.dart';
import '../domain/tutor_session.dart';

part 'tutor_controller.freezed.dart';

@freezed
abstract class TutorViewState with _$TutorViewState {
  const factory TutorViewState({
    TutorSession? session,
    @Default(true) bool loading,

    /// 已发出请求、这一轮回复还没结束。
    @Default(false) bool responding,

    /// AI 正在做什么（"正在看题…"），收到第一块内容后清空。
    String? statusText,
    @Default(<TutorActivity>[]) List<TutorActivity> activities,
    AppException? error,

    /// 用于「重试」。
    StudentInput? lastInput,

    /// 学生 3 分钟没有操作时的轻提示。
    @Default(false) bool idleNudge,

    /// 讲题结束时是否加入了错题本。
    bool? recordedMistake,

    /// 恢复会话时，上次的回复没有完整收到，界面提供「重试」。
    @Default(false) bool resumeInterrupted,
  }) = _TutorViewState;
}

final tutorControllerProvider = NotifierProvider.autoDispose
    .family<TutorController, TutorViewState, String>(TutorController.new);

/// 一次讲题会话的界面状态机：发送输入、消费事件流、保存进度、处理结束。
class TutorController extends Notifier<TutorViewState> {
  TutorController(this.sessionId);

  final String sessionId;
  final _log = AppLogger.get('tutor');

  StreamSubscription<TutorEvent>? _subscription;
  Timer? _hintTimer;
  Timer? _idleTimer;
  Timer? _saveTimer;

  /// 还没写入的最新进度。onDispose 里不能读 state，离开页面时靠它补存。
  TutorSession? _pendingSave;
  DateTime? _sentAt;
  bool _firstContentLogged = false;
  bool _needsRestore = false;
  String? _pendingProblemImage;

  /// 在 build 中取好：onDispose 里不能使用 ref，也不能读 state。
  late TutorRepository _tutor;
  late TutorSessionRepository _store;
  late Analytics _analytics;
  late Clock _clock;

  DateTime get _now => _clock.now();

  @override
  TutorViewState build() {
    _tutor = ref.read(tutorRepositoryProvider);
    _store = ref.read(tutorSessionRepositoryProvider);
    _analytics = ref.read(analyticsProvider);
    _clock = ref.read(clockProvider);
    ref.onDispose(() {
      unawaited(_subscription?.cancel());
      _hintTimer?.cancel();
      _idleTimer?.cancel();
      _saveTimer?.cancel();
      // 离开页面时，把还没来得及写入的进度补存
      _flushPendingSave();
    });
    unawaited(Future.microtask(_load));
    return const TutorViewState();
  }

  Future<void> _load() async {
    var session = await _store.get(sessionId);
    if (!ref.mounted) return;
    if (session == null) {
      state = state.copyWith(
        loading: false,
        error: const UnknownException('session not found'),
      );
      return;
    }
    if (session.turns.isEmpty) {
      final context =
          session.context ??
          await ref.read(tutorContextProvider)(session.problem);
      if (!ref.mounted) return;
      session = _withProblemImage(session.copyWith(context: context));
      await _store.save(session);
      if (!ref.mounted) return;
      // 保存也可能异步等待；期间补到的图必须在开讲之前应用。
      final attached = _withProblemImage(session);
      if (!identical(attached, session)) _persist(attached, immediate: true);
      session = attached;
      state = TutorViewState(
        session: session,
        loading: false,
        responding: true,
      );
      _analytics.track('tutor_start', {
        'problem_id': session.problem.id,
        'bank_hit': session.problem.bankHit,
      });
      _consume(
        _tutor.startSession(
          sessionId: sessionId,
          problem: session.problem,
          context: _context(),
        ),
      );
      return;
    }

    final attached = _withProblemImage(session);
    if (!identical(attached, session)) _persist(attached, immediate: true);
    final restored = TurnAssembler.markInterrupted(attached);
    state = TutorViewState(
      session: restored,
      loading: false,
      resumeInterrupted: restored.lastReplyUnfinished,
      // 「重试」重发它；被打断的一轮不生效，所以会得到同样的回复
      lastInput: restored.lastInput,
    );
    if (!restored.isCompleted) {
      _needsRestore = true;
      try {
        await _tutor.restore(
          sessionId: sessionId,
          problem: restored.problem,
          context: _context(),
          history: restored.inputHistory,
          conversation: restored.conversation,
        );
      } on Object catch (error) {
        if (ref.mounted) _onError(error);
        return;
      }
      if (!ref.mounted) return;
      _needsRestore = false;
      _scheduleHintUnlock(restored.hint);
      _restartIdleTimer();
    } else if (!restored.completionRecorded && restored.outcome != null) {
      await _finishRecording(restored, restored.outcome!);
    }
  }

  /// 框后到时只补本地整题图，不重开讲或覆盖已有图片。
  void attachProblemImage(String path) {
    if (!ref.mounted) return;
    final session = state.session;
    if (session == null) {
      _pendingProblemImage ??= path;
      return;
    }
    if (session.problem.imagePath != null) return;
    final updated = session.copyWith(
      problem: session.problem.copyWith(imagePath: path),
    );
    state = state.copyWith(session: updated);
    _persist(updated, immediate: true);
  }

  TutorSession _withProblemImage(TutorSession session) {
    final path = _pendingProblemImage;
    if (path == null || session.problem.imagePath != null) return session;
    return session.copyWith(problem: session.problem.copyWith(imagePath: path));
  }

  TutorContext _context() {
    final saved = state.session?.context;
    if (saved != null) return saved;
    final profile = ref.read(currentProfileProvider);
    return TutorContext(
      grade: profile?.grade ?? Grade.grade7,
      textbook: profile?.textbook ?? TextbookEdition.pep,
      hintStrictness: ref.read(parentSettingsProvider).hintStrictness,
    );
  }

  /// 发送学生输入。如果 AI 正在回复，先打断它。
  void send(StudentInput input, {required String displayText}) {
    if (_needsRestore) return;
    if (state.error case ServerException(code: 'session_not_found')) return;
    final session = state.session;
    if (session == null || session.isCompleted) return;
    if (state.responding) {
      unawaited(_subscription?.cancel());
      unawaited(_tutor.cancel(sessionId));
    }
    final base = TurnAssembler.markInterrupted(session);
    final updated = base.copyWith(
      turns: [
        ...base.turns,
        TutorTurn(
          id: newId(),
          role: TurnRole.student,
          input: input,
          displayText: displayText,
        ),
      ],
      updatedAt: _now,
    );
    state = state.copyWith(
      session: updated,
      responding: true,
      error: null,
      lastInput: input,
      idleNudge: false,
      resumeInterrupted: false,
    );
    _persist(updated, immediate: true);
    _trackInput(input, session);
    _consume(
      _tutor.sendInput(
        sessionId: sessionId,
        input: input,
        eventId: updated.turns.last.id,
      ),
    );
  }

  /// 重新发送上一次输入（网络错误、超时之后）。
  void retry() {
    if (state.error case ServerException(code: 'session_not_found')) return;
    if (_needsRestore) {
      unawaited(_load());
      return;
    }
    final session = state.session;
    if (session == null) return;
    state = state.copyWith(
      responding: true,
      error: null,
      resumeInterrupted: false,
    );
    final input = state.lastInput;
    _consume(
      input == null
          ? _tutor.startSession(
              sessionId: sessionId,
              problem: session.problem,
              context: _context(),
            )
          : _tutor.sendInput(
              sessionId: sessionId,
              input: input,
              eventId: session.turns
                  .where((turn) => turn.role == TurnRole.student)
                  .lastOrNull
                  ?.id,
            ),
    );
  }

  /// 停止正在生成的回复。
  void stop() {
    final session = state.session;
    if (session == null || !state.responding) return;
    unawaited(_subscription?.cancel());
    unawaited(_tutor.cancel(sessionId));
    final interrupted = TurnAssembler.markInterrupted(session);
    state = state.copyWith(
      session: interrupted,
      responding: false,
      statusText: null,
    );
    _persist(interrupted, immediate: true);
  }

  /// 学生主动结束讲题（未完成）。
  Future<void> abandon() async {
    final session = state.session;
    if (session == null || session.isCompleted) return;
    stop();
    final abandoned = (state.session ?? session).copyWith(
      abandoned: true,
      updatedAt: _now,
    );
    state = state.copyWith(session: abandoned);
    await _store.save(abandoned);
    _analytics.track('tutor_abandon', {'phase': abandoned.phase.name});
  }

  void _consume(Stream<TutorEvent> events) {
    unawaited(_subscription?.cancel());
    state = state.copyWith(activities: const [], statusText: null);
    _sentAt = DateTime.now();
    _firstContentLogged = false;
    _subscription = events.listen(
      _onEvent,
      onError: _onError,
      onDone: () {
        if (ref.mounted && state.responding) {
          _onError(const NetworkException('event stream closed early'));
        }
      },
    );
  }

  void _onEvent(TutorEvent event) {
    final session = state.session;
    if (session == null) return;
    switch (event) {
      case TurnStarted(:final status):
        state = state.copyWith(
          statusText: state.activities.isEmpty ? status : null,
        );
      case StatusEvent(:final text, :final activity):
        if (activity == null) {
          state = state.copyWith(statusText: text);
        } else {
          final exists = state.activities.any((item) => item.id == activity.id);
          state = state.copyWith(
            statusText: null,
            activities: [
              for (final item in state.activities)
                if (item.id == activity.id) activity else item,
              if (!exists) activity,
            ],
          );
        }
        return;
      case TutorErrorEvent(:final code, :final message):
        _onError(ServerException(message, code: code));
        return;
      case BlockStarted() || BlockCompleted():
        _logFirstContent();
        state = state.copyWith(statusText: null);
      case BlockDelta() || TurnCompleted() || UnknownTutorEvent():
        break;
    }

    final updated = TurnAssembler.apply(session, event, _now);
    state = state.copyWith(session: updated);

    if (event is TurnCompleted) {
      state = state.copyWith(responding: false, statusText: null);
      _persist(updated, immediate: true);
      _scheduleHintUnlock(updated.hint);
      _restartIdleTimer();
      final outcome = event.outcome;
      if (outcome != null) unawaited(_finishRecording(updated, outcome));
    } else {
      _persist(updated);
    }
  }

  void _onError(Object error, [StackTrace? stack]) {
    _log.warning('tutor stream error', error, stack);
    final session = state.session;
    final interrupted = session == null
        ? null
        : TurnAssembler.markInterrupted(session);
    state = state.copyWith(
      session: interrupted,
      responding: false,
      statusText: null,
      error: AppException.from(error),
    );
    if (interrupted != null) _persist(interrupted, immediate: true);
  }

  Future<void> _finishRecording(
    TutorSession session,
    SessionOutcome outcome,
  ) async {
    try {
      await _onCompleted(session, outcome);
    } on Object catch (error, stack) {
      _log.warning(
        'record tutor completion failed; will retry on resume',
        error,
        stack,
      );
    }
  }

  Future<void> _onCompleted(
    TutorSession session,
    SessionOutcome outcome,
  ) async {
    _hintTimer?.cancel();
    _idleTimer?.cancel();
    // await 之后页面可能已关闭，ref 就不能再用了，所以先取好
    final mistakes = ref.read(mistakeRepositoryProvider);
    final preferences = ref.read(preferencesProvider.notifier);
    final learning = ref.read(learningServiceProvider.future);
    _analytics.track('tutor_complete', {
      'duration_s': _now.difference(session.startedAt).inSeconds,
      'hints_used': outcome.hintsUsed,
      'max_hint_level': outcome.maxHintLevel,
      'independent': outcome.independent,
      'variant_correct': outcome.variantCorrect,
    });
    final record = MistakeRules.shouldRecord(outcome);
    final all = await mistakes.getAll();
    final existing =
        all.where((e) => e.id == session.mistakeId).firstOrNull ??
        all.where((e) => e.sessionId == session.id).firstOrNull ??
        all
            .where(
              (e) =>
                  e.isActive &&
                  e.problem.id == session.problem.id &&
                  (e.source == MistakeSource.practice || e.sessionId == null),
            )
            .firstOrNull;
    if (existing != null) {
      await mistakes.save(MistakeRules.enrich(existing, outcome));
    } else if (record) {
      await mistakes.save(
        MistakeRules.fromSession(session, outcome, now: _now),
      );
      _analytics.track('mistake_add', {'source': 'tutor'});
    }
    final variant = outcome.variantOutcome;
    var recordedVariant = false;
    if (variant != null && MistakeRules.shouldRecordVariant(variant)) {
      final entry = MistakeRules.fromVariant(session, variant, now: _now);
      if (await mistakes.getById(entry.id) == null) {
        await mistakes.save(entry);
        _analytics.track('mistake_add', {'source': 'tutor_variant'});
      }
      recordedVariant = true;
    }
    final evidenceRecorded = await _recordEvidence(learning, session, outcome);
    await preferences.update((p) => p.copyWith(demoTried: true));
    if (evidenceRecorded) {
      final latest = await _store.get(session.id) ?? session;
      await _store.save(latest.copyWith(completionRecorded: true));
    }
    if (ref.mounted) {
      state = state.copyWith(
        recordedMistake: record || existing != null || recordedVariant,
      );
    }
  }

  /// 讲题的结果也是学情的证据（docs/product/04-learning-system.md 第 4 节）：
  /// 独立做出来、用了提示、被带着做完，对掌握度的影响不一样。
  /// 记不上也不影响讲题本身。
  Future<bool> _recordEvidence(
    Future<LearningService> learning,
    TutorSession session,
    SessionOutcome outcome,
  ) async {
    final kps = outcome.knowledgePointIds.isNotEmpty
        ? outcome.knowledgePointIds
        : session.problem.knowledgePointIds;
    try {
      final service = await learning;
      await service.record(
        PracticeRecord(
          id: 'tutor:${session.id}',
          problemId: session.problem.id,
          kpIds: kps,
          outcome: !outcome.evidenceEligible
              ? PracticeOutcome.skipped
              : PracticeOutcome.fromTutor(
                  solved: outcome.solved,
                  maxHintLevel: outcome.maxHintLevel,
                  wrongAttempts: outcome.wrongAttempts,
                  independenceEligible: outcome.independenceEligible,
                ),
          // 拍题来的题没有难度标注，按中等算
          difficulty: 2,
          type: session.problem.type,
          source: PracticeSource.tutor,
          evidenceKind: outcome.evidenceEligible
              ? EvidenceKind.objective
              : EvidenceKind.activityOnly,
          at: _now,
          durationMs: _now.difference(session.startedAt).inMilliseconds,
          hintLevel: outcome.maxHintLevel,
        ),
      );
      final variant = outcome.variantOutcome;
      if (variant != null) {
        final eligible = variant.evidenceEligible && variant.correct != null;
        await service.record(
          PracticeRecord(
            id: 'tutor:${session.id}:variant',
            problemId: variant.problem.id,
            kpIds: variant.problem.knowledgePointIds,
            outcome: eligible
                ? PracticeOutcome.fromTutor(
                    solved: variant.correct!,
                    maxHintLevel: variant.maxHintLevel,
                    wrongAttempts: variant.wrongAttempts,
                    independenceEligible: variant.independenceEligible,
                  )
                : PracticeOutcome.skipped,
            difficulty: 2,
            type: variant.problem.type,
            source: PracticeSource.tutor,
            at: _now,
            hintLevel: variant.maxHintLevel,
            evidenceKind: eligible
                ? EvidenceKind.objective
                : EvidenceKind.activityOnly,
          ),
        );
      }
      return true;
    } on Object catch (error, stack) {
      _log.warning('record learning evidence failed', error, stack);
      return false;
    }
  }

  void _logFirstContent() {
    if (_firstContentLogged) return;
    _firstContentLogged = true;
    final sentAt = _sentAt;
    if (sentAt == null) return;
    _analytics.track('tutor_turn', {
      'phase': state.session?.phase.name,
      'first_token_ms': DateTime.now().difference(sentAt).inMilliseconds,
    });
  }

  void _trackInput(StudentInput input, TutorSession session) {
    switch (input) {
      case HintRequestInput(:final level):
        _analytics.track('hint_request', {
          'level': level,
          'granted': session.hint.available,
        });
      case CommandInput(:final command):
        _analytics.track('tutor_command', {'command': command.name});
      default:
        _analytics.track('tutor_answer', {'phase': session.phase.name});
    }
  }

  /// 保存进度。流式输出时每 600 ms 最多写一次（写当时最新的一份），回合结束时立即写。
  void _persist(TutorSession session, {bool immediate = false}) {
    if (immediate) {
      _saveTimer?.cancel();
      _pendingSave = null;
      unawaited(_store.save(session));
      return;
    }
    _pendingSave = session;
    if (_saveTimer?.isActive ?? false) return;
    _saveTimer = Timer(const Duration(milliseconds: 600), _flushPendingSave);
  }

  void _flushPendingSave() {
    final pending = _pendingSave;
    _pendingSave = null;
    if (pending != null) unawaited(_store.save(pending));
  }

  /// 提示因"停留过久"自动解锁：到时间后在本地把按钮变为可用，点击时网关会再次校验。
  void _scheduleHintUnlock(HintState hint) {
    _hintTimer?.cancel();
    final seconds = hint.unlockAfterSeconds;
    if (hint.available ||
        seconds == null ||
        hint.lockedReason != HintLockReason.tryFirst) {
      return;
    }
    _hintTimer = Timer(Duration(seconds: seconds), () {
      if (!ref.mounted) return;
      final session = state.session;
      if (session == null) return;
      state = state.copyWith(
        session: session.copyWith(
          hint: session.hint.copyWith(
            available: true,
            lockedReason: null,
            unlockAfterSeconds: null,
          ),
        ),
      );
    });
  }

  void _restartIdleTimer() {
    _idleTimer?.cancel();
    _idleTimer = Timer(const Duration(minutes: 3), () {
      if (!ref.mounted) return;
      final session = state.session;
      if (!state.responding && session != null && !session.isCompleted) {
        state = state.copyWith(idleNudge: true);
      }
    });
  }
}
