import 'dart:async';

import 'package:aiclass_pad/core/utils/clock.dart';
import 'package:aiclass_pad/features/tutor/data/mock/mock_tutor_repository.dart';
import 'package:aiclass_pad/features/tutor/data/tutor_providers.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_session.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:aiclass_pad/shared/domain/problem.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Preparation extends MockTutorRepository {
  _Preparation({this.fail = false})
    : super(loadDemo: () => throw StateError('unused'), clock: const Clock());

  final bool fail;
  final done = Completer<TutorContext>();

  @override
  Future<void> prepare({
    required Problem problem,
    required Grade grade,
    TutorContext? context,
  }) async {
    expect(grade, context!.grade);
    done.complete(context);
    if (fail) throw StateError('unavailable');
  }
}

void main() {
  for (final fail in [false, true]) {
    test(
      'preparation uses frozen learner context and ignores failure: $fail',
      () async {
        final repo = _Preparation(fail: fail);
        const background = TutorContext(
          grade: Grade.grade8,
          textbook: TextbookEdition.pep,
          hintStrictness: HintStrictness.standard,
          weakKnowledgePointIds: ['weak'],
        );
        final container = ProviderContainer(
          overrides: [
            tutorRepositoryProvider.overrideWithValue(repo),
            tutorContextProvider.overrideWithValue(
              (problem) async => background,
            ),
          ],
        );
        addTearDown(container.dispose);
        container.read(prepareTutorProvider)(
          const Problem(id: 'p', grade: Grade.grade7, stem: 'x'),
        );
        expect(
          await repo.done.future,
          background,
          reason: 'must match actual tutor entry, not problem grade',
        );
        await Future<void>.delayed(Duration.zero);
      },
    );
  }
}
