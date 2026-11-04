import '../../../../core/utils/clock.dart';
import '../../../../shared/demo/demo_content.dart';
import '../../../../shared/domain/enums.dart';
import '../../../../shared/domain/problem.dart';
import '../../domain/hint_policy.dart';
import '../../domain/tutor_protocol.dart';
import '../../domain/tutor_repositories.dart';
import '../../domain/tutor_session.dart';
import 'mock_tutor_engine.dart';
import 'tutor_script.dart';

/// 模拟讲题服务：示例题按脚本讲解，其他题目使用通用脚本。
class MockTutorRepository implements TutorRepository {
  MockTutorRepository({
    required this._loadDemo,
    required this._clock,
    this._timing = const MockTiming(),
  });

  final Future<DemoContent> Function() _loadDemo;
  final Clock _clock;
  final MockTiming _timing;
  final Map<String, MockTutorEngine> _engines = {};
  final Map<String, ({StudentInput input, List<TutorEvent> events})>
  _committed = {};
  final Map<String, List<TutorEvent>> _openings = {};

  @override
  Stream<TutorEvent> explainProblem({
    required String sessionId,
    required Problem problem,
    required TutorContext context,
  }) async* {
    final engine =
        _engines[sessionId] ?? await _createEngine(sessionId, problem, context);
    yield* engine.stream(
      engine.plan(
        const StudentInput.command(command: TutorCommand.showExplanation),
      ),
    );
  }

  /// 每个会话还没完整发出的一轮，以及丢弃它的方法（ai-protocol.md 4.8）。
  final Map<String, ({String turnId, void Function() discard})> _pending = {};

  @override
  Stream<TutorEvent> startSession({
    required String sessionId,
    required Problem problem,
    required TutorContext context,
  }) async* {
    final saved = _openings[sessionId];
    if (saved != null) {
      yield* Stream.fromIterable(saved);
      return;
    }
    final engine = await _createEngine(sessionId, problem, context);
    final events = <TutorEvent>[];
    await for (final event in engine.stream(engine.planStart())) {
      events.add(event);
      if (event is TurnCompleted) _openings[sessionId] = List.of(events);
      yield event;
    }
  }

  @override
  Stream<TutorEvent> sendInput({
    required String sessionId,
    required StudentInput input,
    String? eventId,
  }) async* {
    final key = eventId == null ? null : '$sessionId/$eventId';
    final saved = key == null ? null : _committed[key];
    if (saved != null) {
      if (saved.input != input) {
        yield const TutorEvent.error(
          code: 'event_conflict',
          message: 'input event conflict',
        );
      } else {
        yield* Stream.fromIterable(saved.events);
      }
      return;
    }
    final engine = _engines[sessionId];
    if (engine == null) {
      yield const TutorEvent.error(
        code: 'session_not_found',
        message: 'mock session is not loaded',
      );
      return;
    }
    // 上一轮没发完就来了新输入：上一轮不生效
    _discardPending(sessionId);
    final discard = engine.checkpoint();
    final plan = engine.plan(input);
    _pending[sessionId] = (turnId: plan.turnId, discard: discard);
    final events = <TutorEvent>[];
    await for (final event in engine.stream(plan)) {
      events.add(event);
      // 发出 turn_completed，这一轮才生效
      if (event is TurnCompleted &&
          _pending[sessionId]?.turnId == plan.turnId) {
        _pending.remove(sessionId);
        if (key != null) {
          _committed[key] = (input: input, events: List.of(events));
        }
      }
      yield event;
    }
  }

  @override
  Future<void> restore({
    required String sessionId,
    required Problem problem,
    required TutorContext context,
    required List<StudentInput> history,
    List<TutorConversationMessage> conversation = const [],
  }) async {
    if (_engines.containsKey(sessionId)) return;
    final engine = await _createEngine(sessionId, problem, context)
      ..markHelpUnknown()
      ..planStart();
    for (final input in history) {
      engine.plan(input);
    }
  }

  @override
  Future<void> cancel(String sessionId) async => _discardPending(sessionId);

  /// 模拟服务不需要备课：示例题有现成脚本，其他题用通用脚本。
  @override
  Future<void> prepare({
    required Problem problem,
    required Grade grade,
    TutorContext? context,
  }) async {}

  void _discardPending(String sessionId) =>
      _pending.remove(sessionId)?.discard();

  Future<MockTutorEngine> _createEngine(
    String sessionId,
    Problem problem,
    TutorContext context,
  ) async {
    final demo = (await _loadDemo()).byId(problem.id);
    final script = demo == null
        ? TutorScript.generic()
        : TutorScript.fromJson(demo.script);
    final engine = MockTutorEngine(
      sessionId: sessionId,
      problem: problem,
      script: context.teachingPolicyVersion == 0
          ? script
          : script.forAdaptiveTeaching(),
      policy: HintPolicy(context.hintStrictness),
      clock: _clock,
      timing: _timing,
    );
    engine.configureTeaching(context);
    _engines[sessionId] = engine;
    _pending.remove(sessionId);
    return engine;
  }
}
