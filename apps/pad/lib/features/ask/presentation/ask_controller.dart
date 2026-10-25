import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

import '../../../core/analytics/analytics.dart';
import '../../../core/error/app_exception.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/utils/clock.dart';
import '../../../core/utils/ids.dart';
import '../../../shared/domain/enums.dart';
import '../../../shared/domain/problem.dart';
import '../../../shared/history/conversation_entry.dart';
import '../../../shared/history/conversation_store.dart';
import '../../tutor/domain/turn_assembler.dart';
import '../../tutor/domain/tutor_block.dart';
import '../../tutor/domain/tutor_protocol.dart';
import '../../tutor/domain/tutor_session.dart';
import '../data/ask_providers.dart';
import '../domain/ask_models.dart';
import '../domain/ask_repository.dart';

part 'ask_controller.freezed.dart';

final askSelectionProvider = Provider.family<AskSelection?, String>(
  (ref, id) => null,
  dependencies: [],
);
final askArchiveOriginProvider = Provider.family<Map<String, dynamic>, String>(
  (ref, id) => const {},
  dependencies: [],
);

@freezed
abstract class AskViewState with _$AskViewState {
  const factory AskViewState({
    TutorSession? session,

    /// 正在取学情、还没开始（第一轮回复之前）。
    @Default(true) bool loading,

    /// 已发出请求、这一轮回复还没结束。
    @Default(false) bool responding,

    /// AI 正在做什么（"想想怎么讲"），收到第一块内容后清空。
    String? statusText,
    @Default(<TutorActivity>[]) List<TutorActivity> activities,
    AppException? error,

    /// 用于「重试」。
    StudentInput? lastInput,
  }) = _AskViewState;
}

extension AskViewContent on AskViewState {
  bool get hasResponseContent =>
      session?.turns
          .expand((t) => t.blocks)
          .any(
            (b) => switch (b) {
              TextBlock(:final markdown) ||
              QuestionBlock(:final markdown) ||
              HintBlock(:final markdown) ||
              FeedbackBlock(:final markdown) => markdown.trim().isNotEmpty,
              MathBlock(:final latex) => latex.trim().isNotEmpty,
              StepsBlock(:final items) => items.any((s) => s.trim().isNotEmpty),
              SummaryBlock(:final points) => points.any(
                (s) => s.trim().isNotEmpty,
              ),
              FunctionPlotBlock(:final series) => series.isNotEmpty,
              InteractiveBlock(:final html) => html.trim().isNotEmpty,
              VariantBlock(:final problem) => problem.stem.trim().isNotEmpty,
              _ => false,
            },
          ) ??
      false;
}

final askControllerProvider = NotifierProvider.autoDispose
    .family<AskController, AskViewState, ({String sessionId, String question})>(
      AskController.new,
      dependencies: [askSelectionProvider, askArchiveOriginProvider],
    );

/// 一次答疑会话的界面状态机：发送输入、消费事件流、处理收住。
///
/// 控制器只活在当前页面；公开消息与原始输入存入统一会话历史。
/// 事件和讲题同一套，所以回合的组装复用 [TurnAssembler]；会话本身用 [TutorSession] 装，
/// 只是没有结果、进度和提示。
class AskController extends Notifier<AskViewState> {
  AskController(this.start);

  /// 会话编号和第一个问题（学生打的，或点了一个示例）。
  final ({String sessionId, String question}) start;

  final _log = AppLogger.get('ask');
  StreamSubscription<TutorEvent>? _subscription;
  DateTime? _sentAt;
  bool _firstContentLogged = false;

  /// 开始时的学情快照：一个会话里冻结，「重试」重发第一个问题时用同一份。
  AskContext? _context;
  late ConversationStore _archive;
  late int _archiveEpoch;
  Map<String, dynamic> _origin = {};
  Timer? _saveTimer;
  ConversationEntry? _pendingArchive;
  bool _isHistory = false;
  bool _resumeVerified = false;

  /// 在 build 中取好：onDispose 里不能使用 ref。
  late AskRepository _ask;
  late Analytics _analytics;
  late Clock _clock;

  DateTime get _now => _clock.now();

  @override
  AskViewState build() {
    _archive = ref.read(conversationStoreProvider);
    _archiveEpoch = _archive.database.learningEpoch;
    _origin = ref.read(askArchiveOriginProvider(start.sessionId));
    _ask = ref.read(askRepositoryProvider);
    _analytics = ref.read(analyticsProvider);
    _clock = ref.read(clockProvider);
    ref.onDispose(() {
      _saveTimer?.cancel();
      _flushArchive();
      unawaited(_subscription?.cancel());
      unawaited(_ask.cancel(start.sessionId));
    });
    unawaited(Future.microtask(_start));
    return const AskViewState();
  }

  Future<void> _start() async {
    final saved = await _archive.get(start.sessionId);
    if (!ref.mounted) return;
    if (saved != null && saved.kind != ConversationKind.tutor) {
      _isHistory = true;
      _resumeVerified = false;
      _context = AskContext.fromJson(saved.context);
      _origin = saved.origin;
      final restored = TurnAssembler.markInterrupted(
        TutorSession.fromJson(saved.payload),
      );
      state = AskViewState(
        session: restored,
        loading: false,
        lastInput:
            restored.turns.where((t) => t.role == TurnRole.student).length > 1
            ? restored.lastInput
            : null,
      );
      try {
        final valid =
            !saved.closed &&
            saved.binding == _archive.binding &&
            await _ask.restore(
              sessionId: start.sessionId,
              question: start.question,
              context: _context!,
              history: restored.inputHistory,
            );
        if (!ref.mounted) return;
        _resumeVerified = valid;
        if (!valid) {
          state = state.copyWith(
            error: const ServerException(
              'session unavailable',
              code: 'session_not_found',
            ),
          );
        } else if (restored.lastReplyUnfinished) {
          state = state.copyWith(
            error: const NetworkException('interrupted response'),
          );
        }
      } on Object catch (error) {
        if (ref.mounted) _onError(error);
      }
      return;
    }
    AskContext context;
    try {
      context = await ref.read(askContextProvider.future);
    } on Object {
      // 学情取不到不阻止提问：网关只按年级和教材给建议
      context = const AskContext(
        grade: Grade.grade7,
        textbook: TextbookEdition.pep,
      );
    }
    if (!ref.mounted) return;
    context = context.copyWith(
      selection: ref.read(askSelectionProvider(start.sessionId)),
    );
    _context = context;
    final session = TutorSession(
      id: start.sessionId,
      problem: Problem(
        id: 'ask-${start.sessionId}',
        grade: context.grade,
        stem: start.question,
      ),
      turns: [
        TutorTurn(
          id: '${start.sessionId}-q',
          role: TurnRole.student,
          input: StudentInput.text(text: start.question),
          displayText: start.question,
        ),
      ],
      startedAt: _now,
    );
    state = AskViewState(session: session, loading: false, responding: true);
    _persistArchive(session, immediate: true);
    _analytics.track('ask_start', {'source': 'home'});
    _consume(
      _ask.startSession(
        sessionId: start.sessionId,
        question: start.question,
        context: context,
      ),
    );
  }

  /// 发送学生输入。如果 AI 正在回复，先打断它。
  void send(StudentInput input, {required String displayText}) {
    if (_isHistory && !_resumeVerified) return;
    if (state.error case ServerException(code: 'session_not_found')) return;
    final session = state.session;
    if (session == null || session.phase == TutorPhase.completed) return;
    if (state.responding) {
      unawaited(_subscription?.cancel());
      unawaited(_ask.cancel(start.sessionId));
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
    );
    _persistArchive(updated, immediate: true);
    _analytics.track('ask_turn', {
      'input_type': switch (input) {
        ChoiceInput() => 'choice',
        NumberInput() => 'number',
        CommandInput() => 'command',
        _ => 'text',
      },
      'phase': session.phase.name,
    });
    _consume(
      _ask.sendInput(
        sessionId: start.sessionId,
        input: input,
        eventId: updated.turns.last.id,
      ),
    );
  }

  /// 重新发送上一次输入（网络错误、超时之后）。还没输入过时重发第一个问题。
  void retry() {
    if (state.error case ServerException(code: 'session_not_found')) return;
    if (_isHistory && !_resumeVerified) {
      unawaited(_start());
      return;
    }
    final session = state.session;
    if (session == null) return;
    state = state.copyWith(responding: true, error: null);
    final input = state.lastInput;
    if (input == null) {
      _consume(
        _ask.startSession(
          sessionId: start.sessionId,
          question: start.question,
          context:
              _context ??
              const AskContext(
                grade: Grade.grade7,
                textbook: TextbookEdition.pep,
              ),
        ),
      );
      return;
    }
    _consume(
      _ask.sendInput(
        sessionId: start.sessionId,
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
    unawaited(_ask.cancel(start.sessionId));
    state = state.copyWith(
      session: TurnAssembler.markInterrupted(session),
      responding: false,
      statusText: null,
    );
    _persistArchive(state.session!, immediate: true);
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
    _persistArchive(updated, immediate: event is TurnCompleted);

    if (event is TurnCompleted) {
      state = state.copyWith(responding: false, statusText: null);
      if (event.phase == TutorPhase.completed) {
        _analytics.track('ask_end', {
          'turns': updated.turns
              .where((t) => t.role == TurnRole.student)
              .length,
          'reason': 'limit',
        });
      }
    }
  }

  void _onError(Object error, [StackTrace? stack]) {
    _log.warning('ask stream error', error, stack);
    final session = state.session;
    state = state.copyWith(
      session: session == null ? null : TurnAssembler.markInterrupted(session),
      responding: false,
      statusText: null,
      error: AppException.from(error),
    );
    if (state.session != null) _persistArchive(state.session!, immediate: true);
  }

  void _persistArchive(TutorSession session, {bool immediate = false}) {
    _pendingArchive = ConversationEntry(
      id: session.id,
      kind: _context?.selection == null
          ? ConversationKind.ask
          : ConversationKind.circle,
      title: _context?.selection?.text ?? start.question,
      startedAt: session.startedAt,
      updatedAt: session.updatedAt ?? session.startedAt,
      payload: session.toJson(),
      context: _context?.toJson() ?? {},
      origin: _origin,
      binding: _archive.binding,
      closed: session.phase == TutorPhase.completed,
    );
    if (immediate) {
      _saveTimer?.cancel();
      _flushArchive();
    } else if (_saveTimer?.isActive != true) {
      _saveTimer = Timer(const Duration(milliseconds: 600), _flushArchive);
    }
  }

  void _flushArchive() {
    final entry = _pendingArchive;
    _pendingArchive = null;
    if (entry != null) {
      unawaited(
        _archive.save(entry, epoch: _archiveEpoch).catchError((Object error) {
          _log.warning('history save failed', error);
          return false;
        }),
      );
    }
  }

  void _logFirstContent() {
    if (_firstContentLogged) return;
    _firstContentLogged = true;
    final sentAt = _sentAt;
    if (sentAt == null) return;
    _analytics.track('ask_turn', {
      'input_type': 'reply',
      'first_text_ms': DateTime.now().difference(sentAt).inMilliseconds,
    });
  }
}
