import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/app_database.dart';
import '../../../shared/ink/ink_models.dart';
import '../../tutor/tutor.dart';
import '../domain/mistake_entry.dart';
import '../domain/mistake_repository.dart';
import 'local_mistake_repository.dart';

final mistakeRepositoryProvider = Provider<MistakeRepository>(
  (ref) => LocalMistakeRepository(ref.watch(appDatabaseProvider)),
);

final allMistakesProvider = StreamProvider<List<MistakeEntry>>(
  (ref) => ref.watch(mistakeRepositoryProvider).watchAll(),
);

final mistakeByIdProvider = StreamProvider.family<MistakeEntry?, String>(
  (ref, id) => ref.watch(mistakeRepositoryProvider).watchById(id),
);

/// 来源讲题会话的草稿笔迹（讲题页按会话存的，没写过是空）：错题详情、复习里的「你当时的草稿」读它。
final mistakeDraftProvider = FutureProvider.autoDispose
    .family<List<InkStroke>, String>(
      (ref, sessionId) =>
          ref.watch(tutorSessionRepositoryProvider).loadScratch(sessionId),
    );
