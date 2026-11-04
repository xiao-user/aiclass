import 'package:aiclass_pad/core/error/app_exception.dart';
import 'package:aiclass_pad/features/tutor/data/tutor_providers.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_block.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_protocol.dart';
import 'package:aiclass_pad/features/tutor/presentation/explain_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_tutor.dart';

/// 板书讲解的数据层：怎么向讲题服务要、怎么把事件流收成一拍一拍，出错、重试、销毁时流怎么收尾。
/// 页面怎么播另有 explain_page_test。
void main() {
  const started = TutorEvent.turnStarted(turnId: 't1', status: '正在备课板书…');
  const done = TutorEvent.turnCompleted(
    turnId: 't1',
    phase: TutorPhase.completed,
    awaiting: AwaitingInput(),
    hint: HintState(available: false, lockedReason: HintLockReason.maxReached),
  );
  TutorEvent beat(String id) => TutorEvent.blockCompleted(
    turnId: 't1',
    block: TutorBlock.beat(id: id, say: '话$id。'),
  );

  final provider = explainControllerProvider('s1');
  late FakeTutor fake;
  late ProviderContainer container;

  ProviderContainer makeContainer() => ProviderContainer(
    overrides: [tutorRepositoryProvider.overrideWithValue(fake)],
  );

  /// 建好控制器并让它发出请求。
  Future<ExplainController> open() async {
    final controller = container.read(provider.notifier);
    await pumpEventQueue();
    return controller;
  }

  ExplainViewState view() => container.read(provider);

  Future<void> deliver(List<TutorEvent> events) async {
    events.forEach(fake.last.add);
    await pumpEventQueue();
  }

  setUp(() {
    fake = FakeTutor();
    container = makeContainer();
    addTearDown(container.dispose);
  });

  test('进来就向讲题服务要这块板；第一拍到之前显示网关说的在做什么', () async {
    await open();
    expect(fake.requests, [
      const StudentInput.command(command: TutorCommand.showExplanation),
    ]);
    expect(view().beats, isEmpty);
    expect(view().complete, isFalse);

    await deliver([started]);
    expect(view().statusText, '正在备课板书…');

    await deliver([beat('b1')]);
    expect(view().statusText, isNull, reason: '有拍了，不再显示“正在备课”');
  });

  test('一拍一拍追加，收到收尾才算整块板收完', () async {
    await open();
    await deliver([started, beat('b1'), beat('b2')]);
    expect(view().beats.map((b) => b.id), ['b1', 'b2']);
    expect(view().complete, isFalse);
    expect(view().streaming, isTrue);

    await deliver([done]);
    expect(view().complete, isTrue);
    expect(view().streaming, isFalse);
  });

  test('网关把同一拍发了两次：只收一次', () async {
    await open();
    await deliver([started, beat('b1'), beat('b1'), beat('b2')]);
    expect(view().beats.map((b) => b.id), ['b1', 'b2']);
  });

  test('网关说的一句话（还没讲完、没准备好）原样留下，不当成一拍', () async {
    await open();
    await deliver([
      started,
      const TutorEvent.blockCompleted(
        turnId: 't1',
        block: TutorBlock.feedback(
          id: 'f',
          tone: FeedbackTone.neutral,
          markdown: '做完这道题再来看完整的讲解吧。',
        ),
      ),
      done,
    ]);
    expect(view().notice, '做完这道题再来看完整的讲解吧。');
    expect(view().beats, isEmpty);
    expect(view().complete, isTrue);
  });

  group('流的收尾', () {
    test('整块收完以后流正常关闭：不算出错', () async {
      await open();
      await deliver([started, beat('b1'), done]);
      await fake.last.close();
      await pumpEventQueue();
      expect(view().error, isNull);
      expect(view().complete, isTrue);
    });

    test('没收到收尾就关了：后面的不会来了，算出错，已经收到的留着', () async {
      await open();
      await deliver([started, beat('b1')]);
      await fake.last.close();
      await pumpEventQueue();
      expect(view().error, isA<NetworkException>());
      expect(view().complete, isFalse);
      expect(view().beats, hasLength(1));
    });

    test('出错事件：记下错误，并且掐掉这条流', () async {
      await open();
      await deliver([
        started,
        beat('b1'),
        const TutorEvent.error(code: 'internal', message: 'boom'),
      ]);
      expect(view().error, isA<ServerException>());
      expect(view().streaming, isFalse);
      expect(view().beats, hasLength(1));
      expect(fake.cancelled, [0]);
    });

    test('流自己抛错：同样记下错误、掐掉流', () async {
      await open();
      fake.last.addError(const NetworkException('offline'));
      await pumpEventQueue();
      expect(view().error, isA<NetworkException>());
      expect(fake.cancelled, [0]);
    });

    test('容器销毁时掐掉还没收完的流', () async {
      // 单独建一个容器：setUp 里的那个由 addTearDown 销毁
      final own = makeContainer();
      own.read(provider.notifier);
      await pumpEventQueue();
      expect(fake.cancelled, isEmpty);
      own.dispose();
      expect(fake.cancelled, [0]);
    });
  });

  group('重试', () {
    test('重新要一遍：先掐掉还没收完的流，旧的拍作废，旧流再来的事件不收', () async {
      final controller = await open();
      await deliver([started, beat('b1')]);
      expect(view().beats, hasLength(1));

      controller.retry();
      await pumpEventQueue();
      expect(fake.cancelled, [0], reason: '旧的流被掐掉，不会和新的流一起往板上添拍');
      expect(fake.requests, hasLength(2));
      expect(view().beats, isEmpty);
      expect(view().error, isNull);

      fake.streams[0].add(beat('stale'));
      await pumpEventQueue();
      expect(view().beats, isEmpty);

      await deliver([started, beat('n1'), done]);
      expect(view().beats.map((b) => b.id), ['n1']);
      expect(view().complete, isTrue);
    });

    test('出错以后重试：错误清掉，从头收新的一块', () async {
      final controller = await open();
      await deliver([
        started,
        beat('b1'),
        const TutorEvent.error(code: 'internal', message: 'boom'),
      ]);
      expect(view().error, isNotNull);

      controller.retry();
      await pumpEventQueue();
      expect(view().error, isNull);
      expect(view().beats, isEmpty);
      await deliver([started, beat('n1'), done]);
      expect(view().beats.map((b) => b.id), ['n1']);
    });
  });
}
