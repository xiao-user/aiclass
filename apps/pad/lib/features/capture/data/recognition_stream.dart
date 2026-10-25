part of 'recognition_repositories.dart';

/// 下载与 wire 读取并行，输出队列只负责保持 wire 的题序。
Stream<RecognitionEvent> _remotePageEvents(
  RemoteRecognitionRepository repository,
  ProcessedImage image, {
  Grade? grade,
  required TextbookEdition textbook,
}) {
  final token = CancelToken();
  final pageTokens = <int, CancelToken>{};
  final pageTasks = <Future<void>>[];
  final assembler = RecognitionAssembler();
  var cancelled = false;
  var received = false;
  var terminal = false;
  var firstProblem = true;
  var queue = Future<void>.value();
  Future<void>? running;
  var closing = false;
  final started = repository.clock.now();
  late StreamController<RecognitionEvent> output;
  void emit(RecognitionEvent event) {
    if (!cancelled) output.add(event);
  }

  Future<void> enqueue(Future<RecognitionEvent> ready) {
    // 立即挂错误处理，避免后题先失败时产生未处理的异步错误。
    final safe = ready.then<RecognitionEvent?>(
      (e) => e,
      onError: (Object error, StackTrace stack) {
        if (!cancelled) output.addError(AppException.from(error), stack);
        return null;
      },
    );
    queue = queue.then((_) async {
      final event = await safe;
      if (event != null) emit(event);
    });
    return queue;
  }

  Future<RecognitionEvent> prepareProblem(RecognitionProblem event) async {
    final figures = await Future.wait([
      for (final figure in event.problem.problem.figures)
        () async {
          if (figure.url == null) return figure;
          try {
            final bytes = await repository._download(figure.url!, token: token);
            if (token.isCancelled) throw const CancelledException('cancelled');
            final path = await repository._images.save(bytes);
            return figure.copyWith(localPath: path);
          } catch (error) {
            if (token.isCancelled) rethrow;
            repository._log.warning('figure download failed');
            return figure;
          }
        }(),
    ]);
    return event.withProblem(
      event.problem.withProblem(
        event.problem.problem.copyWith(figures: figures),
      ),
    );
  }

  void startPage(RecognitionPage event, Future<void> published) {
    for (final entry in pageTokens.entries) {
      if (entry.key != event.pageRevision) entry.value.cancel();
    }
    final page = event.page;
    if (page == null || pageTokens.containsKey(event.pageRevision)) return;
    final pageToken = CancelToken();
    pageTokens[event.pageRevision] = pageToken;
    final task = () async {
      try {
        final bytes = await repository._download(page.url, token: pageToken);
        await published;
        if (!cancelled && !pageToken.isCancelled) {
          emit(
            RecognitionPageImage(
              recognitionId: event.recognitionId,
              pageRevision: event.pageRevision,
              page: RecognizedPage(
                bytes: bytes,
                width: page.width,
                height: page.height,
              ),
            ),
          );
        }
      } catch (_) {
        await published;
        if (!cancelled && !pageToken.isCancelled) {
          emit(
            RecognitionPageImageFailed(
              recognitionId: event.recognitionId,
              pageRevision: event.pageRevision,
            ),
          );
        }
      }
    }();
    pageTasks.add(task);
  }

  Future<void> run() async {
    Object? failure;
    StackTrace? failureStack;
    try {
      await for (final sse in SseClient(repository._dio).post(
        '/v1/recognitions/stream',
        body: FormData.fromMap({
          'mode': 'page',
          if (grade != null) 'grade': grade.name,
          'textbook': textbook.name,
          'image': MultipartFile.fromBytes(
            image.bytes,
            filename: 'problem.jpg',
            contentType: DioMediaType('image', 'jpeg'),
          ),
        }),
        cancelToken: token,
      )) {
        if (cancelled) break;
        received = true;
        final event = RecognitionEvent.parse(sse.event, sse.data);
        final previous = assembler.snapshot;
        final snapshot = assembler.apply(event);
        if (identical(previous, snapshot)) continue;
        if (event is RecognitionPage) {
          // page 也保留 wire 顺序；下载立即开始，但完成通知等 page 发出。
          final published = enqueue(Future.value(event));
          startPage(event, published);
        } else if (event is RecognitionProblem) {
          if (firstProblem) {
            firstProblem = false;
            repository._log.info(
              'recognitionId=${event.recognitionId} first_problem_ms=${repository.clock.now().difference(started).inMilliseconds}',
            );
          }
          unawaited(enqueue(prepareProblem(event)));
        } else if (event is RecognitionError) {
          unawaited(enqueue(Future.value(event)));
          terminal = true;
          failure = event.exception;
          break;
        } else {
          unawaited(enqueue(Future.value(event)));
          if (event is RecognitionDone) {
            terminal = true;
            repository._log.info('recognitionId=${event.recognitionId} done');
            break;
          }
        }
      }
      if (!terminal && !cancelled) {
        failure = const NetworkException(
          'recognition stream ended without terminal event',
        );
      }
    } catch (error, stack) {
      if (!cancelled &&
          !received &&
          error is ServerException &&
          const [404, 405, 406].contains(error.statusCode)) {
        repository._log.info(
          'recognition stream unavailable; falling back to legacy',
        );
        try {
          final result = await repository._recognize(
            image,
            mode: CaptureMode.page,
            grade: grade,
            textbook: textbook,
            token: token,
          );
          if (!cancelled) {
            for (final event in recognitionEventsFromResult(
              result,
              width: image.width,
              height: image.height,
            )) {
              emit(event);
            }
          }
          terminal = true;
        } catch (legacyError, legacyStack) {
          failure = legacyError;
          failureStack = legacyStack;
        }
      } else {
        failure = error is RecognitionProtocolException
            ? ServerException(error.message, cause: error)
            : AppException.from(error);
        failureStack = stack;
      }
    } finally {
      await queue;
      if (!cancelled && failure != null) {
        output.addError(AppException.from(failure), failureStack);
      }
      await Future.wait(pageTasks);
      token.cancel();
      for (final pageToken in pageTokens.values) {
        pageToken.cancel();
      }
      closing = true;
      if (!output.isClosed) unawaited(output.close());
    }
  }

  output = StreamController<RecognitionEvent>(
    onListen: () {
      running = run();
    },
    onCancel: () {
      cancelled = true;
      token.cancel();
      for (final pageToken in pageTokens.values) {
        pageToken.cancel();
      }
      return closing ? null : running;
    },
  );
  return output.stream;
}

class MockRecognitionScript {
  const MockRecognitionScript({
    this.failAfter,
    this.error,
    this.disconnectAfter,
    this.empty = false,
    this.replacePage = false,
    this.pageImageFailed = false,
  });
  final int? failAfter;
  final RecognitionError? error;
  final int? disconnectAfter;
  final bool empty;
  final bool replacePage;
  final bool pageImageFailed;
}

Stream<RecognitionEvent> _mockPageEvents(
  MockRecognitionRepository repository,
  ProcessedImage image, {
  Grade? grade,
  required TextbookEdition textbook,
}) {
  var cancelled = false;
  final cancelledFuture = Completer<void>();
  Timer? timer;
  late StreamController<RecognitionEvent> output;
  Future<void> pause(Duration duration) async {
    if (duration == Duration.zero || cancelled) return;
    final delay = repository.delay;
    if (delay != null) {
      await Future.any([delay(duration), cancelledFuture.future]);
    } else {
      final complete = Completer<void>();
      timer = Timer(duration, complete.complete);
      await Future.any([complete.future, cancelledFuture.future]);
      timer?.cancel();
    }
  }

  Future<void> run() async {
    final id = 'mock-${newId()}';
    var seq = 1;
    final script = repository.script;
    final revision = script.replacePage ? 2 : 1;
    final assembler = RecognitionAssembler();
    void emit(RecognitionEvent event) {
      if (cancelled) return;
      assembler.apply(event);
      output.add(event);
    }

    try {
      final demo = await repository._loadDemo();
      if (cancelled) return;
      emit(
        RecognitionPage(
          recognitionId: id,
          seq: seq++,
          pageRevision: 1,
          page: script.pageImageFailed
              ? RecognitionPageRef(
                  url: 'mock:page',
                  width: image.width,
                  height: image.height,
                )
              : null,
          width: image.width,
          height: image.height,
        ),
      );
      if (script.replacePage) {
        emit(
          RecognitionPage(
            recognitionId: id,
            seq: seq++,
            pageRevision: 2,
            page: script.pageImageFailed
                ? RecognitionPageRef(
                    url: 'mock:page',
                    width: image.width,
                    height: image.height,
                  )
                : null,
            width: image.width,
            height: image.height,
          ),
        );
      }
      if (script.pageImageFailed) {
        emit(
          RecognitionPageImageFailed(recognitionId: id, pageRevision: revision),
        );
      }
      await pause(repository.latency);
      final count = script.empty ? 0 : demo.problems.length;
      bool stop(int emitted) {
        if (cancelled) return true;
        if (script.failAfter == emitted) {
          final error = script.error;
          emit(
            RecognitionError(
              recognitionId: id,
              seq: seq++,
              code: error?.code ?? 'invalid_output',
              message: error?.message ?? 'scripted failure',
              retryable: error?.retryable ?? true,
              stage: error?.stage ?? 'read',
              count: emitted,
            ),
          );
          return true;
        }
        return script.disconnectAfter == emitted;
      }

      if (stop(0)) return;
      for (var i = 0; i < count; i++) {
        if (i > 0) await pause(repository.problemGap);
        if (cancelled) return;
        emit(
          RecognitionProblem(
            recognitionId: id,
            seq: seq++,
            pageRevision: revision,
            itemId: '$id:$i',
            index: i,
            problem: RecognizedProblem(
              demo.problems[i].problem.copyWith(bankHit: true),
              label: '${i + 1}',
              itemId: '$id:$i',
            ),
          ),
        );
        if (stop(i + 1)) return;
      }
      await pause(repository.regionsDelay);
      if (cancelled) return;
      emit(
        RecognitionRegions(
          recognitionId: id,
          seq: seq++,
          pageRevision: revision,
          items: [
            for (var i = 0; i < count; i++)
              RecognitionRegionItem(
                itemId: '$id:$i',
                index: i,
                region: Rect.fromLTWH(
                  0.06,
                  0.05 + i * 0.9 / count,
                  0.88,
                  0.8 / count,
                ),
              ),
          ],
        ),
      );
      emit(RecognitionDone(recognitionId: id, seq: seq++, count: count));
    } catch (error, stack) {
      if (!cancelled) output.addError(AppException.from(error), stack);
    } finally {
      timer?.cancel();
      if (!output.isClosed) unawaited(output.close());
    }
  }

  output = StreamController<RecognitionEvent>(
    onListen: () => unawaited(run()),
    onCancel: () {
      cancelled = true;
      timer?.cancel();
      if (!cancelledFuture.isCompleted) cancelledFuture.complete();
    },
  );
  return output.stream;
}
