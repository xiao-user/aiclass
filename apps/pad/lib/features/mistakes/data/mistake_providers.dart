import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/app_database.dart';
import '../../../shared/ink/ink_models.dart';
import '../../learning/learning.dart';
import '../../tutor/tutor.dart';
import '../domain/mistake_entry.dart';
import '../domain/mistake_repository.dart';
import 'local_mistake_repository.dart';

final mistakeRepositoryProvider = Provider<MistakeRepository>(
  (ref) => LocalMistakeRepository(
    ref.watch(appDatabaseProvider),
    sync: ref.watch(learningSyncJournalProvider),
  ),
);

final allMistakesProvider = StreamProvider<List<MistakeEntry>>(
  (ref) => ref.watch(mistakeRepositoryProvider).watchAll(),
);

final mistakeByIdProvider = StreamProvider.family<MistakeEntry?, String>(
  (ref, id) => ref.watch(mistakeRepositoryProvider).watchById(id),
);

final mistakeDraftProvider = FutureProvider.autoDispose
    .family<List<InkStroke>, String>(
      (ref, sessionId) =>
          ref.watch(tutorSessionRepositoryProvider).loadScratch(sessionId),
    );
