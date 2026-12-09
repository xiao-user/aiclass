import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:classroom_protocol/classroom_protocol.dart';
import 'package:test/test.dart';

typedef Json = Map<String, Object?>;

final Json samples = jsonDecode(
  File('../contract/contract-samples.json').readAsStringSync(),
) as Json;

Json scenario(String name) => (samples['scenarios']! as List<Object?>)
    .cast<Json>()
    .firstWhere((s) => s['name'] == name);

List<HubFrame> hubFrames(String name) => [
  for (final item in (scenario(name)['frames']! as List<Object?>).cast<Json>())
    if (item['dir'] == 'hub_to_student') HubFrame.fromJson(item['frame'])!,
];

ClientSession newSession() => ClientSession(
  lessonId: 'les_7Kq2Lm9Pz4Xw',
  installId: 'a1b2c3d4-e5f6-4a7b-8c9d-0e1f2a3b4c5d',
  appVersion: '1.0.0',
  platform: DevicePlatform.android,
  focusCapability: FocusCapability.pinning,
  clock: () => DateTime.utc(2026, 11, 11, 9),
  random: Random(1),
);

ClientSession joinedAt(int rev) => newSession()
  ..phase = JoinPhase.joined
  ..rev = rev;

List<SessionEffect> feed(
  ClientSession session,
  Iterable<HubFrame> frames, {
  int nowMs = 0,
}) => [for (final frame in frames) ...session.receive(frame, nowMs: nowMs)];

void main() {
  test('第一次加入：先等确认，再拿到绑定密钥和快照', () {
    final session = newSession();
    session.join(joinToken: 'Qm9hcmRMZXNzb25Ub2tlbjEyMw', seat: '07');
    final effects = feed(session, hubFrames('join_first_time_with_seat'));
    expect(effects.first, isA<PendingEffect>());
    expect(effects.whereType<JoinedEffect>().single.bindingKey, isNotNull);
    expect(session.phase, JoinPhase.joined);
    expect(session.rev, 0);
  });

  test('单题：揭晓效果只交给 App 一次，题从作答区拿掉', () {
    final session = joinedAt(0);
    final effects = feed(session, hubFrames('single_choice_happy_path'));
    final reveal = effects.whereType<RevealEffect>().single;
    expect(reveal.body.yours.correct, isTrue);
    expect(reveal.item?.problem.id, 'cmm-718');
    expect(session.rev, 5);
    expect(session.openItems, isEmpty);
    expect(effects.whereType<ResumeNeeded>(), isEmpty);
  });

  test('重连拿到的快照里已经揭晓的题：按快照补做揭晓效果，再来一遍不重复', () {
    final session = newSession()..phase = JoinPhase.joining;
    final frames = hubFrames('reconnect_gets_snapshot_and_applies_reveal_once');
    expect(feed(session, frames).whereType<RevealEffect>(), hasLength(1));
    expect(feed(session, frames).whereType<RevealEffect>(), isEmpty);
  });

  test('rev 跳号：要快照；拿到快照后接着往下收', () {
    final session = joinedAt(5);
    final frames = hubFrames('rev_gap_requests_snapshot');
    final effects = session.receive(frames.first, nowMs: 0);
    expect(
      effects.single,
      isA<ResumeNeeded>().having((e) => e.lastRev, 'lastRev', 5),
    );
    session.receive(frames.last, nowMs: 0);
    expect(session.rev, 7);
  });

  test('没收卷就揭晓：不执行揭晓效果，要快照（I1）', () {
    final session = joinedAt(1);
    final effects = feed(
      session,
      hubFrames('reveal_before_close_is_protocol_error'),
    );
    expect(effects.whereType<RevealEffect>(), isEmpty);
    expect(effects.whereType<ResumeNeeded>(), hasLength(1));
    expect(session.rev, 2);
  });

  test('抢答：亮起时间按本机单调时钟算；结果交给 App', () {
    final session = joinedAt(3);
    final frames = hubFrames('buzzer_first_press_wins');
    session.receive(frames.first, nowMs: 1000);
    expect(session.buzz!.armed(2499), isFalse);
    expect(session.buzz!.armed(2500), isTrue);
    expect(
      session.receive(frames.last, nowMs: 2600).single,
      isA<BuzzResultEffect>().having((e) => e.result, 'result', BuzzResult.won),
    );
    expect(session.buzz!.armed(3000), isFalse);
  });

  test('随堂练：一组两道题，中途按快照对账，收卷后作答区清空', () {
    final session = joinedAt(6);
    final frames = hubFrames('practice_set_two_items_with_reconnect');
    feed(session, frames.take(3));
    expect(session.openItems.map((item) => item.opened.position), [1, 2]);
    feed(session, frames.skip(3));
    expect(session.rev, 11);
    expect(session.openItems, isEmpty);
  });

  test('主观题：揭晓时只记活动', () {
    final session = joinedAt(11);
    final reveal = feed(
      session,
      hubFrames('subjective_photo_answer_not_judged'),
    ).whereType<RevealEffect>().single;
    expect(reveal.body.evidence, EvidenceKind.activityOnly);
    expect(reveal.body.yours.correct, isNull);
  });

  group('发件箱', () {
    test('数据帧进发件箱，确认号到了就清掉；控制帧不进', () {
      final session = joinedAt(2)..connected = true;
      session.join(joinToken: 'Qm9hcmRMZXNzb25Ub2tlbjEyMw', seat: '1');
      final submit = session.submit(
        'itm_q001',
        const AnswerChoice(option: 'b'),
        elapsedMs: 100,
      );
      session.signal(SignalKind.hand, on: true);
      expect(session.outbox.map((f) => f.type), [
        'answer.submit',
        'signal.set',
      ]);
      expect(submit.body.createdOffline, isFalse);
      session.receive(
        AnswerAckFrame(
          id: '01JD3Q7Z000000000000000099',
          lessonId: session.lessonId,
          ack: submit.seq,
          sentAt: '2026-11-11T09:00:00.000Z',
          body: AnswerAckBody(
            itemId: 'itm_q001',
            submissionId: submit.body.submissionId,
            status: AnswerAckStatus.accepted,
            lateAfterClose: false,
          ),
        ),
        nowMs: 0,
      );
      expect(session.outbox.map((f) => f.type), ['signal.set']);
    });

    test('断网时生成的作答标 createdOffline；存盘再恢复，发件箱和揭晓记录都在', () {
      final session = joinedAt(2);
      final submit = session.submit(
        'itm_q001',
        const AnswerChoice(option: 'c'),
        elapsedMs: 100,
      );
      expect(submit.body.createdOffline, isTrue);
      final restored = newSession()
        ..restore(jsonDecode(jsonEncode(session.toJson())) as Json);
      expect(restored.outbox.single, submit);

      feed(
        session,
        hubFrames('reconnect_gets_snapshot_and_applies_reveal_once'),
      );
      final again = newSession()
        ..restore(jsonDecode(jsonEncode(session.toJson())) as Json)
        ..phase = JoinPhase.joining;
      expect(
        feed(
          again,
          hubFrames('reconnect_gets_snapshot_and_applies_reveal_once'),
        ).whereType<RevealEffect>(),
        isEmpty,
      );
    });

    test('重复的事件（rev 不大于已收的）忽略', () {
      final session = joinedAt(0);
      final frames = hubFrames('single_choice_happy_path');
      feed(session, frames);
      final again = feed(session, frames.whereType<HubEventFrame>());
      expect(again, isEmpty);
      expect(session.rev, 5);
    });
  });

  test('加入链接', () {
    final link = JoinLink.parse(
      'aiclass-room://join?v=1&h=192.168.1.20,10.0.0.5&p=47321&l=les_7Kq2Lm9Pz4Xw&t=Qm9hcmRMZXNzb25Ub2tlbjEyMw&f=${'A' * 43}',
    )!;
    expect(link.hosts, ['192.168.1.20', '10.0.0.5']);
    expect(link.port, 47321);
    expect(JoinLink.parse('https://example.com'), isNull);
    expect(
      JoinLink.parse(
        'aiclass-room://join?v=2&h=1.2.3.4&p=1&l=les_7Kq2Lm9Pz4Xw&t=x&f=y',
      ),
      isNull,
    );
  });

  test('绑定证明和大屏端算的一样', () {
    expect(
      bindingProofFor(
        'bK3x9Qw2Lm7Pz4Xv8Ns1Rt6Yu0Ae5Fg2Hj9Kl3Mn7Pq',
        'les_7Kq2Lm9Pz4Xw',
      ),
      'nEXJLN1_G-BeMQv-MaPCOp5jOonCO4TzkM5gsPWEhrw',
    );
  });

  test('公网入班链接使用 HTTPS 信任链和独立绑定范围', () {
    const query = 'v=2&l=les_7Kq2Lm9Pz4Xw&t=Qm9hcmRMZXNzb25Ub2tlbjEyMw';
    JoinLink? parse(String origin) => JoinLink.parse(
      'aiclass-room://join?$query&o=${Uri.encodeQueryComponent(origin)}',
    );
    final link = parse('https://classroom.example.test')!;
    expect(link.publicTls, isTrue);
    expect(link.hosts, ['classroom.example.test']);
    expect(link.port, 443);
    expect(link.bindingScope, 'https://classroom.example.test');
    expect(
      parse('https://134.175.143.14')!.bindingScope,
      'https://134.175.143.14',
    );
    for (final origin in [
      'http://classroom.example.test',
      'https://teacher@classroom.example.test',
      'https://classroom.example.test/path',
      'https://classroom.example.test?token=x',
      'https://classroom.example.test#data',
    ]) {
      expect(parse(origin), isNull, reason: origin);
    }
  });
}
