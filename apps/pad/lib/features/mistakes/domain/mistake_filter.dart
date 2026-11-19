import 'package:freezed_annotation/freezed_annotation.dart';

import '../../../shared/domain/enums.dart';
import 'mistake_entry.dart';

part 'mistake_filter.freezed.dart';

enum MistakeStatusFilter { all, due, mastered }

@freezed
abstract class MistakeFilter with _$MistakeFilter {
  const factory MistakeFilter({
    @Default(MistakeStatusFilter.all) MistakeStatusFilter status,
    ErrorCause? cause,
    String? knowledgePointId,
  }) = _MistakeFilter;

  const MistakeFilter._();

  bool get isDefault =>
      status == MistakeStatusFilter.all &&
      cause == null &&
      knowledgePointId == null;

  bool _inScope(MistakeEntry entry) =>
      (cause == null || entry.errorCause == cause) &&
      (knowledgePointId == null ||
          entry.knowledgePointIds.contains(knowledgePointId));

  bool matches(MistakeEntry entry, DateTime now) {
    final statusOk = switch (status) {
      MistakeStatusFilter.all => true,
      MistakeStatusFilter.due => entry.isDue(now),
      MistakeStatusFilter.mastered => !entry.isActive,
    };
    return statusOk && _inScope(entry);
  }

  List<MistakeEntry> apply(Iterable<MistakeEntry> entries, DateTime now) =>
      entries.where((e) => matches(e, now)).toList(growable: false);

  ({int all, int due, int mastered}) statusCounts(
    Iterable<MistakeEntry> entries,
    DateTime now,
  ) {
    var all = 0, due = 0, mastered = 0;
    for (final entry in entries) {
      if (!_inScope(entry)) continue;
      all++;
      if (entry.isDue(now)) due++;
      if (!entry.isActive) mastered++;
    }
    return (all: all, due: due, mastered: mastered);
  }
}
