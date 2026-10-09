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

/// 章节名去掉学期前缀：「七上 第三章 一元一次方程」→「第三章 一元一次方程」。
String chapterTitleOf(String chapter) {
  final parts = chapter.split(' ');
  return parts.length > 1 ? parts.skip(1).join(' ') : chapter;
}
