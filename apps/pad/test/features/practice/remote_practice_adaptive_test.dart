import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:aiclass_pad/core/error/app_exception.dart';
import 'package:aiclass_pad/features/learning/learning.dart';
import 'package:aiclass_pad/features/practice/data/remote_practice_repository.dart';
import 'package:aiclass_pad/features/practice/domain/practice_models.dart';
import 'package:aiclass_pad/features/practice/domain/practice_repository.dart';
import 'package:aiclass_pad/shared/data/problem_image_store.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class _Network implements HttpClientAdapter {
  _Network(this.respond);

  final ResponseBody Function(RequestOptions options) respond;
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return respond(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(Object body, [int status = 200]) => ResponseBody.fromString(
  jsonEncode(body),
  status,
  headers: {
    Headers.contentTypeHeader: [Headers.jsonContentType],
  },
);

RemotePracticeRepository _repository(_Network network) =>
    RemotePracticeRepository(
      Dio(BaseOptions(baseUrl: 'http://gateway'))..httpClientAdapter = network,
      ProblemImageStore(() async => Directory.systemTemp),
    );

/// 逐题推题和判分多带的字段（ai-protocol.md 4.11「逐题推题」）：客户端发什么、怎么读。
void main() {
  const skill = 'm8b-pythagorean.pythagorean-theorem';

  test('问下一题：发细则学情（目标细则在前）、做过的题、这一组出过的题；读出带选题编号的题', () async {
    final network = _Network(
      (_) => _json({
        'action': 'item',
        'selection': 's-3f9a0c1d2e4b5a6c',
        'problem': {
          'id': 'cmm-77',
          'kp': ['m8b-pythagorean'],
          'focusKp': 'm8b-pythagorean',
          'difficulty': 2,
          'type': 'fill',
          'figures': false,
          'role': 'focus',
          'predicted': 0.71,
          'b': 0.12,
          'skills': [skill],
        },
        'reason': {'code': 'skill', 'kp': 'm8b-pythagorean', 'skill': skill},
      }),
    );
    final step = await _repository(network).nextProblem(
      const AdaptiveQuery(
        grade: Grade.grade8,
        kp: 'm8b-pythagorean',
        skill: skill,
        skills: {
          'm7a-rational.absolute-value': SkillState(theta: 1),
          'm8b-pythagorean.converse': SkillState(theta: 0.2, n: 1),
          skill: SkillState(
            theta: 0.62,
            n: 4,
            recent: [
              SkillObservation(correct: true, heavy: false, days: 2),
              SkillObservation(correct: false, heavy: true),
            ],
          ),
        },
        seen: {'cmm-12', 'cmm-40'},
        done: ['cmm-40'],
      ),
    );

    final request = network.requests.single;
    expect(request.path, '/v1/practice/next');
    expect(request.method, 'POST');
    final body = request.data as Map<String, dynamic>;
    expect(body['grade'], 'grade8');
    expect(body['kp'], 'm8b-pythagorean');
    expect(body['skill'], skill);
    expect(body['size'], AdaptiveQuery.defaultSize);
    expect(body['seen'], unorderedEquals(['cmm-12', 'cmm-40']));
    expect(body['done'], ['cmm-40']);
    final skills = (body['skills'] as List).cast<Map<String, dynamic>>();
    expect(skills.map((s) => s['id']), [
      skill,
      'm8b-pythagorean.converse',
      'm7a-rational.absolute-value',
    ], reason: '带不完时先带目标细则、再带这一章的');
    expect(skills.first, {
      'id': skill,
      'theta': 0.62,
      'n': 4.0,
      'recent': [
        {'correct': true, 'heavy': false, 'days': 2.0},
        {'correct': false, 'heavy': true, 'days': 0.0},
      ],
    });

    final item = step as AdaptiveItem;
    expect(item.problem.id, 'cmm-77');
    expect(item.problem.selection, 's-3f9a0c1d2e4b5a6c');
    expect(item.problem.b, 0.12);
    expect(item.problem.skills, [skill]);
    expect(item.reason.code, ReasonCode.skill);
  });

  test('学情和做过的题按网关的上限截断', () {
    final body = AdaptiveQuery(
      grade: Grade.grade9,
      kp: 'k',
      skill: 'k.target',
      skills: {
        for (var i = 0; i < 250; i++) 'other$i.s': const SkillState(theta: 0),
        'k.target': const SkillState(theta: 1),
      },
      seen: {for (var i = 0; i < 3500; i++) 'p$i'},
    ).toJson();
    final skills = body['skills'] as List;
    expect(skills, hasLength(AdaptiveQuery.maxSkills));
    expect((skills.first as Map)['id'], 'k.target');
    expect(body['seen'] as List, hasLength(AdaptiveQuery.maxSeen));
  });

  test('这一组该停了、开不了、网关没开（404）', () async {
    var reply = _json({'action': 'stop', 'stop': 'too_hard'});
    final network = _Network((_) => reply);
    final repository = _repository(network);
    const query = AdaptiveQuery(grade: Grade.grade8, kp: 'k', skill: 'k.s');

    final stopped = await repository.nextProblem(query);
    expect((stopped as AdaptiveStopped).reason, AdaptiveStopReason.tooHard);

    reply = _json({'action': 'unsupported'});
    expect(await repository.nextProblem(query), isA<AdaptiveUnsupported>());

    reply = _json({'detail': 'adaptive practice is off'}, 404);
    expect(await repository.nextProblem(query), isA<AdaptiveUnsupported>());

    reply = _json({'detail': 'boom'}, 500);
    await expectLater(
      repository.nextProblem(query),
      throwsA(isA<ServerException>()),
    );
  });

  test('判分：逐题模式的题多带选题编号、提示、太快、第一次、用时；别的题不带', () async {
    final network = _Network(
      (_) => _json({
        'correct': true,
        'evidence': true,
        'answerLabel': '5',
        'difficulty': 2,
        'kp': ['m8b-pythagorean'],
      }),
    );
    final repository = _repository(network);
    const answer = PlayerAnswer(kind: AnswerKind.number, value: '5');

    await repository.check(
      'cmm-77',
      answer,
      predicted: 0.71,
      context: const CheckContext(
        selection: 's-3f9a0c1d2e4b5a6c',
        hinted: false,
        fast: true,
        first: true,
        durationMs: 2400,
      ),
    );
    await repository.check('cmm-78', answer, predicted: 0.6);

    final adaptive = network.requests[0].data as Map<String, dynamic>;
    expect(adaptive['problemId'], 'cmm-77');
    expect(adaptive['predicted'], 0.71);
    expect(adaptive['selection'], 's-3f9a0c1d2e4b5a6c');
    expect(adaptive['hinted'], isFalse);
    expect(adaptive['fast'], isTrue);
    expect(adaptive['first'], isTrue);
    expect(adaptive['durationMs'], 2400);
    final plain = network.requests[1].data as Map<String, dynamic>;
    expect(
      plain.keys,
      isNot(
        anyElement(
          isIn(['selection', 'hinted', 'fast', 'first', 'durationMs']),
        ),
      ),
    );
  });
}
