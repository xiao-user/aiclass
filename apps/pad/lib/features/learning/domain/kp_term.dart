import '../../../shared/domain/enums.dart';
import '../../../shared/domain/knowledge_point.dart';

/// 学期：教材分上册、下册。
enum Term { upper, lower }

extension KnowledgePointTerm on KnowledgePoint {
  /// 哪一册。章节名形如"七上 第一章 有理数"，第二个字是"上"或"下"。
  Term get term =>
      chapter.length > 1 && chapter[1] == '下' ? Term.lower : Term.upper;

  /// 章节名里的"第几章"，找不到就返回整个章节名。
  String get chapterNumber {
    final parts = chapter.split(' ');
    return parts.length > 1 ? parts[1] : chapter;
  }
}

/// 这个月是哪个学期：3～8 月是下学期，9 月到次年 2 月是上学期。
Term termOfMonth(int month) =>
    month >= 3 && month <= 8 ? Term.lower : Term.upper;

/// 一科里"现在该学的这一章"：学生年级、当前学期里第一个还没掌握的章（教材顺序）；这一册都掌握了或这一科
/// 这学期没有书（九年级全一册算上学期），取这个年级第一个没掌握的；都没有就取这个年级的第一章。
/// [mastered] 判断一章是不是已经掌握。练习「为你推荐」在题池还没有这一科的题时，从这一章开始。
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

/// [grades]（从低到高）里离 [chosen] 最近的年级：有就是它；没有取不高于它的最高一个（九年级看生物学 →
/// 八年级）；再没有取最低的一个（七年级看物理 → 八年级）。[grades] 为空时原样返回。
Grade nearestGrade(List<Grade> grades, Grade chosen) {
  if (grades.isEmpty || grades.contains(chosen)) return chosen;
  return grades.lastWhere(
    (g) => g.index <= chosen.index,
    orElse: () => grades.first,
  );
}

/// 章节名去掉学期前缀：「七上 第三章 一元一次方程」→「第三章 一元一次方程」。
String chapterTitleOf(String chapter) {
  final parts = chapter.split(' ');
  return parts.length > 1 ? parts.skip(1).join(' ') : chapter;
}
