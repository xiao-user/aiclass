/// 跨功能共用的枚举。枚举值会写进本地数据库和网关请求，改名需要做数据迁移。
library;

/// 科目。数学有题库和教研整理的知识图谱；别的科目的知识点来自教材目录（assets/data/subjects/），
/// 题由网关的 AI 按需出（docs/tech/multi-subject.md）。新的值只往后加。
enum Subject {
  math,
  physics,
  chemistry,
  chinese,
  english,
  biology,
  history,
  geography,
  morality;

  /// 科目弹层、书列里的顺序。
  static const ordered = [
    math,
    chinese,
    english,
    physics,
    chemistry,
    biology,
    history,
    geography,
    morality,
  ];
}

/// M1 只覆盖初中；小学、高中按学段扩展时在这里追加。
enum Grade { grade7, grade8, grade9 }

/// 教材版本：人教版、北师大版、华师大版、苏科版、浙教版、沪科版、其他。
enum TextbookEdition { pep, bnu, ecnu, jsp, zjep, hkp, other }

enum AgeGroup { primary, junior, senior }

enum ProblemType { choice, fill, solve }

/// 题从哪来：题库（含识别的题）或练习题池里 AI 出的、网关核验过的题（ai-protocol.md 4.11「AI 补的题」）。
enum ProblemOrigin { bank, ai }

/// 错因：审题不清、概念不清、方法不会、计算失误、粗心。
enum ErrorCause { misread, concept, method, calculation, careless }

/// 提示严格度（家长设置），决定提示阶梯的解锁条件。
enum HintStrictness { lenient, standard, strict }
