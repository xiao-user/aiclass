import 'package:freezed_annotation/freezed_annotation.dart';

import '../../../shared/domain/enums.dart';
import 'mistake_entry.dart';

part 'mistake_filter.freezed.dart';

enum MistakeStatusFilter { all, due, mastered }

/// 错题本筛选条件。1000 道以内在内存中过滤即可满足 < 100 ms 的要求。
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

  bool matches(MistakeEntry entry, DateTime now) {
    final statusOk = switch (status) {
      MistakeStatusFilter.all => true,
      MistakeStatusFilter.due => entry.isDue(now),
      MistakeStatusFilter.mastered => !entry.isActive,
    };
    return statusOk &&
        (cause == null || entry.errorCause == cause) &&
        (knowledgePointId == null ||
            entry.knowledgePointIds.contains(knowledgePointId));
  }

  List<MistakeEntry> apply(Iterable<MistakeEntry> entries, DateTime now) =>
      entries.where((e) => matches(e, now)).toList(growable: false);
}
