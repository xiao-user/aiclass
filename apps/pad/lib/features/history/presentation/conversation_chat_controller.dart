import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error/app_exception.dart';
import '../../../core/utils/clock.dart';
import '../../../core/utils/ids.dart';
import '../../../shared/domain/enums.dart';
import '../../../shared/domain/problem.dart';
import '../../../shared/history/conversation_entry.dart';
import '../../../shared/history/conversation_store.dart';
import '../../ask/ask.dart';
import '../../tutor/domain/turn_assembler.dart';
import '../../tutor/domain/tutor_protocol.dart';
import '../../tutor/domain/tutor_session.dart';
import '../../tutor/tutor.dart';

class ConversationChatState {
  const ConversationChatState({
    this.session,
    this.loading = false,
    this.responding = false,
    this.status,
    this.activities = const [],
    this.error,
  });
  final TutorSession? session;
  final bool loading, responding;
  final String? status;
  final List<TutorActivity> activities;
  final AppException? error;
}

final conversationChatProvider = NotifierProvider.autoDispose
    .family<ConversationChatController, ConversationChatState, String>(
      ConversationChatController.new,
    );

class ConversationChatController extends Notifier<ConversationChatState> {
  ConversationChatController(this.id);
  final String id;
  late ConversationStore _store;
  late AskRepository _ask;
  late Clock _clock;
  late int _epoch;
  ConversationEntry? _entry;
  AskContext? _context;
  String? _runtime;
  String? _runtimeQuestion;
  bool _runtimeOpen = false;
  StreamSubscription<TutorEvent>? _subscription;
  Timer? _saveTimer;
  TutorSession? _pending;
  TutorSession? _beforeSend;
  String? _pendingText;
  String? _pendingMessage;
  bool _opening = false;
  bool _prepared = false;
  Future<void>? _cancelling;
  void Function()? _releaseRun;
  int _generation = 0;

  @override
  ConversationChatState build() {
    _store = ref.read(conversationStoreProvider);
    _ask = ref.read(askRepositoryProvider);
    _clock = ref.read(clockProvider);
    _epoch = _store.database.learningEpoch;
    ref.onDispose(() {
      _generation++;
      _saveTimer?.cancel();
      _saveTimer = null;
      _flush();
      unawaited(_subscription?.cancel());
      if (_runtime != null) unawaited(_ask.cancel(_runtime!));
    });
    unawaited(
      _load().catchError((Object error) {
        if (ref.mounted) _error(error);
      }),
    );
    return const ConversationChatState(loading: true);
  }

  Future<void> _load() async {
    final entry = await _store.get(id);
    if (!ref.mounted) return;
    _entry = entry;
    _runtime = entry?.origin['chatSessionId'] as String?;
    _runtimeQuestion = entry?.origin['chatQuestion'] as String? ?? entry?.title;
    _runtimeOpen = entry?.origin['chatClosed'] == false;
    if (entry == null) {
      try {
        _context = await ref.read(askContextProvider.future);
      } on Object {
        // A new chat can start with the default context.
      }
      _context ??= const AskContext(
        grade: Grade.grade7,
        textbook: TextbookEdition.pep,
      );
      if (!ref.mounted) return;
      state = const ConversationChatState();
    } else {
      final session = TurnAssembler.markInterrupted(
        TutorSession.fromJson(entry.payload),
      );
      _context = entry.kind == ConversationKind.tutor
          ? AskContext(
              grade: session.problem.grade ?? Grade.grade7,
              textbook: session.context?.textbook ?? TextbookEdition.pep,
            )
          : AskContext.fromJson(entry.context);
      if (_runtime == null &&
          entry.kind != ConversationKind.tutor &&
          !entry.closed) {
        _runtime = entry.id;
        _runtimeOpen = true;
      }
      if (session.lastReplyUnfinished && _runtime != null) {
        final lastStudent = session.turns.lastIndexWhere(
          (t) => t.role == TurnRole.student,
        );
        if (lastStudent >= 0) {
          final input = session.turns[lastStudent];
          _pendingText = input.displayText;
          _pendingMessage = input.id;
          _beforeSend = session.copyWith(
            turns: session.turns.take(lastStudent).toList(),
          );
          final answered = session.turns
              .take(lastStudent)
              .any((t) => t.role == TurnRole.tutor);
          _opening =
              entry.origin['chatOpening'] == true ||
              (_runtime == entry.id && !answered);
          _prepared = true;
        }
      }
      state = ConversationChatState(
        session: session,
        error: _pendingText == null
            ? null
            : const NetworkException('interrupted response'),
      );
    }
  }

  Future<void> send(String text) async {
    final question = text.trim();
    if (question.isEmpty || state.loading || state.responding) return;
    _releaseRun ??= ref.keepAlive().close;
    final sendingGeneration = ++_generation;
    _prepared = false;
    _beforeSend = state.session;
    _pendingText = question;
    _pendingMessage = newId();
    state = ConversationChatState(session: state.session, responding: true);
    try {
      final context =
          _context ??
          (await ref.read(askContextProvider.future)) ??
          const AskContext(grade: Grade.grade7, textbook: TextbookEdition.pep);
      if (!ref.mounted || sendingGeneration != _generation) return;
      _context = context;
      final base =
          _beforeSend ??
          TutorSession(
            id: id,
            problem: Problem(
              id: 'chat-$id',
              grade: context.grade,
              stem: question,
            ),
            startedAt: _clock.now(),
          );
      _entry ??= ConversationEntry(
        id: id,
        kind: ConversationKind.ask,
        title: question,
        startedAt: base.startedAt,
        updatedAt: base.startedAt,
        payload: base.toJson(),
        context: context.toJson(),
        binding: _store.binding,
      );
      final updated = base.copyWith(
        turns: [
          ...base.turns,
          TutorTurn(
            id: _pendingMessage!,
            role: TurnRole.student,
            input: StudentInput.text(text: question),
            displayText: question,
          ),
        ],
        updatedAt: _clock.now(),
      );
      state = ConversationChatState(session: updated, responding: true);
      _save(updated, immediate: true);
      if (!_resumable) {
        _error(
          const ServerException(
            'session unavailable',
            code: 'session_not_found',
          ),
        );
        return;
      }
      await _reply();
    } on Object catch (error) {
      if (ref.mounted) _error(error);
    }
  }

  bool get _resumable => _entry == null || _store.canResume(_entry!);

  bool get _cleared => _epoch != _store.database.learningEpoch;

  void _unavailable() => _error(
    const ServerException('session unavailable', code: 'session_not_found'),
  );

  Future<void> _reply({bool retry = false}) async {
    final generation = ++_generation;
    final cancelling = _cancelling;
    if (cancelling != null) {
      await cancelling.timeout(const Duration(seconds: 3), onTimeout: () {});
      if (identical(_cancelling, cancelling)) _cancelling = null;
      if (!ref.mounted || generation != _generation) return;
    }
    if (_cleared) return _unavailable();
    if (!retry) {
      var available = false;
      if (_runtime != null && _runtimeOpen) {
        available = await _ask.restore(
          sessionId: _runtime!,
          question: _runtimeQuestion ?? _entry!.title,
          context: _context!,
          history: _beforeSend?.inputHistory ?? const [],
        );
      }
      if (!ref.mounted || generation != _generation) return;
      if (_cleared) return _unavailable();
      _opening = !available;
      if (_opening) {
        _runtime = 'chat-$_pendingMessage';
        _runtimeQuestion = _pendingText;
      }
    }
    _prepared = true;
    final runtime = _runtime!;
    final before = _beforeSend;
    final context = _context!.copyWith(
      material: String.fromCharCodes(
        (before?.problem.publicText ?? '').runes.take(6000),
      ),
      conversation: before?.conversation ?? const [],
    );
    _save(state.session!, immediate: true);
    final events = _opening
        ? _ask.startSession(
            sessionId: runtime,
            question: _pendingText!,
            context: context,
          )
        : _ask.sendInput(
            sessionId: runtime,
            input: StudentInput.text(text: _pendingText!),
            eventId: _pendingMessage,
          );
    await _subscription?.cancel();
    _subscription = events.listen(
      (event) {
        if (!ref.mounted || generation != _generation) return;
        if (event case TutorErrorEvent(:final code, :final message)) {
          _error(ServerException(message, code: code));
          return;
        }
        if (event case StatusEvent(:final text, :final activity)) {
          state = ConversationChatState(
            session: state.session,
            responding: true,
            status: text,
            activities: [
              for (final old in state.activities)
                if (old.id != activity?.id) old,
              ?activity,
            ],
          );
          return;
        }
        final session = TurnAssembler.apply(
          state.session!,
          event,
          _clock.now(),
        );
        final completed = event is TurnCompleted;
        if (completed) _runtimeOpen = event.phase != TutorPhase.completed;
        state = ConversationChatState(
          session: session,
          responding: !completed,
          status: event is TurnStarted ? event.status : null,
          activities: state.activities,
        );
        _save(session, immediate: completed);
        if (completed) _finishRun();
      },
      onError: (Object error) {
        if (ref.mounted && generation == _generation) _error(error);
      },
      onDone: () {
        if (ref.mounted && generation == _generation && state.responding) {
          _error(const NetworkException('event stream closed early'));
        }
      },
    );
  }

  Future<void> retry() async {
    if (state.responding || _pendingText == null) return;
    if (!_resumable) return _unavailable();
    _releaseRun ??= ref.keepAlive().close;
    state = ConversationChatState(session: state.session, responding: true);
    try {
      await _reply(retry: _prepared);
    } on Object catch (error) {
      if (ref.mounted) _error(error);
    }
  }

  void stop() {
    _generation++;
    unawaited(_subscription?.cancel());
    if (_runtime != null) {
      _cancelling = _ask.cancel(_runtime!).catchError((Object _) {});
    }
    final session = state.session;
    if (session == null) return;
    final partial = TurnAssembler.markInterrupted(session);
    state = ConversationChatState(session: partial);
    _save(partial, immediate: true);
    _finishRun();
  }

  void _error(Object error) {
    final session = state.session;
    state = ConversationChatState(
      session: session == null ? null : TurnAssembler.markInterrupted(session),
      error: AppException.from(error),
    );
    if (state.session != null) _save(state.session!, immediate: true);
    _finishRun();
  }

  void _finishRun() {
    final release = _releaseRun;
    _releaseRun = null;
    release?.call();
  }

  void _save(TutorSession session, {bool immediate = false}) {
    _pending = session;
    if (immediate) {
      _saveTimer?.cancel();
      _saveTimer = null;
      _flush();
    } else {
      _saveTimer ??= Timer(const Duration(milliseconds: 600), () {
        _saveTimer = null;
        _flush();
      });
    }
  }

  void _flush() {
    final session = _pending;
    final old = _entry;
    _pending = null;
    if (session == null || old == null) return;
    final entry = ConversationEntry(
      id: old.id,
      kind: old.kind,
      title: old.title,
      startedAt: old.startedAt,
      updatedAt: session.updatedAt ?? old.updatedAt,
      payload: session.toJson(),
      context: old.context,
      binding: old.binding,
      origin: {
        ...old.origin,
        'chatSessionId': _runtime,
        'chatSessions': {
          ...List<String>.from(old.origin['chatSessions'] as List? ?? const []),
          ?_runtime,
        }.toList(),
        'chatQuestion': _runtimeQuestion,
        'chatClosed': !_runtimeOpen,
        'chatOpening': _opening,
      },
    );
    _entry = entry;
    unawaited(
      _store.save(entry, epoch: _epoch).catchError((Object _) => false),
    );
  }
}
