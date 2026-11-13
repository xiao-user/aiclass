// 课堂页走一遍：扫码（粘贴链接）→ 报座号、家长确认 → 老师确认 → 作答 → 收卷 → 揭晓写学情和错题本 → 下课。
// 大屏用内存里的假中枢代替，中枢发的帧取自契约样例（packages/classroom-protocol/contract）。
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/features/classroom/data/classroom_storage.dart';
import 'package:aiclass_pad/features/learning/learning.dart';
import 'package:aiclass_pad/features/mistakes/mistakes.dart';
import 'package:aiclass_pad/shared/data/parent_pin_service.dart';
import 'package:classroom_protocol/classroom_protocol.dart' as cp;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/app_harness.dart';

typedef Json = Map<String, Object?>;

const lessonId = 'les_7Kq2Lm9Pz4Xw';
const link =
    'aiclass-room://join?v=1&h=127.0.0.1&p=48080&l=$lessonId'
    '&t=Qm9hcmRMZXNzb25Ub2tlbjEyMw&f=AbCdEfGhIjKlMnOpQrStUvWxYz0123456789-_AbCdE';

final Json samples = jsonDecode(
  File('../../packages/classroom-protocol/contract/contract-samples.json')
      .readAsStringSync(),
) as Json;

/// 契约样例里某个场景中枢发的帧（JSON），可以先改再解析。
List<Json> hubJson(String scenario) => [
  for (final item
      in ((samples['scenarios']! as List<Object?>).cast<Json>().firstWhere(
                (s) => s['name'] == scenario,
              )['frames']!
              as List<Object?>)
          .cast<Json>())
    if (item['dir'] == 'hub_to_student')
      jsonDecode(jsonEncode(item['frame'])) as Json,
];

Json frameOf(String scenario, String type) =>
    hubJson(scenario).firstWhere((f) => f['type'] == type);

/// 内存里的假中枢：记下平板发的帧，测试按需推帧。
final class FakeHub implements cp.HubLink {
  final _frames = StreamController<cp.HubFrame>.broadcast();
  final _closed = StreamController<void>.broadcast();
  final sent = <cp.ClientFrame>[];
  bool _open = false;

  @override
  Stream<cp.HubFrame> get frames => _frames.stream;

  @override
  Stream<void> get closed => _closed.stream;

  @override
  bool get isOpen => _open;

  @override
  Future<String> connect() async {
    _open = true;
    return '127.0.0.1';
  }

  @override
  void send(cp.ClientFrame frame) {
    if (!_open) throw StateError('closed');
    sent.add(frame);
  }

  void push(Json json) => _frames.add(cp.HubFrame.fromJson(json)!);

  @override
  Future<void> dispose() async {
    _open = false;
  }
}

void main() {
  late FakeHub hub;
  late InMemoryClassroomStorage storage;

  Future<AppHarness> open(WidgetTester tester) async {
    hub = FakeHub();
    storage = InMemoryClassroomStorage();
    final h = AppHarness(tester);
    await h.start(
      overrides: [
        classroomStorageProvider.overrideWithValue(storage),
        hubConnectorProvider.overrideWithValue((_) => hub),
      ],
    );
    await tester.runAsync(
      () => h.container.read(parentPinServiceProvider).setPin('1234'),
    );
    h.go(AppRoutes.classroom);
    await h.settle();
    return h;
  }

  /// 粘贴链接 → 报座号 07 → 家长输 PIN → 老师确认。
  Future<void> join(AppHarness h, WidgetTester tester) async {
    await tester.enterText(find.byType(EditableText), link);
    await tester.tap(find.text('加入'));
    await h.settle();
    expect(find.text('第一次加入：你的座号是几号？'), findsOneWidget);

    await tester.enterText(find.byType(EditableText), '07');
    await tester.pump();
    await tester.tap(find.text('加入'));
    await h.settle();
    expect(find.text('请家长确认'), findsOneWidget);
    for (final digit in ['1', '2', '3', '4']) {
      await tester.tap(find.text(digit));
      await tester.pump();
    }
    await h.settle();
    final request = hub.sent.whereType<cp.JoinRequestFrame>().single;
    expect(request.body.seat, '07');
    expect(request.body.bindingProof, isNull);

    hub.push(frameOf('join_first_time_with_seat', 'join.pending'));
    await h.settle();
    expect(find.text('等老师确认（07 号）'), findsOneWidget);

    hub.push(frameOf('join_first_time_with_seat', 'join.accepted'));
    await h.settle();
    expect(storage.keys.values.single, isNotEmpty);
    expect(find.text('请看大屏'), findsOneWidget);
  }

  /// 发题 → 选一个选项交卷 → 中枢确认 → 收卷。返回交上去的帧。
  Future<cp.AnswerSubmitFrame> answer(
    AppHarness h,
    WidgetTester tester,
    String option,
  ) async {
    hub.push(frameOf('single_choice_happy_path', 'focus.set'));
    hub.push(frameOf('single_choice_happy_path', 'item.opened'));
    await h.settle();
    expect(find.textContaining('CE 的长是'), findsOneWidget);
    expect(
      hub.sent.whereType<cp.ItemShownFrame>().single.body.itemId,
      'itm_q001',
    );

    await tester.tap(find.text(option.toUpperCase()));
    await tester.pump();
    await tester.tap(find.text('交卷'));
    await h.settle();
    final submit = hub.sent.whereType<cp.AnswerSubmitFrame>().single;
    expect(submit.body.answer, cp.AnswerChoice(option: option));
    expect(find.text('正在交…'), findsOneWidget);

    hub.push({
      ...frameOf('single_choice_happy_path', 'answer.ack'),
      'ack': submit.seq,
      'body': {
        'itemId': 'itm_q001',
        'submissionId': submit.body.submissionId,
        'status': 'accepted',
        'lateAfterClose': false,
      },
    });
    await h.settle();
    expect(find.text('已交'), findsOneWidget);

    hub.push(frameOf('single_choice_happy_path', 'item.closed'));
    await h.settle();
    expect(find.text('已收卷，等老师揭晓'), findsOneWidget);
    return submit;
  }

  Json revealedFor(cp.AnswerSubmitFrame submit, {required bool correct}) {
    final frame = frameOf('single_choice_happy_path', 'item.revealed');
    final body = frame['body']! as Json;
    return {
      ...frame,
      'body': {
        ...body,
        'yours': {
          'submissionId': submit.body.submissionId,
          'answer': submit.body.answer.toJson(),
          'correct': correct,
        },
      },
    };
  }

  testWidgets('答对：揭晓写进学情，不进错题本；全程不出声', (tester) async {
    final h = await open(tester);
    await join(h, tester);
    final submit = await answer(h, tester, 'b');

    hub.push(revealedFor(submit, correct: true));
    await h.settle();
    expect(find.text('答对了'), findsOneWidget);
    final seen = await tester.runAsync(
      () async =>
          (await h.container.read(learningServiceProvider.future))
              .seenProblemIds(),
    );
    expect(seen, contains('cmm-718'));
    final mistake = await tester.runAsync(
      () => h.container
          .read(mistakeRepositoryProvider)
          .getById('classroom:$lessonId:itm_q001'),
    );
    expect(mistake, isNull);
    expect(h.feedback.player.sounds, isEmpty);
    expect(h.feedback.haptics.performed, isNotEmpty);

    // 揭晓之后样例里还有一帧 focus.set（rev 5），再下课（rev 6）
    hub.push(
      hubJson('single_choice_happy_path')
          .lastWhere((f) => f['type'] == 'focus.set'),
    );
    hub.push({
      'v': 1,
      'type': 'lesson.ended',
      'id': '01JD3Q7Z000000000000000099',
      'lessonId': lessonId,
      'rev': 6,
      'sentAt': '2026-11-11T09:40:00.000Z',
      'body': {'endedAt': '2026-11-11T09:40:00.000Z'},
    });
    await h.settle();
    expect(find.text('下课了'), findsOneWidget);
    expect(hub.sent.whereType<cp.ResumeFrame>(), isEmpty);
    expect(storage.session, isNull);
    await h.finish();
  });

  testWidgets('答错：进错题本；老师没放开平板时不出现「AI 带我订正」', (tester) async {
    final h = await open(tester);
    await join(h, tester);
    final submit = await answer(h, tester, 'a');

    hub.push(revealedFor(submit, correct: false));
    await h.settle();
    expect(find.text('答错了'), findsOneWidget);
    expect(find.text(r'答案：B. $4$'), findsNothing);
    expect(find.text('AI 带我订正'), findsNothing);
    expect(find.text('已加进错题本，下课后可以让 AI 带你订正'), findsOneWidget);
    final mistake = await tester.runAsync(
      () => h.container
          .read(mistakeRepositoryProvider)
          .getById('classroom:$lessonId:itm_q001'),
    );
    expect(mistake?.source, MistakeSource.classroom);
    expect(mistake?.finalAnswer, r'B. $4$');
    await h.finish();
  });

  testWidgets('上课中返回要确认：留下就还在课堂里', (tester) async {
    final h = await open(tester);
    await join(h, tester);
    await tester.binding.handlePopRoute();
    await h.settle();
    expect(find.text('退出课堂？'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await h.settle();
    expect(h.location, AppRoutes.classroom);
    expect(find.text('请看大屏'), findsOneWidget);
    await h.finish();
  });
}
