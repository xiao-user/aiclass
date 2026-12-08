import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:classroom_protocol/classroom_protocol.dart';

final class Simulated {
  Simulated(this.seat, this.link, this.random)
    : session = ClientSession(
        lessonId: link.lessonId,
        installId: uuidV4(random),
        appVersion: 'sim-1.0',
        platform: DevicePlatform.android,
        focusCapability: FocusCapability.none,
        random: random,
      ),
      connection = HubConnection(link);

  final String seat;
  final JoinLink link;
  final Random random;
  final ClientSession session;
  final HubConnection connection;
  final Stopwatch clock = Stopwatch()..start();
  final Map<String, int> _sentAt = {};
  final List<int> ackLatencies = [];
  final Set<String> _answered = {};
  int buzzWins = 0;
  int sceneImages = 0;
  int errors = 0;
  bool ended = false;
  final Completer<void> done = Completer();

  Future<void> run({required int thinkMs}) async {
    await connection.connect();
    session.connected = true;
    connection.frames.listen((frame) => _onFrame(frame, thinkMs));
    connection.closed.listen((_) {
      session.connected = false;
      if (!done.isCompleted) done.complete();
    });
    connection.send(session.join(joinToken: link.joinToken, seat: seat));
  }

  void _send(ClientFrame frame) {
    if (connection.isOpen) connection.send(frame);
  }

  void _onFrame(HubFrame frame, int thinkMs) {
    final now = clock.elapsedMilliseconds;
    for (final effect in session.receive(frame, nowMs: now)) {
      switch (effect) {
        case ResumeNeeded():
          _send(session.resume());
        case AnswerAckEffect(:final ack):
          final sent = _sentAt.remove(ack.submissionId);
          if (sent != null) ackLatencies.add(clock.elapsedMilliseconds - sent);
          if (ack.status != AnswerAckStatus.accepted &&
              ack.status != AnswerAckStatus.duplicate) {
            errors++;
          }
        case BuzzResultEffect(:final result):
          if (result == BuzzResult.won) buzzWins++;
        case LessonEndedEffect():
          ended = true;
          if (!done.isCompleted) done.complete();
        case ProtocolErrorEffect():
          errors++;
        default:
          break;
      }
    }
    for (final open in session.openItems) {
      final item = open.opened.item;
      if (_answered.add(item.itemId)) {
        _send(session.shown(item.itemId));
        Timer(Duration(milliseconds: random.nextInt(thinkMs + 1)), () {
          final options = item.problem.options;
          final option = options[random.nextInt(options.length)].key;
          final submit = session.submit(
            item.itemId,
            AnswerChoice(option: option),
            elapsedMs: thinkMs,
          );
          _sentAt[submit.body.submissionId] = clock.elapsedMilliseconds;
          _send(submit);
        });
      }
    }
    final token = session.httpToken;
    if (frame is SceneChangedFrame &&
        frame.body.image != null &&
        token != null) {
      HubHttp(
            hosts: link.hosts,
            port: link.port,
            fingerprint: link.fingerprint,
            publicTls: link.publicTls,
            httpToken: token,
          )
          .fetch(frame.body.image!.url)
          .then(
            (bytes) => bytes.isNotEmpty ? sceneImages++ : errors++,
            onError: (Object _) => errors++,
          );
    }
    final buzz = session.buzz;
    if (frame is BuzzOpenedFrame && buzz != null && buzz.eligible) {
      final wait =
          max(0, buzz.armAtMs - clock.elapsedMilliseconds) +
          random.nextInt(200);
      Timer(
        Duration(milliseconds: wait),
        () => _send(session.buzzPress(buzz.buzzId)),
      );
    }
  }
}

int percentile(List<int> values, int p) {
  if (values.isEmpty) return 0;
  final sorted = [...values]..sort();
  return sorted[min(sorted.length - 1, (p / 100 * sorted.length).ceil() - 1)];
}

Future<void> main(List<String> args) async {
  String? arg(String name) {
    final index = args.indexOf('--$name');
    return index >= 0 && index + 1 < args.length ? args[index + 1] : null;
  }

  final link = JoinLink.parse(arg('link') ?? '');
  if (link == null) {
    stderr.writeln('need --link <aiclass-room://join?...>');
    exitCode = 64;
    return;
  }
  final count = int.parse(arg('students') ?? '56');
  final seatStart = int.parse(arg('seat-start') ?? '1');
  final thinkMs = int.parse(arg('think-ms') ?? '1000');
  final random = Random(42);
  final students = [
    for (var i = 0; i < count; i++)
      Simulated('${seatStart + i}', link, Random(random.nextInt(1 << 30))),
  ];
  await Future.wait(students.map((student) => student.run(thinkMs: thinkMs)));
  await Future.wait(students.map((student) => student.done.future))
      .timeout(const Duration(minutes: 5));
  final latencies = [for (final student in students) ...student.ackLatencies];
  final summary = {
    'students': count,
    'joined': students.where((s) => s.session.studentRef != null).length,
    'ended': students.where((s) => s.ended).length,
    'acks': latencies.length,
    'ackMsP50': percentile(latencies, 50),
    'ackMsP95': percentile(latencies, 95),
    'ackMsP99': percentile(latencies, 99),
    'ackMsMax': latencies.isEmpty ? 0 : latencies.reduce(max),
    'buzzWins': students.fold<int>(0, (sum, s) => sum + s.buzzWins),
    'sceneImages': students.fold<int>(0, (sum, s) => sum + s.sceneImages),
    'errors': students.fold<int>(0, (sum, s) => sum + s.errors),
  };
  stdout.writeln('SIM=${jsonEncode(summary)}');
  for (final student in students) {
    await student.connection.dispose();
  }
}
