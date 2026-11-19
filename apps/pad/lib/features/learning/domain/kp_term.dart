import '../../../shared/domain/enums.dart';
import '../../../shared/domain/knowledge_point.dart';

enum Term { upper, lower }

extension KnowledgePointTerm on KnowledgePoint {
  Term get term =>
      chapter.length > 1 && chapter[1] == '下' ? Term.lower : Term.upper;

  String get chapterNumber {
    final parts = chapter.split(' ');
    return parts.length > 1 ? parts[1] : chapter;
  }
}

Term termOfMonth(int month) =>
    month >= 3 && month <= 8 ? Term.lower : Term.upper;

String? currentChapter(
  Iterable<KnowledgePoint> points, {
  required Grade grade,
  required Term term,
  bool Function(String kp)? mastered,
}) {
  final ofGrade = [
    for (final p in points)
      if (p.grade == grade) p,
  ];
  bool open(KnowledgePoint p) => !(mastered?.call(p.id) ?? false);
  return ofGrade.where((p) => p.term == term && open(p)).firstOrNull?.id ??
      ofGrade.where(open).firstOrNull?.id ??
      ofGrade.firstOrNull?.id;
}

Grade nearestGrade(List<Grade> grades, Grade chosen) {
  if (grades.isEmpty || grades.contains(chosen)) return chosen;
  return grades.lastWhere(
    (g) => g.index <= chosen.index,
    orElse: () => grades.first,
  );
}

String chapterTitleOf(String chapter) {
  final parts = chapter.split(' ');
  return parts.length > 1 ? parts.skip(1).join(' ') : chapter;
}
