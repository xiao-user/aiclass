/// 跨功能共用的枚举。枚举值会写进本地数据库和网关请求，改名需要做数据迁移。
library;

enum Subject { math, physics, chemistry, chinese, english }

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
