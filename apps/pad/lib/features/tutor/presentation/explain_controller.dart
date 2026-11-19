import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

import '../../../core/error/app_exception.dart';
import '../../../core/logging/app_logger.dart';
import '../../../shared/domain/problem.dart';
import '../data/tutor_providers.dart';
import '../domain/tutor_block.dart';
import '../domain/tutor_protocol.dart';
import '../domain/tutor_repositories.dart';

part 'explain_controller.freezed.dart';

@freezed
abstract class ExplainViewState with _$ExplainViewState {
  const factory ExplainViewState({
    @Default(<BeatBlock>[]) List<BeatBlock> beats,

    @Default(true) bool streaming,

    @Default(false) bool complete,

    String? statusText,

    String? notice,
    AppException? error,
  }) = _ExplainViewState;
}

final _explainControllers =
    NotifierProvider.family<
      ExplainController,
      ExplainViewState,
      (String, Problem?)
    >(ExplainController.new);

NotifierProvider<ExplainController, ExplainViewState> explainControllerProvider(
  String sessionId, {
  Problem? problem,
}) => _explainControllers((sessionId, problem));

class ExplainController extends Notifier<ExplainViewState> {
  ExplainController(this.source);

  final (String, Problem?) source;
  String get sessionId => source.$1;
  final _log = AppLogger.get('explain');

  StreamSubscription<TutorEvent>? _subscription;
  late TutorRepository _tutor;
  int _generation = 0;

  int resumeBeat = 0;

  @override
  ExplainViewState build() {
    _tutor = ref.read(tutorRepositoryProvider);
    ref.onDispose(() => unawaited(_subscription?.cancel()));
    unawaited(Future.microtask(_start));
    return const ExplainViewState();
  }

  void retry() => unawaited(_start());

  Future<void> _start() async {
    if (!ref.mounted) return;
    final generation = ++_generation;
    unawaited(_subscription?.cancel());
    _subscription = null;
    state = const ExplainViewState();
    try {
      final problem = source.$2;
      final Stream<TutorEvent> events;
      if (problem != null) {
        final context = await ref.read(tutorContextProvider)(problem);
        if (!ref.mounted || generation != _generation) return;
        events = _tutor.explainProblem(
          sessionId: sessionId,
          problem: problem,
          context: context,
        );
      } else {
        events = _tutor.sendInput(
          sessionId: sessionId,
          input: const StudentInput.command(
            command: TutorCommand.showExplanation,
          ),
        );
      }
      _subscription = events.listen(
        (event) {
          if (ref.mounted && generation == _generation) _onEvent(event);
        },
        onError: (Object error, StackTrace stack) {
          if (ref.mounted && generation == _generation) _onError(error, stack);
        },
        onDone: () {
          if (ref.mounted &&
              generation == _generation &&
              !state.complete &&
              state.error == null) {
            _onError(const NetworkException('event stream closed early'));
          }
        },
      );
    } on Object catch (error, stack) {
      if (ref.mounted && generation == _generation) _onError(error, stack);
    }
  }

  void _onEvent(TutorEvent event) {
    if (!ref.mounted) return;
    switch (event) {
      case TurnStarted(:final status):
        if (state.beats.isEmpty && status != null && status.isNotEmpty) {
          state = state.copyWith(statusText: status);
        }
      case StatusEvent(:final text):
        if (state.beats.isEmpty) {
          state = state.copyWith(statusText: text.isEmpty ? null : text);
        }
      case BlockCompleted(:final block):
        switch (block) {
          case final BeatBlock beat:
            if (state.beats.any((b) => b.id == beat.id)) return;
            state = state.copyWith(
              beats: [...state.beats, beat],
              statusText: null,
            );
          case FeedbackBlock(:final markdown):
            state = state.copyWith(notice: markdown, statusText: null);
          default:
            break;
        }
      case TurnCompleted():
        state = state.copyWith(
          streaming: false,
          complete: true,
          statusText: null,
        );
      case TutorErrorEvent(:final code, :final message):
        _onError(ServerException(message, code: code));
      case BlockStarted() || BlockDelta() || UnknownTutorEvent():
        break;
    }
  }

  void _onError(Object error, [StackTrace? stack]) {
    if (!ref.mounted) return;
    _log.warning('explain stream error', error, stack);
    unawaited(_subscription?.cancel());
    state = state.copyWith(
      streaming: false,
      statusText: null,
      error: AppException.from(error),
    );
  }
}
