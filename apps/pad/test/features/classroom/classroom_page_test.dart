import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/features/classroom/data/classroom_storage.dart';
import 'package:aiclass_pad/features/classroom/presentation/widgets/scene_view.dart';
import 'package:aiclass_pad/features/learning/learning.dart';
import 'package:aiclass_pad/features/mistakes/mistakes.dart';
import 'package:aiclass_pad/shared/data/parent_pin_service.dart';
import 'package:aiclass_pad/shared/ink/ink_models.dart';
import 'package:aiclass_pad/shared/widgets/question_workspace.dart';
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

  Future<void> join(AppHarness h, WidgetTester tester) async {
    await tester.tap(find.text('扫码或链接加入'));
    await h.settle();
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

  testWidgets('老师查看时同步草稿和笔迹，停止后不再发送', (tester) async {
    final h = await open(tester);
    try {
      await join(h, tester);
      final opened = frameOf('single_choice_happy_path', 'item.opened');
      hub.push(frameOf('single_choice_happy_path', 'focus.set'));
      hub.push(opened);
      await h.settle();
      final workspace = tester.widget<QuestionWorkspace>(
        find.byType(QuestionWorkspace),
      );
      final ink = workspace.scratch!;
      ink.commitStroke('first', const [InkPoint(12, 16, 0.5)]);
      await tester.tap(find.text('B'));
      await h.settle();
      expect(hub.sent.whereType<cp.ViewFrameFrame>(), isEmpty);

      final rev = opened['rev']! as int;
      final view = {
        ...opened,
        'type': 'view.started',
        'rev': rev + 1,
        'body': {'viewId': 'view_test'},
      };
      hub.push(view);
      await h.settle();
      expect(find.text('老师正在看你的作答'), findsOneWidget);
      final body = hub.sent.whereType<cp.ViewFrameFrame>().single.body;
      expect(body.viewId, 'view_test');
      expect(body.itemId, 'itm_q001');
      expect(body.draft, const cp.AnswerChoice(option: 'b'));
      expect(body.ink!.first, isA<cp.InkOpClear>());
      expect((body.ink!.last as cp.InkOpAdd).points, [12, 16, 0.5]);

      ink.clear();
      await h.settle();
      expect(hub.sent.whereType<cp.ViewFrameFrame>().last.body.ink, [
        const cp.InkOpClear(),
      ]);
      final count = hub.sent.whereType<cp.ViewFrameFrame>().length;
      hub.push({...view, 'type': 'view.stopped', 'rev': rev + 2});
      await h.settle();
      ink.commitStroke('private', const [InkPoint(24, 32, 0.5)]);
      await h.settle();
      expect(find.text('老师正在看你的作答'), findsNothing);
      expect(hub.sent.whereType<cp.ViewFrameFrame>(), hasLength(count));
    } finally {
      await h.finish();
    }
  });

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

  testWidgets('投屏保留作答入口，收卷后显示画面，停止后恢复收卷状态', (tester) async {
    final h = await open(tester);
    try {
      await join(h, tester);
      final opened = frameOf('single_choice_happy_path', 'item.opened');
      final rev = opened['rev']! as int;
      hub.push(frameOf('single_choice_happy_path', 'focus.set'));
      hub.push(opened);
      final scene = {
        ...opened,
        'type': 'scene.changed',
        'rev': rev + 1,
        'body': {
          'sceneId': 'scn_test',
          'kind': 'image',
          'follow': true,
          'width': 1600,
          'height': 900,
          'image': {'url': '/files/${'f' * 64}.jpg'},
        },
      };
      hub.push(scene);
      await h.settle();
      expect(find.text('交卷'), findsOneWidget);
      expect(find.byType(ClassroomSceneView), findsNothing);
      hub.push({
        ...frameOf('single_choice_happy_path', 'item.closed'),
        'rev': rev + 2,
      });
      await h.settle();
      expect(find.byType(ClassroomSceneView), findsOneWidget);
      hub.push({
        ...scene,
        'rev': rev + 3,
        'body': {
          'sceneId': 'scn_stop',
          'kind': 'blank',
          'follow': false,
          'width': 1,
          'height': 1,
        },
      });
      await h.settle();
      expect(find.byType(ClassroomSceneView), findsNothing);
      expect(find.text('已收卷，等老师揭晓'), findsOneWidget);
    } finally {
      await h.finish();
    }
  });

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

  testWidgets('整组备课 100 题快照完整恢复，末题可切换并提交', (tester) async {
    final h = await open(tester);
    await join(h, tester);
    final snapshot = frameOf(
      'practice_set_two_items_with_reconnect',
      'snapshot',
    );
    final body = snapshot['body']! as Json;
    final template =
        ((body['openItems']! as List<Object?>).first! as Json)['opened']!
            as Json;
    final item = template['item']! as Json;
    final problem = item['problem']! as Json;
    final opened = <Json>[
      for (var i = 1; i <= 100; i++)
        {
          'opened': {
            ...template,
            'position': i,
            'item': {
              ...item,
              'itemId': 'itm_prepared$i',
              'problem': {...problem, 'id': 'prepared-$i', 'stem': '备课题目 $i'},
            },
          },
        },
    ];
    hub.push({
      ...snapshot,
      'body': {
        ...body,
        'openItems': opened,
        'items': [
          for (var i = 1; i <= 100; i++)
            {'itemId': 'itm_prepared$i', 'state': 'open'},
        ],
      },
    });
    await h.settle();
    expect(find.text('已交 0 / 100'), findsOneWidget);
    expect(find.text('备课题目 1'), findsOneWidget);
    await tester.ensureVisible(find.text('100'));
    await tester.tap(find.text('100'));
    await h.settle();
    expect(find.text('备课题目 100'), findsOneWidget);
    await tester.tap(find.text('B'));
    await tester.pump();
    await tester.tap(find.text('交卷'));
    await h.settle();
    final submit = hub.sent.whereType<cp.AnswerSubmitFrame>().single;
    expect(submit.body.itemId, 'itm_prepared100');
    expect(submit.body.answer, const cp.AnswerChoice(option: 'b'));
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
